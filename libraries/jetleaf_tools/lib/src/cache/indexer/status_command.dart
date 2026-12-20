import 'dart:io';

import '../manager/cacheable_manager.dart';
import 'package:jetleaf_core/lang.dart';

/// Status command: checks cache validity and prints a human-readable report.
///
/// [args] are the raw CLI arguments after the executable name. The command is
/// read-only and currently takes no options, so [args] is accepted for CLI
/// uniformity and reserved for future flags.
///
/// The report is produced for the current working directory and contains:
/// - the package name from `pubspec.yaml` (or `unknown`);
/// - the project path;
/// - for both the production cache (`.jetleaf/`) and the test cache
///   (`.jetleaf/test/`): whether the cache is valid for the current
///   configuration fingerprint, the fingerprint itself, and, when a cache can
///   be loaded, the component, library, package and asset counts plus the
///   cache timestamp.
///
/// A cache is valid when its stored fingerprint matches one computed from the
/// current sources and configuration. The command never mutates the cache and
/// never exits non-zero; a missing or invalid cache is reported in the output.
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