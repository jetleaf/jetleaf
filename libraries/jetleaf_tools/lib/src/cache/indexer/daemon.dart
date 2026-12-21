import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../aot/aot_registrar_writer.dart';
import '../manager/cacheable_manager.dart';
import '../writer/cacheable_writer.dart';
import './declaration_builder.dart';
import './file_discovery.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_command_handler}
/// Handles the daemon protocol described in [jetleaf_tools_daemon_protocol].
///
/// The handler owns the build lifecycle:
/// - [start] subscribes to stdin, announces `ready`, and returns a future
///   that completes when the daemon stops.
/// - Incoming lines are decoded and dispatched; malformed JSON produces an
///   `error` message instead of terminating the process.
/// - Builds are serialized: concurrent `build` requests are rejected while
///   one is running, and a `file_changed` notification is ignored during a
///   build.
/// - Outgoing messages are queued through [_sendLock] so writes never
///   interleave, and `stop` waits for the queue before exiting.
///
/// The [_projectRoot] and [_packageName] fields are initialized by [start];
/// calling the handlers before it is a programming error.
/// {@endtemplate}
final class CommandHandler {
  /// Project directory the daemon operates on.
  ///
  /// Set to the current directory by [start].
  late final Directory _projectRoot;

  /// Package name read from `pubspec.yaml`, or `unknown`.
  ///
  /// Set by [start] through [_resolvePackageName].
  late final String _packageName;

  /// Guards against overlapping builds.
  ///
  /// `_processMessage` starts builds without awaiting them, so this flag is
  /// the only thing preventing two cache writes at once.
  bool _isBuilding = false;

  /// Completes when the daemon should stop.
  ///
  /// Returned to the caller by [start] and completed by [_handleStop].
  final Completer<void> _doneCompleter = Completer<void>();

  /// {@macro jetleaf_tools_command_handler}
  ///
  /// Starts listening for commands on stdin.
  ///
  /// Initializes the project root and package name, subscribes to
  /// newline-delimited UTF-8 input, sends `ready`, and returns
  /// [_doneCompleter]'s future. Closing stdin is treated as a stop request.
  Future<void> start() {
    _projectRoot = Directory.current;
    _packageName = _resolvePackageName();

    stdin
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen(
        _handleMessage,
        onDone: () => _handleStop(fromStdinClose: true),
      );

    _send({
      'type': 'ready',
      'projectRoot': _projectRoot.path
    });
    return _doneCompleter.future;
  }

  /// Handles an incoming JSON message.
  ///
  /// Decoding failures are reported as an `error` message; a message that
  /// decodes but has an unknown shape is handled by [_processMessage].
  void _handleMessage(String line) {
    try {
      final message = jsonDecode(line) as Map<String, dynamic>;
      _processMessage(message);
    } catch (e) {
      _send({
        'type': 'error',
        'error': 'Invalid message: $e'
      });
    }
  }

  /// Processes a decoded JSON message.
  ///
  /// Dispatches on `type`: `build`, `file_changed`, `status` or `stop`.
  /// Unknown types produce an `error` message. Build and file-change handling
  /// is intentionally fire-and-forget; completion is reported through
  /// protocol messages rather than the stdin stream.
  void _processMessage(Map<String, dynamic> message) {
    final type = message['type'] as String?;

    switch (type) {
      case 'build':
        _handleBuild(message);
        break;
      case 'file_changed':
        _handleFileChanged(message);
        break;
      case 'status':
        _handleStatus();
        break;
      case 'stop':
        _handleStop();
        break;
      default:
        _send({
          'type': 'error',
          'error': 'Unknown message type: $type'
        });
    }
  }

