import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template jetleaf_tools_discovered_files}
/// Result of file discovery: every Dart file found in the project, together
/// with the package metadata needed to resolve `package:` URIs and to attribute
/// a file to its owning package.
///
/// The collections are mutable and are populated incrementally by discovery
/// and by [add] / [merge]. They intentionally contain everything that was
/// found, including generated and build output; callers use
/// [getScannableDartFiles] or [getAnalyzableDartFiles] to obtain filtered
/// views.
///
/// Instances are consumed by the declaration builder, the reachability
/// analyzer and the cache scanners, so the maps must stay consistent with
/// [dartFiles].
/// {@endtemplate}
final class DiscoveredFiles implements PluginFileSet {
  /// All Dart files found, without filtering.
  ///
  /// This includes generated sources, `.dart_tool` and `build` output, and
  /// files excluded by the scanner getters. Use one of the filtered getters
  /// before scanning or analyzing.
  final Set<File> dartFiles = {};

  /// Mapping of package name to its root URI.
  ///
  /// Used to resolve `package:` imports, for example mapping
  /// `my_app` to `file:///path/to/my_app`. A root may be absolute or
  /// relative to the project directory.
  @override
  final Map<String, Uri> packageUris = {};

  /// Mapping of file path to the name of the package that owns it.
  ///
  /// Keys are the paths recorded by [add] (normally [File.path], which may be
  /// relative or absolute depending on discovery). Consumers that look up a
  /// file should try both its relative and absolute forms.
  @override
  final Map<String, String> packageNames = {};

  /// Gets files that can be scanned (not excluded).
  ///
  /// Excludes `.dart_tool`, `build`, the generated `_jetleaf` tree and
  /// `.g.dart` files. A new set is returned; [dartFiles] is not modified.
  Set<File> getScannableDartFiles() {
    return dartFiles
      .where((f) => !f.path.contains('/.dart_tool/'))
      .where((f) => !f.path.contains('/build/'))
      .where((f) => !f.path.contains('/${Constant.JETLEAF_GENERATED_DIR_NAME}/'))
      .where((f) => !f.path.endsWith(Constant.GENERATED_FILE_EXTENSION))
      .toSet();
  }

  /// Gets files that can be analyzed (for analyzer-based scanning).
  ///
  /// Applies the same exclusions as [getScannableDartFiles] and additionally
  /// requires the `.dart` extension, so only real Dart sources reach the
  /// analyzer. A new set is returned; [dartFiles] is not modified.
  @override
  Set<File> getAnalyzableDartFiles() {
    return dartFiles
      .where((f) => f.path.endsWith(Constant.DART_FILE_EXTENSION))
      .where((f) => !f.path.contains('/.dart_tool/'))
      .where((f) => !f.path.contains('/build/'))
      .where((f) => !f.path.contains('/${Constant.JETLEAF_GENERATED_DIR_NAME}/'))
      .where((f) => !f.path.endsWith(Constant.GENERATED_FILE_EXTENSION))
      .toSet();
  }

  /// Files under the generated proxy directory.
  ///
  /// These sources are emitted by the proxy writers. They are normally
  /// excluded from analysis as generated output, but the pod and type
  /// registries must see them: a generated repository must be injectable by
  /// its contract type, and an interception proxy must be discoverable as a
  /// subclass of the pod it wraps.
  @override
  Set<File> getGeneratedDataProxyFiles() => dartFiles
    .where((file) => file.path.replaceAll('\\', '/').contains(
      '/${Constant.JETLEAF_GENERATED_DIR_NAME}/'
      '${Constant.PROXIES_JETLEAF_GENERATED_DIR_NAME}/',
    ))
    .toSet();

  /// Adds [file] to the discovery result.
  ///
  /// When [packageName] is supplied it is recorded in [packageNames] under
  /// [File.path]. Adding the same file twice is a no-op for [dartFiles]
  /// because it is a set; a later [packageName] overwrites the earlier one.
  void add(File file, {String? packageName}) {
    dartFiles.add(file);
    if (packageName != null) {
      packageNames[file.path] = packageName;
    }
  }

  /// Merges another [DiscoveredFiles] into this one.
  ///
  /// Files are unioned and both maps are combined. For duplicate map keys the
  /// entry from [other] wins, which lets later discovery passes refine earlier
  /// metadata.
  void merge(DiscoveredFiles other) {
    dartFiles.addAll(other.dartFiles);
    packageUris.addAll(other.packageUris);
    packageNames.addAll(other.packageNames);
  }

  /// Number of discovered files, including filtered ones.
  int get length => dartFiles.length;

  /// Whether no files were discovered.
  bool get isEmpty => dartFiles.isEmpty;

  /// Whether files were discovered.
  bool get isNotEmpty => dartFiles.isNotEmpty;
}