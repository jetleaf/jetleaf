import 'dart:io';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_repository_manifest_artifact}
/// One artifact listed in the repository generation manifest.
///
/// The manifest is the generator's ownership record: cleanup and incremental
/// builds may only touch files it lists. Each artifact ties the user's source
/// contract to the generated implementation and logical pod name so stale
/// entries can be identified after a contract is renamed or deleted.
///
/// Entries are immutable value objects ([EqualsAndHashCode]) and are persisted
/// through [toJson]. Paths are project-relative and always use `/` separators,
/// so a manifest produced on one platform can be read on another.
/// {@endtemplate}
final class RepositoryManifestArtifact with EqualsAndHashCode {
  /// Project-relative path of the source contract, using `/` separators.
  ///
  /// This is the file the user authored, for example
  /// `lib/user_repository.dart`. It lets a later build detect that a contract
  /// disappeared or moved.
  final String source;

  /// String identity of the resolved contract.
  ///
  /// Typically `<libraryUri>.<ClassName>` from the resolver's symbol identity.
  /// It distinguishes two contracts with the same class name in different
  /// libraries.
  final String contract;

  /// Name of the generated implementation class.
  ///
  /// For example `$$JLData$$UserRepository`. Used to match manifest entries
  /// against declarations found during the next build.
  final String implementation;

  /// Project-relative path of the generated file, using `/` separators.
  ///
  /// This is the only file the generator owns for this artifact and the only
  /// one cleanup may delete.
  final String output;

  /// Logical pod name assigned to the repository.
  ///
  /// The name the implementation is registered under at runtime, for example
  /// `userRepository`. It is recorded so diagnostics can connect a generated
  /// file to the pod it defines.
  final String podName;

  /// {@macro jetleaf_tools_repository_manifest_artifact}
  const RepositoryManifestArtifact({
    required this.source,
    required this.contract,
    required this.implementation,
    required this.output,
    required this.podName,
  });

  /// Converts the artifact to its JSON representation.
  ///
  /// Keys are stable (`source`, `contract`, `implementation`, `output`,
  /// `podName`) because the manifest is a persisted schema read by later
  /// builds.
  Map<String, Object?> toJson() => {
    'source': source,
    'contract': contract,
    'implementation': implementation,
    'output': output,
    'podName': podName,
  };

  /// {@macro jetleaf_tools_repository_manifest_artifact}
  @override
  List<Object?> equalizedProperties() => [
    source,
    contract,
    implementation,
    output,
    podName,
  ];
}

/// {@template jetleaf_tools_repository_manifest_writer}
/// Writes the manifest that records the generator's output.
///
/// A writer receives every artifact emitted by one build and persists them as
/// the generator's ownership record. Implementations are replaceable so
/// projects can persist the manifest in a different format (for example a YAML
/// file or a build-system database) without changing the AOT writer.
///
/// Implementations must:
/// - create the destination directory when it does not exist;
/// - overwrite their own manifest file deterministically;
/// - never delete generated sources or unrelated files: the manifest is an
///   index, not the output itself.
/// {@endtemplate}
abstract interface class RepositoryManifestWriter {
  /// Writes [artifacts] into [outputDirectory].
  ///
  /// Called once per build with the complete artifact list, so the result is a
  /// full snapshot rather than an incremental update. Removing an artifact
  /// from the list is how a later build records its deletion.
  Future<void> write({
    required Directory outputDirectory,
    required List<RepositoryManifestArtifact> artifacts,
  });
}