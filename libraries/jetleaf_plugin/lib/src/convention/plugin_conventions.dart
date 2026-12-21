// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

/// {@template jetleaf_plugin_conventions}
/// Directory conventions for plugin code.
///
/// A package that ships build-time behavior keeps it under `lib/_plugin/`,
/// next to the generated `lib/_jetleaf/` tree:
///
/// ```text
/// my_package/
///   lib/
///     _plugin/
///       extension/       extension entry points
///       contract/        contract resolution
///       emitter/         source emission
///       manifest/        artifact manifests
///       scanner/         source scanning
///       validator/       generated-source validation
///     my_package.dart    the runtime barrel (does not export _plugin)
/// ```
///
/// The leading underscore marks the directory as internal by convention: it is
/// not exported from the package's runtime barrel, and applications import the
/// public SPI from `package:jetleaf_plugin/jetleaf_plugin.dart` instead.
///
/// The SPI package (`jetleaf_plugin`) and the host (`jetleaf_tools`) are the
/// toolchain itself, not plugin implementations, so they keep their own
/// layouts.
///
/// ### Contract and invariants
/// - [DIRECTORY] is the single segment `_plugin`, and [LIBRARY_PATH] is always
///   `lib/` followed by it.
/// - [path] returns a path rooted at [LIBRARY_PATH]; it neither normalises
///   separators nor resolves `..`.
/// - [isPluginPath] matches `_plugin` as a path segment, not as a substring of
///   a longer segment.
///
/// ### Notes
/// Everything here is a constant or a pure string helper: no file-system access
/// happens, so the conventions can be used during analysis and in tests without
/// IO.
///
/// ### Example
/// ```dart
/// final dir = PluginConventions.path('extension');
/// print(dir); // lib/_plugin/extension
/// print(PluginConventions.isPluginPath(dir)); // true
/// ```
/// {@endtemplate}
abstract final class PluginConventions {
  /// {@template jetleaf_plugin_conventions_directory}
  /// The directory name for plugin implementations: `_plugin`.
  ///
  /// This is the bare segment, without a parent path. [LIBRARY_PATH] is built
  /// from it and [isPluginPath] matches it as a segment. The leading underscore
  /// marks the directory as internal by convention, so it is not exported from
  /// a package's runtime barrel.
  /// {@endtemplate}
  static const String DIRECTORY = '_plugin';

  /// {@template jetleaf_plugin_conventions_library_path}
  /// The plugin directory relative to a package root: `lib/_plugin`.
  ///
  /// It combines `lib/` with [DIRECTORY] and is the base for every path
  /// produced by [path]. The value is always forward-slash separated, even on
  /// Windows, because it describes a package-relative source path rather than a
  /// native file-system path.
  /// {@endtemplate}
  static const String LIBRARY_PATH = 'lib/$DIRECTORY';

  /// {@template jetleaf_plugin_conventions_path}
  /// Joins [relative] under [LIBRARY_PATH].
  ///
  /// ### Parameters
  /// - [relative]: a path fragment such as `extension` or
  ///   `manifest/assets.json`. It is appended verbatim, so a leading separator
  ///   or `..` is not normalised away.
  ///
  /// ### Returns
  /// The string `$LIBRARY_PATH/$relative`, for example `lib/_plugin/extension`.
  ///
  /// ### Notes
  /// The helper performs no file-system access and no separator conversion; it
  /// is pure string concatenation used when computing where plugin code should
  /// be written or read.
  /// {@endtemplate}
  static String path(String relative) => '$LIBRARY_PATH/$relative';

  /// {@template jetleaf_plugin_conventions_is_plugin_path}
  /// Returns `true` when [path] is inside a `_plugin` directory.
  ///
  /// ### Parameters
  /// - [path]: a file or directory path, in either `/` or `\` form.
  ///
  /// ### Returns
  /// `true` when the normalised path contains a `_plugin/` segment or starts
  /// with `_plugin/`; otherwise `false`.
  ///
  /// ### Behavior
  /// Backslashes are first replaced with forward slashes, so Windows paths are
  /// recognised. The check is purely textual: it does not resolve symlinks,
  /// `..` or query the file system.
  ///
  /// ### Notes
  /// The trailing separator is required. A bare `lib/_plugin` without anything
  /// after it does not match, while `lib/_plugin/extension` does. A name that
  /// merely contains `_plugin` inside a longer segment, such as
  /// `my_plugin_tools/`, does not match either.
  /// {@endtemplate}
  static bool isPluginPath(String path) =>
      path.replaceAll('\\', '/').contains('/$DIRECTORY/') ||
      path.replaceAll('\\', '/').startsWith('$DIRECTORY/');
}
