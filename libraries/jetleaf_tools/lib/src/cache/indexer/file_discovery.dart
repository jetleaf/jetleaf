import 'dart:io';

import 'package:path/path.dart' as p;

import '../../file_utility/file_utility.dart';
import '../../scanner/runtime_scanner_configuration.dart';
import './discovered_files.dart';

/// {@template jetleaf_tools_file_discovery}
/// Adapts Jetleaf's canonical runtime file discovery to the cache indexer.
///
/// The runtime scanners use [FileUtility] to discover the application and all
/// resolved dependency packages. Cache warming must consume that same result;
/// maintaining a second package walker causes the warm cache and the runtime
/// scanner to observe different source trees.
///
/// The adapter is intentionally thin: it delegates scanning to [FileUtility],
/// normalizes and deduplicates the located files, records package ownership and
/// exposes the package roots needed to resolve `package:` URIs later.
/// {@endtemplate}
final class FileDiscovery {
  /// Project directory used as the root for runtime discovery.
  ///
  /// All returned paths are absolute; this directory anchors the scan and is
  /// used as-is by [FileUtility.findDartFiles].
  final Directory projectRoot;

  /// {@macro jetleaf_tools_file_discovery}
  const FileDiscovery(this.projectRoot);

  /// Finds project and dependency Dart files using the runtime scanner rules.
  ///
  /// [skipTests] controls whether `test/` sources are included.
  /// [packagesToExclude] and [packagesToScan] restrict package discovery, and
  /// [filesToExclude] removes individual files. All are forwarded to
  /// [RuntimeScannerConfiguration], so this method matches what the running
  /// application would see.
  ///
  /// The returned model remains compatible with the analyzer cache pipeline,
  /// while package ownership is retained for correct package URI generation:
  ///
  /// - files are keyed by normalized absolute path, so the same file found
  ///   through multiple package roots appears once;
  /// - `.dart_tool` and `build` output are dropped defensively, even if a
  ///   configured package root would have included them;
  /// - each file records its owning package using [_packageNameFor];
  /// - [packageUris] is populated from every entry in the resolved package
  ///   configuration so later stages can resolve `package:` imports.
  Future<DiscoveredFiles> discover({
    required bool skipTests,
    required List<String> packagesToExclude,
    required List<String> packagesToScan,
    required List<File> filesToExclude,
  }) async {
    final files = DiscoveredFiles();
    final utility = FileUtility(
      (a, b) {},
      (a, b) {},
      (a, b) {},
      RuntimeScannerConfiguration(
        skipTests: skipTests,
        packagesToScan: packagesToScan,
        packagesToExclude: packagesToExclude,
        filesToExclude: filesToExclude,
      ),
      (a, b) => true,
    );

    final located = await utility.findDartFiles(projectRoot);
    final discovered = <String, File>{};
    for (final file in located.getScannableDartFiles()) {
      discovered[p.normalize(file.absolute.path)] = file;
    }

    for (final file in discovered.values) {
      final normalized = p.normalize(file.absolute.path);
      if (normalized.contains('${p.separator}.dart_tool${p.separator}') || normalized.contains('${p.separator}build${p.separator}')) {
        continue;
      }

      files.add(file, packageName: _packageNameFor(file, utility));
    }

    for (final entry in utility.packageConfig) {
      files.packageUris[entry.name] = Uri.directory(entry.absoluteRootPath);
    }

    return files;
  }

  /// Resolves the owning package using the longest matching package root.
  ///
  /// Longest-match ordering matters for nested package roots and ensures a
  /// dependency is not accidentally attributed to its containing project.
  /// [file] is normalized to an absolute path, and every package root that
  /// contains it is a candidate. Returns `null` when no configured package
  /// root contains the file (for example a source outside the project).
  String? _packageNameFor(File file, FileUtility utility) {
    final path = p.normalize(file.absolute.path);
    final candidates = utility.packageConfig.where((entry) => p.isWithin(entry.absoluteRootPath, path)).toList()
      ..sort((left, right) => right.absoluteRootPath.length.compareTo(left.absoluteRootPath.length));
    return candidates.firstOrNull?.name;
  }
}