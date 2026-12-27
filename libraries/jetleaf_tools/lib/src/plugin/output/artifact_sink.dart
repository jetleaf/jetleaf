import 'dart:collection' show SplayTreeSet;
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template jetleaf_in_memory_artifact_sink}
/// In-memory [ArtifactSink] for tests and dry runs.
///
/// Enforces the same ownership rules as the manifest sink: a delete succeeds
/// only for the owner that wrote the path.
///
/// Content and ownership are stored in two maps keyed by relative path, so the
/// sink is cheap to construct and leaves no files on disk. [read] and [readAll]
/// expose what was written so a test can assert on generated output.
///
/// ### See Also
/// - [ArtifactSink]
/// {@endtemplate}
final class InMemoryArtifactSink implements ArtifactSink {
  /// {@template jetleaf_tools_in_memory_artifact_sink_contents}
  /// Written content by relative path.
  ///
  /// [read] and [readAll] expose it; [delete] removes entries.
  /// {@endtemplate}
  final Map<String, String> _contents = {};

  /// {@template jetleaf_tools_in_memory_artifact_sink_owners}
  /// Owner recorded for each written relative path.
  ///
  /// [listOwned] and [delete] consult it to enforce ownership.
  /// {@endtemplate}
  final Map<String, String> _owners = {};

  @override
  Future<void> write({
    required String relativePath,
    required String content,
    required String owner,
  }) async {
    _contents[relativePath] = content;
    _owners[relativePath] = owner;
  }

  @override
  Future<bool> delete({
    required String relativePath,
    required String owner,
  }) async {
    if (_owners[relativePath] != owner) return false;
    _owners.remove(relativePath);
    _contents.remove(relativePath);
    return true;
  }

  @override
  Set<String> listOwned(String owner) => SplayTreeSet.of(
    _owners.entries.where((entry) => entry.value == owner).map((entry) => entry.key),
  );

  /// {@template jetleaf_tools_in_memory_artifact_sink_read}
  /// Returns the written content at [relativePath], or `null`.
  ///
  /// ### Parameters
  /// - [relativePath]: path to look up.
  ///
  /// ### Returns
  /// The stored text, or `null` when nothing was written there.
  ///
  /// ### See Also
  /// - [readAll]
  /// {@endtemplate}
  String? read(String relativePath) => _contents[relativePath];

  /// {@template jetleaf_tools_in_memory_artifact_sink_read_all}
  /// Immutable snapshot of all written content.
  ///
  /// The returned map is unmodifiable and is a copy, so it does not reflect
  /// later writes.
  ///
  /// ### Returns
  /// An unmodifiable map of relative path to content.
  ///
  /// ### See Also
  /// - [read]
  /// {@endtemplate}
  Map<String, String> readAll() => Map.unmodifiable(_contents);
}

/// {@template jetleaf_file_artifact_sink}
/// [ArtifactSink] that writes real files under a project root.
///
/// Ownership is tracked in memory for the lifetime of the sink, so a delete
/// succeeds only for the owner that wrote the path. Relative paths are joined
/// to [projectRoot] and parent directories are created on demand.
///
/// The owner map is not persisted. A manifest-backed sink can replace this one
/// without changing extensions, because both implement [ArtifactSink].
/// {@endtemplate}
final class FileArtifactSink implements ArtifactSink {
  /// {@template jetleaf_tools_file_artifact_sink_project_root}
  /// Root directory every relative artifact path is resolved against.
  ///
  /// [write] joins this directory with the requested relative path before
  /// touching the disk, and [delete] resolves the same path the same way. The
  /// owner keys stored in [_owners] stay relative, so moving the sink to
  /// another root does not invalidate the recorded ownership. The constructor
  /// does not create the directory; [write] creates missing parent directories
  /// on demand.
  ///
  /// ### See Also
  /// - [FileArtifactSink]
  /// - [write]
  /// {@endtemplate}
  final Directory projectRoot;

  /// {@template jetleaf_tools_file_artifact_sink_owners}
  /// Owner recorded for each path written during this sink's lifetime.
  ///
  /// [write] stores the requesting owner here once the file is on disk,
  /// [delete] consults it before removing anything, and [listOwned] filters it
  /// by owner. The map is memory-only and is not persisted, so a new sink
  /// starts with no ownership information even when the files it would manage
  /// still exist on disk.
  ///
  /// ### See Also
  /// - [delete]
  /// - [listOwned]
  /// {@endtemplate}
  final Map<String, String> _owners = {};

  /// {@template jetleaf_tools_file_artifact_sink_constructor}
  /// Creates a sink that writes files under [projectRoot].
  ///
  /// The root is stored as given and must already exist as a directory: the
  /// constructor does not create it. Individual writes create the parent
  /// directories of each artifact, so only the root itself needs to be
  /// present.
  ///
  /// ### Parameters
  /// - [projectRoot]: directory that relative artifact paths resolve against.
  ///
  /// ### See Also
  /// - [write]
  /// - [FileArtifactSink]
  /// {@endtemplate}
  FileArtifactSink(this.projectRoot);

  @override
  Future<void> write({
    required String relativePath,
    required String content,
    required String owner,
  }) async {
    final file = File(p.join(projectRoot.path, relativePath));
    await file.parent.create(recursive: true);
    await file.writeAsString(content, flush: true);
    _owners[relativePath] = owner;
  }

  @override
  Future<bool> delete({
    required String relativePath,
    required String owner,
  }) async {
    if (_owners[relativePath] != owner) return false;

    final file = File(p.join(projectRoot.path, relativePath));
    if (await file.exists()) await file.delete();
    _owners.remove(relativePath);
    return true;
  }

  @override
  Set<String> listOwned(String owner) {
    final paths = [
      for (final entry in _owners.entries)
        if (entry.value == owner) entry.key,
    ]..sort();
    return paths.toSet();
  }
}