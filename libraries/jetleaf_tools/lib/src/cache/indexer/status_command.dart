import 'dart:io';

import '../manager/cacheable_manager.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_status_command_run_status}
/// Status command: checks cache validity and prints a human-readable report.
///
/// This is the entry point for the `status` subcommand. It answers the
/// question "would the next scan reuse the cache?" without running a scan:
/// it recomputes the configuration fingerprints, asks the cache manager
/// whether the stored caches still match, and prints what it found. It is a
/// diagnostic command, safe to run at any time.
///
/// ### Parameters
/// - [args]: the raw CLI arguments after the executable name. The command is
///   read-only and currently takes no options, so [args] is accepted for CLI
///   uniformity and reserved for future flags; it is not read.
///
/// ### Output
/// The report is produced for the current working directory and contains:
/// - the package name from `pubspec.yaml` (or `unknown` when absent);
/// - the project path;
/// - a production section: validity, the fingerprint computed with
///   `skipTests: true`, and, when a cache loads, the component, library,
///   package and asset counts plus the cache timestamp;
/// - a test section with the same fields, using the fingerprint computed with
///   `skipTests: false`.
///
/// A cache is valid when its file exists, deserializes, and its stored source
/// manifest matches the current source tree for the given fingerprint.
///
/// ### Notes
/// Both sections call the cache manager without `forTests: true`, so they both
/// read the production cache directory `.jetleaf/`; the test section differs
/// only by using the test fingerprint. A test cache stored under
/// `.jetleaf/test/` is therefore not reported by this command. The output is
/// informational only: nothing is written, and the command never exits
/// non-zero, so a missing or invalid cache simply appears as `Valid: false`
/// with no counts.
///
/// ### See Also
/// - [CacheManager]
/// - [CacheDeserializationResult]
/// {@endtemplate}
void runStatus(List<String> args) {
  final projectRoot = Directory.current;
  final pubspecFile = File('${projectRoot.path}/${Constant.PUBSPEC_YAML_FILE_NAME}');
  var packageName = Constant.UNKNOWN_PACKAGE_NAME;

  if (pubspecFile.existsSync()) {
    final content = pubspecFile.readAsStringSync();
    for (final line in content.split('\n')) {
      if (line.trimLeft().startsWith('name:')) {
        packageName = line.split(':').last.trim();
        break;
      }
    }
  }

  final prodFingerprint = CacheManager.generateFingerprint(skipTests: true);
  final testFingerprint = CacheManager.generateFingerprint(skipTests: false);

  final prodValid = CacheManager.isValid(projectRoot, configFingerprint: prodFingerprint);
  final testValid = CacheManager.isValid(projectRoot, configFingerprint: testFingerprint);

  final prodCache = CacheManager.load(projectRoot, configFingerprint: prodFingerprint);
  final testCache = CacheManager.load(projectRoot, configFingerprint: testFingerprint);

  print('Project: $packageName');
  print('Path: ${projectRoot.path}');
  print('');
  print('Production cache (.jetleaf/):');
  print('  Valid: $prodValid');
  print('  Fingerprint: $prodFingerprint');
  if (prodCache != null) {
    print('  Components: ${prodCache.components.length}');
    print('  Libraries: ${prodCache.libraries.length}');
    print('  Packages: ${prodCache.packages.length}');
    print('  Assets: ${prodCache.assets.length}');
    print('  Timestamp: ${prodCache.timestamp}');
  }
  print('');
  print('Test cache (.jetleaf/test/):');
  print('  Valid: $testValid');
  print('  Fingerprint: $testFingerprint');
  if (testCache != null) {
    print('  Components: ${testCache.components.length}');
    print('  Libraries: ${testCache.libraries.length}');
    print('  Packages: ${testCache.packages.length}');
    print('  Assets: ${testCache.assets.length}');
    print('  Timestamp: ${testCache.timestamp}');
  }
}