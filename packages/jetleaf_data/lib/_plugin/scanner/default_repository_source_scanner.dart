import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:path/path.dart' as p;

import './repository_source_scanner.dart';

/// {@template jetleaf_data_default_repository_source_scanner}
/// Default [RepositorySourceScanner].
///
/// Every `.dart` file under `lib/` is included except generated output:
/// the `_jetleaf` tree, `.g.dart` files and `.freezed.dart` files. Generated
/// files are excluded so a previous build can never be treated as user input.
///
/// ### Inclusion rules
/// | Rule | Effect |
/// | --- | --- |
/// | File must end with `.dart` | Non-Dart assets are ignored |
/// | Path must not be in [excludedRootDirectories] | Generated registry and proxy trees are ignored |
/// | Path must not end with [excludedSuffixes] | Generated `.g.dart` / `.freezed.dart` sources are ignored |
/// | Symlinks are not followed | No cycles, no duplicate targets |
///
/// Both exclusion sets are constructor parameters, so a project can extend the
/// defaults without subclassing.
///
/// ### Example
/// ```dart
/// const scanner = DefaultRepositorySourceScanner();
/// final files = await scanner.scan(Directory('my_app/lib'));
///
/// // Add a custom generated directory:
/// final custom = DefaultRepositorySourceScanner(
///   excludedRootDirectories: {
///     ...DefaultRepositorySourceScanner.DEFAULT_EXCLUDED_ROOT_DIRECTORIES,
///     'generated',
///   },
/// );
/// ```
/// {@endtemplate}
final class DefaultRepositorySourceScanner implements RepositorySourceScanner {
  /// Directory names, relative to `lib/`, that contain generated output.
  ///
  /// Defaults to the Jetleaf generated tree (`_jetleaf`). Matching is
  /// separator-aware: `_jetleaf` matches `_jetleaf/...` but not
  /// `_jetleaf_extra/...`.
  static const Set<String> DEFAULT_EXCLUDED_ROOT_DIRECTORIES = {
    Constant.JETLEAF_GENERATED_DIR_NAME,
  };

  /// File suffixes that identify generated output.
  ///
  /// Defaults to `.g.dart` and `.freezed.dart`.
  static const List<String> DEFAULT_EXCLUDED_SUFFIXES = [
    Constant.GENERATED_FILE_EXTENSION,
    Constant.FREEZED_FILE_EXTENSION,
  ];

  /// Directory names, relative to `lib/`, that are excluded.
  final Set<String> excludedRootDirectories;

  /// File suffixes that are excluded.
  final List<String> excludedSuffixes;

  /// {@macro jetleaf_data_default_repository_source_scanner}
  const DefaultRepositorySourceScanner({
    this.excludedRootDirectories = DEFAULT_EXCLUDED_ROOT_DIRECTORIES,
    this.excludedSuffixes = DEFAULT_EXCLUDED_SUFFIXES,
  });

  /// Lists analyzable Dart files under [libDirectory], sorted by path.
  ///
  /// Walks [libDirectory] recursively without following links, keeps regular
  /// `.dart` files whose path is not excluded by [isExcluded], and sorts the
  /// absolute paths so repeated builds see the same order.
  @override
  Future<List<String>> scan(Directory libDirectory) async {
    final files = <String>[];
    await for (final entity in libDirectory.list(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith(Constant.DART_FILE_EXTENSION)) {
        continue;
      }
      final relative = p.relative(entity.path, from: libDirectory.path);
      if (isExcluded(relative)) continue;
      files.add(entity.path);
    }
    files.sort();
    return files;
  }

  /// Whether [relativePath] (relative to `lib/`) belongs to generated output.
  ///
  /// A path is excluded when it equals an excluded directory or starts with it
  /// followed by the platform separator, or when it ends with an excluded
  /// suffix. The separator check keeps similarly named user directories
  /// (`_jetleaf_extra`) included.
  bool isExcluded(String relativePath) {
    for (final directory in excludedRootDirectories) {
      if (relativePath == directory || relativePath.startsWith('$directory${p.separator}')) {
        return true;
      }
    }
    return excludedSuffixes.any(relativePath.endsWith);
  }
}