import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:path/path.dart' as p;

import '../../cache/indexer/discovered_files.dart';

/// {@template jetleaf_tools_project_extension_snapshot_data}
/// Declaration model handed from a build to its extension subprocess.
///
/// Bundles the two values the child needs to assemble a `PluginContext`
/// without repeating discovery and analysis: the discovered source set with
/// its package metadata, and the declarations the parent already materialized.
///
/// It is a plain value holder. [ProjectExtensionSnapshot.read] returns it only
/// when both the files manifest and the component cache were readable.
/// {@endtemplate}
final class ProjectExtensionSnapshotData {
  /// {@template jetleaf_tools_project_extension_snapshot_data_files}
  /// Discovered sources and package metadata.
  ///
  /// Reconstructed from `files.json`: [DiscoveredFiles.dartFiles] keeps the
  /// recorded paths as [File] objects, while `packageUris` and `packageNames`
  /// are restored verbatim. It contains every path the parent recorded,
  /// including generated and dependency sources.
  /// {@endtemplate}
  final DiscoveredFiles files;

  /// {@template jetleaf_tools_project_extension_snapshot_data_components}
  /// Declarations already built by the parent process.
  ///
  /// Deserialized from `components.bin` through `CacheSerializer`, so they are
  /// the same [ClassDeclaration] model the parent used for proxy emission,
  /// reachability and the extension pipeline. The list is empty for a project
  /// with no declarations.
  /// {@endtemplate}
  final List<ClassDeclaration> components;

  /// {@template jetleaf_tools_project_extension_snapshot_data_constructor}
  /// Creates a snapshot payload from its two parts.
  ///
  /// Both arguments are required and stored as given; no validation or
  /// copying is performed.
  /// {@endtemplate}
  const ProjectExtensionSnapshotData({
    required this.files,
    required this.components,
  });
}

/// {@template jetleaf_tools_project_extension_snapshot}
/// On-disk hand-off of the parent build's discovery result and declarations.
///
/// Project extensions run in a subprocess that loads project code. Without a
/// snapshot that process repeats the whole discovery and declaration analysis
/// the parent just finished. Writing them under `.jetleaf/build/` lets the
/// child start from the same model instead, and the directory is removed once
/// the child exits.
///
/// ### Layout
/// ```text
/// .jetleaf/build/extension_snapshot/
/// ├── files.json       <-- dart file paths, packageUris, packageNames
/// └── components.bin   <-- CacheSerializer payload of ClassDeclarations
/// ```
///
/// ### Lifecycle
/// 1. The parent calls [write] once its declaration model is final (after
///    proxy emission and the follow-up re-index).
/// 2. The parent spawns the extension entrypoint and appends [argument] to its
///    command line.
/// 3. The child calls [fromArguments] and [read], then uses the data when it
///    is available.
/// 4. The parent calls [delete] when the child exits, so the hand-off never
///    outlives the run.
///
/// ### Failure handling
/// Reading is best effort: a missing, corrupt or stale snapshot returns `null`
/// and the caller falls back to a normal discovery + analysis pass.
/// {@endtemplate}
final class ProjectExtensionSnapshot {
  /// {@template jetleaf_tools_project_extension_snapshot_argument_flag}
  /// Prefix of the command-line flag carrying the snapshot directory.
  ///
  /// The complete argument is `--jetleaf-extension-snapshot=<directory>`, as
  /// produced by [argument]. Matching is prefix-based, so the flag may appear
  /// anywhere in the child's argument list.
  /// {@endtemplate}
  static const String argumentFlag = '--jetleaf-extension-snapshot=';

  /// Directory name under `.jetleaf/build/` that holds the hand-off files.
  static const String _directoryName = 'extension_snapshot';

  /// {@template jetleaf_tools_project_extension_snapshot_directory}
  /// Directory holding `files.json` and `components.bin`.
  ///
  /// It is normally `<projectRoot>/.jetleaf/build/extension_snapshot`, but a
  /// handle can point anywhere: [fromArguments] trusts the path it is given.
  /// The directory may not exist yet (before [write]) or any more (after
  /// [delete]); both [read] and [delete] handle that.
  /// {@endtemplate}
  final Directory directory;

  /// {@template jetleaf_tools_project_extension_snapshot_constructor}
  /// Creates a handle over [directory].
  ///
  /// The directory is stored as given and is not created or checked here. Use
  /// [write] to populate one, or [read] to consume an existing one.
  /// {@endtemplate}
  const ProjectExtensionSnapshot(this.directory);

