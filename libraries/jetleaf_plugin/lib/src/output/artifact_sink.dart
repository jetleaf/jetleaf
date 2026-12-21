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

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_plugin_artifact_sink}
/// Owner-scoped output for files an extension generates.
///
/// Every artifact is written under an owner id (usually the extension id) so
/// the host can list, replace, or delete exactly what that extension produced
/// and never another extension's files. Paths are relative to the project root
/// and the sink resolves them.
///
/// Extensions obtain it from `PluginContext.obtainArtifacts()`. The SPI hides
/// whether output is kept in memory (tests, dry runs) or written to disk.
///
/// ### Contract and invariants
/// - A path has at most one owner: the owner passed to its latest [write].
/// - [delete] succeeds only for the owner recorded for the path.
/// - [listOwned] returns only paths that owner currently holds.
///
/// ### Example
/// ```dart
/// final sink = context.obtainArtifacts();
/// await sink.write(
///   relativePath: 'generated/user.g.dart',
///   content: source,
///   owner: 'user-generator',
/// );
/// final owned = sink.listOwned('user-generator');
/// ```
///
/// ### See Also
/// - [DiagnosticSink]
/// - `PluginContext`
/// {@endtemplate}
abstract interface class ArtifactSink {
  /// {@template jetleaf_plugin_artifact_sink_class}
  /// Reflective [Class] handle for [ArtifactSink].
  ///
  /// A [Class] descriptor is the runtime representation of a Dart type: its
  /// name, the package that declares it ([PackageNames.PLUGIN]) and its generic
  /// information. The framework's reflection layer keys type registries by
  /// these descriptors, so a stable handle lets code refer to the interface
  /// without building a new descriptor each time.
  ///
  /// The handle is created lazily on first access and reused afterwards. It
  /// carries no link declaration and uses the current protection domain.
  ///
  /// ### See Also
  /// - [Class]
  /// {@endtemplate}
  static final Class<ArtifactSink> CLASS = Class<ArtifactSink>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_artifact_sink_write}
  /// Writes [content] to [relativePath] on behalf of [owner].
  ///
  /// [relativePath] is resolved against the project root. Writing the same path
  /// again replaces the content, and the owner recorded for it becomes the
  /// owner passed to the latest write, so a different owner that rewrites a
  /// path takes it over. Implementations create missing parent directories and
  /// flush the output before the future completes.
  ///
  /// ### Parameters
  /// - [relativePath]: destination path, relative to the project root.
  /// - [content]: the text to store.
  /// - [owner]: id recorded as the artifact's owner; normally the extension id.
  ///
  /// ### Returns
  /// A future that completes once the content is stored.
  ///
  /// ### Throws
  /// File-system errors from the underlying operations (for example a read-only
  /// directory or a missing permission) when output is written to disk.
  ///
  /// ### See Also
  /// - [delete]
  /// - [listOwned]
  /// {@endtemplate}
  Future<void> write({
    required String relativePath,
    required String content,
    required String owner,
  });

  /// {@template jetleaf_plugin_artifact_sink_delete}
  /// Deletes [relativePath] when [owner] owns it.
  ///
  /// Ownership is checked against the owner recorded by [write]. A path written
  /// by another owner, or never written through this sink, is left untouched.
  ///
  /// ### Parameters
  /// - [relativePath]: path to remove.
  /// - [owner]: id that must match the recorded owner.
  ///
  /// ### Returns
  /// `true` when the path was owned by [owner] and its ownership was removed
  /// (the file is deleted when it still exists on disk); `false` when the path
  /// is unknown or belongs to another owner.
  ///
  /// ### Notes
  /// The disk-backed sink tracks ownership in memory only, so a new sink
  /// instance cannot delete files written by a previous one, even though the
  /// files still exist.
  /// {@endtemplate}
  Future<bool> delete({required String relativePath, required String owner});

  /// {@template jetleaf_plugin_artifact_sink_list_owned}
  /// Returns the sorted paths owned by [owner].
  ///
  /// The result reflects the writes recorded by this sink, not the file
  /// system, and is sorted so repeated calls are deterministic. It is empty
  /// when the owner wrote nothing or everything it wrote was deleted.
  ///
  /// ### Parameters
  /// - [owner]: id to filter by.
  ///
  /// ### Returns
  /// A set of project-relative paths in sorted order.
  /// {@endtemplate}
  Set<String> listOwned(String owner);
}
