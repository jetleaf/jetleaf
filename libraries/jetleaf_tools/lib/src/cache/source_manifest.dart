import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:jetleaf_core/lang.dart';

/// Snapshots the project's Dart sources as `relative path -> mtime (ms)`.
///
/// Shared by the cache writer (which persists the manifest) and the cache
/// manager (which validates it), so both sides always describe the same file
/// set. `lib/` and `bin/` are always included; `test/` is included when
/// [forTests] is true, matching the production/test cache split.
Map<String, int> collectSourceFileEntries(Directory projectRoot, {
  bool forTests = false,
}) {
  final entries = <String, int>{};
  final scanDirs = forTests ? ['lib', 'bin', 'test'] : ['lib', 'bin'];
  for (final dirName in scanDirs) {
    final dir = Directory(p.join(projectRoot.path, dirName));
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith(Constant.DART_FILE_EXTENSION)) continue;
      final relative = p.relative(entity.path, from: projectRoot.path);
      entries[relative] = entity.statSync().modified.millisecondsSinceEpoch;
    }
  }
  
  return entries;
}