  /// {@template jetleaf_tools_project_extension_snapshot_write}
  /// Writes [files] and [components] for [projectRoot] and returns the handle.
  ///
  /// Creates `<projectRoot>/.jetleaf/build/extension_snapshot/` and persists:
  /// - `files.json`: the Dart file paths plus `packageUris` (as strings) and
  ///   `packageNames`;
  /// - `components.bin`: [components] encoded with `CacheSerializer` and an
  ///   empty file manifest, since the snapshot is keyed by argument rather than
  ///   by source freshness.
  ///
  /// Both files are flushed before returning, so the child can read them as
  /// soon as it starts. Existing contents are overwritten.
  ///
  /// ### Parameters
  /// - [projectRoot]: project whose `.jetleaf/build/` receives the snapshot.
  /// - [files]: discovery result to hand over.
  /// - [components]: declarations to hand over.
  ///
  /// ### Returns
  /// A handle whose [directory] is the written location.
  ///
  /// ### Throws
  /// I/O errors from creating the directory or writing either file.
  /// {@endtemplate}
  static Future<ProjectExtensionSnapshot> write({
    required Directory projectRoot,
    required DiscoveredFiles files,
    required List<ClassDeclaration> components,
  }) async {
    final directory = Directory(
      p.join(projectRoot.path, Constant.WORKSPACE_DIR_NAME, 'build', _directoryName),
    );
    await directory.create(recursive: true);

    final manifest = <String, Object?>{
      'dartFiles': [for (final file in files.dartFiles) file.path],
      'packageUris': {
        for (final entry in files.packageUris.entries)
          entry.key: entry.value.toString(),
      },
      'packageNames': files.packageNames,
    };
    await File(
      p.join(directory.path, 'files.json'),
    ).writeAsString(jsonEncode(manifest), flush: true);
    await File(
      p.join(directory.path, 'components.bin'),
    ).writeAsBytes(CacheSerializer.serialize(components, const {}), flush: true);

    return ProjectExtensionSnapshot(directory);
  }

  /// {@template jetleaf_tools_project_extension_snapshot_from_arguments}
  /// Reads the snapshot handle from [args], or `null` when absent.
  ///
  /// Returns a handle for the first argument starting with [argumentFlag] whose
  /// value is non-empty. The path is not validated against the project root or
  /// the filesystem; [read] decides whether it is usable.
  ///
  /// ### Parameters
  /// - [args]: the child process arguments, typically the `args` received by
  ///   `main`.
  ///
  /// ### Returns
  /// A handle, or `null` when no matching argument is present.
  /// {@endtemplate}
  static ProjectExtensionSnapshot? fromArguments(List<String> args) {
    for (final arg in args) {
      if (arg.startsWith(argumentFlag)) {
        final value = arg.substring(argumentFlag.length);
        if (value.isNotEmpty) return ProjectExtensionSnapshot(Directory(value));
      }
    }
    return null;
  }

  /// {@template jetleaf_tools_project_extension_snapshot_argument}
  /// Argument that makes a child process use this snapshot.
  ///
  /// Formats as `--jetleaf-extension-snapshot=<directory.path>` and is read
  /// back by [fromArguments]. The getter does not check that the directory
  /// exists.
  /// {@endtemplate}
  String get argument => '$argumentFlag${directory.path}';

  /// {@template jetleaf_tools_project_extension_snapshot_read}
  /// Loads the snapshot, or returns `null` when it is missing or unreadable.
  ///
  /// Reads `files.json` and `components.bin` from [directory], rebuilds a
  /// [DiscoveredFiles] (file paths as [File] objects, `packageUris` parsed as
  /// [Uri], `packageNames` copied) and deserializes the declarations through
  /// `CacheSerializer`.
  ///
  /// ### Returns
  /// A [ProjectExtensionSnapshotData] when both files exist and parse,
  /// otherwise `null`. Any error - missing files, malformed JSON, an
  /// unsupported cache version, an I/O failure - is swallowed, because a
  /// snapshot is an optional optimization: the caller must fall back to normal
  /// discovery and analysis.
  /// {@endtemplate}
  Future<ProjectExtensionSnapshotData?> read() async {
    try {
      final filesFile = File(p.join(directory.path, 'files.json'));
      final componentsFile = File(p.join(directory.path, 'components.bin'));
      if (!filesFile.existsSync() || !componentsFile.existsSync()) return null;

      final manifest = jsonDecode(await filesFile.readAsString()) as Map<String, dynamic>;
      final files = DiscoveredFiles();
      for (final path in (manifest['dartFiles'] as List).cast<String>()) {
        files.dartFiles.add(File(path));
      }
      (manifest['packageUris'] as Map<String, dynamic>).forEach((key, value) => files.packageUris[key] = Uri.parse(value as String));
      (manifest['packageNames'] as Map<String, dynamic>).forEach((key, value) => files.packageNames[key] = value as String);

      final components = CacheSerializer.deserialize(await componentsFile.readAsBytes()).components;
      return ProjectExtensionSnapshotData(files: files, components: components);
    } catch (_) {
      return null;
    }
  }

  /// {@template jetleaf_tools_project_extension_snapshot_delete}
  /// Removes the snapshot directory if it exists.
  ///
  /// Recursive and idempotent: a missing directory is a no-op. The parent calls
  /// it in a `finally` block so the hand-off never outlives the child run.
  /// {@endtemplate}
  Future<void> delete() async {
    if (directory.existsSync()) await directory.delete(recursive: true);
  }
}
