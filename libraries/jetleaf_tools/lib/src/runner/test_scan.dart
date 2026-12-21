import 'dart:io';

import 'package:jetleaf_core/lang.dart';

import '../builder/runtime_builder.dart';
import '../cache/cache_aware_scanner.dart';
import '../scanner/runtime_scanner.dart';
import '../scanner/runtime_scanner_configuration.dart';
import '../scanner/mock_runtime_scanner.dart';
import '../scanner/runtime_scanner_summary.dart';
import './registrar.dart';

/// {@template jetleaf_tools_runner_test_scan}
/// Runs a mock runtime scan and registers its declarations in the in-isolate
/// [Runtime].
///
/// It is the test-oriented entry point: it builds a [MockRuntimeScanner]
/// (which delegates to `ApplicationRuntimeScanner`) instead of the production
/// scanner setup, and prepares the development runtime in test mode
/// (`forTests: true`) when the runtime is still empty. Use it in unit and
/// integration tests that need Jetleaf's hints, type tokens and links without
/// bootstrapping an application.
///
/// ### Parameters
/// - [packagesToExclude]: extra package names or path patterns to exclude.
///   They are appended to a default exclusion list that already removes test
///   infrastructure (`test`, `test_api`, `test_core`, `lints`, `args`, `path`,
///   `source_span`, `stack_trace`, `stream_channel`, `pool`,
///   `boolean_selector`, `term_glyph`, `string_scanner`) and
///   `package:collection/src/list_extensions.dart`.
/// - [filesToLoad]: reserved for force-loading specific source files. The
///   current implementation accepts it but does not forward it to the scanner,
///   so it has no effect; files reachable through normal imports are scanned
///   anyway.
/// - [config]: optional configuration used as-is. When omitted, a default is
///   built with `skipTests: false`, `reload: false` and the exclusion list
///   above. Unlike the production scan, nothing is merged: a provided config
///   replaces the default entirely.
/// - [onInfo], [onWarning], [onError]: logging callbacks. When omitted,
///   messages go to stdout with `[MOCK INFO]`, `[MOCK WARNING]` and
///   `[MOCK ERROR]` prefixes.
/// - [args]: raw arguments forwarded unchanged to [RuntimeScanner.scan].
/// - [source]: optional project root; when omitted it is derived with
///   [resolveProjectRoot].
/// - [configuredScanner]: a scanner to use instead of the
///   [MockRuntimeScanner].
///
/// ### Returns
/// The [RuntimeScannerSummary] produced by the scan: build time, collected
/// infos, warnings and errors, raw logs and generated files.
///
/// ### Behavior
/// When `config.enableCaching` is `true` (the [RuntimeScannerConfiguration]
/// default), the scanner is wrapped in [CacheAwareScanner] so test runs can
/// reuse cached declarations. In a development runtime with an empty
/// [Runtime], `ensureDevelopmentRuntime` runs first in test mode and any bound
/// test registrar is invoked with a `null` factory.
///
/// ### Notes
/// - [OnLogged] is `void Function(String message, bool overwrite)`; a
///   one-argument callback does not compile.
/// - Scanner errors propagate to the caller.
///
/// ### Example
/// ```dart
/// await runTestScan(
///   packagesToExclude: ['my_unused_package'],
///   onInfo: (message, overwrite) => logger.info(message),
/// );
///
/// // The runtime now holds the declarations discovered by the test scan.
/// ```
///
/// ### See Also
/// - [MockRuntimeScanner]
/// - [RuntimeScannerConfiguration]
/// - [RuntimeScannerSummary]
/// - [Runtime]
/// - [OnLogged]
/// {@endtemplate}
Future<RuntimeScannerSummary> runTestScan({
  List<String> packagesToExclude = const [],
  List<String> filesToLoad = const [],
  RuntimeScannerConfiguration? config,
  OnLogged? onInfo,
  OnLogged? onWarning,
  OnLogged? onError,
  List<String> args = const [],
  Directory? source,
  RuntimeScanner? configuredScanner
}) async {
  final defaultConfig = RuntimeScannerConfiguration(
    skipTests: false,
    reload: false,
    packagesToExclude: [
      "test",
      "lints",
      "args",
      "path",
      "source_span",
      "stack_trace",
      "stream_channel",
      "pool",
      "test_api",
      "test_core",
      "boolean_selector",
      "term_glyph",
      "string_scanner",
      "package:collection/src/list_extensions.dart",
      ...packagesToExclude
    ],
    // enableTreeShaking: true,
    // writeDeclarationsToFiles: true
  );

  final effectiveConfig = config ?? defaultConfig;
  final useCaching = effectiveConfig.enableCaching;

  final effectiveSource = resolveProjectRoot(source);
  if (isDevelopmentRuntime() && !Runtime.isPopulated) {
    await ensureDevelopmentRuntime(
      projectRoot: effectiveSource,
      hasAotRegistrar: false,
      isRunningFromDill: System.isRunningFromDill(),
      forTests: true,
    );
    final registrar = getBoundAotRegistrar(forTests: true);
    if (registrar != null) {
      await registrar(null);
    }
  }

  final innerScanner = configuredScanner ?? MockRuntimeScanner(
    onInfo: onInfo ?? (msg, overwrite) => print('[MOCK INFO] ${overwrite ? '\r$msg' : msg}'),
    onWarning: onWarning ?? (msg, overwrite) => print('[MOCK WARNING] ${overwrite ? '\r$msg' : msg}'),
    onError: onError ?? (msg, overwrite) => print('[MOCK ERROR] ${overwrite ? '\r$msg' : msg}'),
  );

  final scanner = useCaching
      ? CacheAwareScanner(inner: innerScanner, source: effectiveSource, onInfo: onInfo, onWarning: onWarning, onError: onError)
      : innerScanner;

  return await scanner.scan(effectiveConfig, args, source: effectiveSource);
}