  /// Handles a build request.
  ///
  /// Rejects the request when a build is already running, then:
  /// 1. discovers files (honoring `packagesToExclude` / `packagesToScan`),
  /// 2. analyzes them into declarations and reports progress,
  /// 3. writes the production cache (non-`test/` components) and the test
  ///    cache (all components),
  /// 4. emits the AOT pod registrar for both modes,
  /// 5. reports `build_complete` with component, library, package and asset
  ///    counts plus the production fingerprint.
  ///
  /// Any failure is reported as `build_error` and the busy flag is cleared in
  /// the `finally` block.
  Future<void> _handleBuild(Map<String, dynamic> message) async {
    if (_isBuilding) {
      _send({
        'type': 'error',
        'error': 'Build already in progress'
      });
      return;
    }

    _isBuilding = true;
    _send({'type': 'build_started'});

    try {
      final config = message['config'] as Map<String, dynamic>?;
      final packagesToExclude = (config?['packagesToExclude'] as List<dynamic>?)?.cast<String>() ?? [];
      final packagesToScan = (config?['packagesToScan'] as List<dynamic>?)?.cast<String>() ?? [];

      // 1. Discovery
      _send({
        'type': 'build_progress',
        'phase': 'discovery',
        'status': 'scanning'
      });
      final discovery = FileDiscovery(_projectRoot);
      final files = await discovery.discover(
        skipTests: false,
        packagesToExclude: packagesToExclude,
        packagesToScan: packagesToScan,
        filesToExclude: [],
      );

      final fileCount = files.dartFiles.length;
      _send({
        'type': 'build_progress',
        'phase': 'discovery',
        'filesFound': fileCount,
      });

      // 2. Analysis
      _send({
        'type': 'build_progress',
        'phase': 'analysis',
        'current': 0,
        'total': fileCount
      });
      final declarationBuilder = DeclarationBuilder();
      final components = await declarationBuilder.build(
        files: files,
        packageName: _packageName,
      );

      int analyzedCount = 0;
      for (final component in components) {
        analyzedCount++;
        _send({
          'type': 'build_progress',
          'phase': 'analysis',
          'current': analyzedCount,
          'total': fileCount,
          'library': component.getLibrary().getUri(),
        });
      }

      // 3. Write cache
      _send({
        'type': 'build_progress',
        'phase': 'cache',
        'status': 'writing'
      });
      final cacheWriter = CacheWriter(_projectRoot);

      final prodFingerprint = CacheManager.generateFingerprint(
        skipTests: true,
        packagesToExclude: packagesToExclude,
        packagesToScan: packagesToScan,
      );
      final prodComponents = components.where((c) => !c.getLibrary().getUri().contains('/test/')).toList();
      await cacheWriter.writeWithComponents(
        components: prodComponents,
        fingerprint: prodFingerprint,
        forTests: false,
      );

      final testFingerprint = CacheManager.generateFingerprint(
        skipTests: false,
        packagesToExclude: packagesToExclude,
        packagesToScan: packagesToScan,
      );
      final testSummary = await cacheWriter.writeWithComponents(
        components: components,
        fingerprint: testFingerprint,
        forTests: true,
      );

      // 4. Generate pure AOT Pod Registrar
      final aotWriter = AotRegistrarWriter(
        projectRoot: _projectRoot,
        packageName: _packageName,
      );
      await aotWriter.writeAotRegistrar(
        components: prodComponents,
        forTests: false,
      );
      await aotWriter.writeAotRegistrar(
        components: components,
        forTests: true,
      );

      _send({
        'type': 'build_complete',
        'components': testSummary.components.length,
        'libraries': testSummary.components.map((c) => c.getLibrary().getUri()).toSet().length,
        'packages': testSummary.packages.length,
        'assets': testSummary.assets.length,
        'fingerprint': prodFingerprint,
      });
    } catch (e) {
      _send({'type': 'build_error', 'error': e.toString()});
    } finally {
      _isBuilding = false;
    }
  }

  /// Handles a file change notification.
  ///
  /// Requires `path`; a missing path produces an `error` message. When no
  /// build is running, the change starts a full build. Changes during a build
  /// are dropped, since the running build already reads the current sources.
  void _handleFileChanged(Map<String, dynamic> message) {
    final path = message['path'] as String?;
    if (path == null) {
      _send({
        'type': 'error',
        'error': 'Missing path in file_changed'
      });
      return;
    }

    if (!_isBuilding) {
      _handleBuild({
        'type': 'build',
        'config': {
          'skipTests': true
        }
      });
    }
  }

  /// Handles a status request.
  ///
  /// Regenerates the production fingerprint, checks cache validity, loads the
  /// cached declarations, and replies with `status_response` containing the
  /// current build flag, validity, fingerprint, project root, package name and
  /// component count.
  void _handleStatus() {
    final prodFingerprint = CacheManager.generateFingerprint(skipTests: true);
    final cacheValid = CacheManager.isValid(_projectRoot, configFingerprint: prodFingerprint);
    final result = CacheManager.load(_projectRoot, configFingerprint: prodFingerprint);

    _send({
      'type': 'status_response',
      'isBuilding': _isBuilding,
      'cacheValid': cacheValid,
      'fingerprint': prodFingerprint,
      'projectRoot': _projectRoot.path,
      'packageName': _packageName,
      'components': result?.components.length ?? 0,
    });
  }

  /// Tail of the outgoing-message queue.
  ///
  /// [_send] chains onto this future, so messages are written in call order
  /// even though writes are asynchronous. [_handleStop] waits on it before
  /// exiting.
  Future<void> _sendLock = Future.value();

  /// Handles a stop request.
  ///
  /// Sends `stopped` unless stdin already closed, waits for queued messages,
  /// completes [_doneCompleter], and exits the process with code `0`.
  void _handleStop({bool fromStdinClose = false}) {
    if (!fromStdinClose) {
      _send({'type': 'stopped'});
    }
    _sendLock.whenComplete(() {
      if (!_doneCompleter.isCompleted) {
        _doneCompleter.complete();
      }
      exit(0);
    });
  }

  /// Queues [message] for writing as one JSON line.
  ///
  /// Writes are serialized through [_sendLock] and flushed. Write failures
  /// (for example a closed stdout) are swallowed: the daemon cannot report
  /// them anywhere and must not crash while shutting down.
  void _send(Map<String, dynamic> message) {
    _sendLock = _sendLock.then((_) async {
      try {
        stdout.writeln(jsonEncode(message));
        await stdout.flush();
      } catch (_) {}
    });
  }

  /// Reads the package name from `pubspec.yaml`.
  ///
  /// Returns [Constant.UNKNOWN_PACKAGE_NAME] when the file is missing, cannot
  /// be read, or has no `name:` entry.
  String _resolvePackageName() {
    final pubspecFile = File('${_projectRoot.path}/${Constant.PUBSPEC_YAML_FILE_NAME}');
    if (!pubspecFile.existsSync()) return Constant.UNKNOWN_PACKAGE_NAME;

    try {
      final content = pubspecFile.readAsStringSync();
      for (final line in content.split('\n')) {
        if (line.trimLeft().startsWith('name:')) {
          return line.split(':').last.trim();
        }
      }
    } catch (_) {}

    return Constant.UNKNOWN_PACKAGE_NAME;
  }
}