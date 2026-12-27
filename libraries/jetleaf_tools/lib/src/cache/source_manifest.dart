import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_source_manifest_collect_source_file_entries}
/// Snapshots the project's Dart sources as a map of relative path to
/// modification time in milliseconds since the epoch.
///
/// The manifest is the cheap change detector behind the scan cache: instead of
/// hashing file contents, the cache stores this path/timestamp map and later
/// compares it with a freshly collected one. If any file was added, removed or
/// touched, the manifests differ and the cache is treated as stale. The cache
/// writer persists the manifest and the cache manager validates it, so both
/// sides call this function and always describe exactly the same file set.
///
/// ### Parameters
/// - [projectRoot]: the directory that paths are made relative to. Only its
///   `lib/`, `bin/` and, for tests, `test/` subdirectories are scanned; other
///   top-level directories are ignored.
/// - [forTests]: when `true`, the `test/` tree is included as well. This
///   mirrors the production/test cache split, where the test cache must react
///   to changes in test sources that the production cache does not care about.
///   Defaults to `false`.
///
/// ### Returns
/// A map whose keys are paths relative to [projectRoot] (using the platform
/// separator produced by `package:path`) and whose values are each file's
/// modification time in milliseconds. The map is empty when none of the scan
/// directories exist or contain Dart files.
///
/// ### Behavior
/// - Each scan directory that does not exist is skipped silently rather than
///   throwing, so a project without `bin/` or `test/` is handled normally.
/// - Directory listings are recursive but do not follow symbolic links
///   (`followLinks: false`), so linked trees are not traversed twice or cycled.
/// - Only regular files ending in [Constant.DART_FILE_EXTENSION] are recorded;
///   directories, links and non-Dart files are skipped.
/// - Later entries overwrite earlier ones with the same relative path, though a
///   path can only be produced once per scan.
/// - Files under the generated `lib/_jetleaf/` tree are ignored. They are build
///   outputs that the build itself rewrites after the cache snapshot is taken,
///   so including them would make every freshly written cache look stale.
///
/// ### Notes
/// The timestamp is taken from [File.statSync], so filesystems with coarse
/// timestamp resolution may report the same value for two different edits; the
/// cache manager compensates with a one-second tolerance when diffing. The
/// manifest records metadata only, never file contents.
///
/// ### Example
/// ```dart
/// final manifest = collectSourceFileEntries(Directory.current, forTests: true);
/// for (final entry in manifest.entries) {
///   print('${entry.key} -> ${entry.value}');
/// }
/// ```
///
/// ### See Also
/// - [Constant]
/// - [Directory]
/// - [File]
/// {@endtemplate}
Map<String, int> collectSourceFileEntries(Directory projectRoot, {
  bool forTests = false,
}) {
  final entries = <String, int>{};
  final scanDirs = forTests ? ['lib', 'bin', 'test'] : ['lib', 'bin'];
  // Generated artifacts are rewritten by the build after the cache snapshot,
  // so they must not participate in change detection.
  final generatedPrefix =
      '${p.join(Constant.LIB, Constant.JETLEAF_GENERATED_DIR_NAME)}${p.separator}';
  for (final dirName in scanDirs) {
    final dir = Directory(p.join(projectRoot.path, dirName));
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith(Constant.DART_FILE_EXTENSION)) continue;
      final relative = p.relative(entity.path, from: projectRoot.path);
      if (relative.startsWith(generatedPrefix)) continue;
      entries[relative] = entity.statSync().modified.millisecondsSinceEpoch;
    }
  }
  
  return entries;
}