import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:path/path.dart' as p;

import 'repository_manifest_writer.dart';

/// {@template jetleaf_tools_json_repository_manifest_writer}
/// JSON implementation of [RepositoryManifestWriter].
///
/// The file is `repository_manifest.json` inside the directory supplied by
/// the caller. The AOT writer places it under `.jetleaf/proxy/`, the workspace
/// directory reserved for proxy manifests and tooling metadata.
///
/// The document is a full snapshot of the build:
///
/// ```json
/// {
///   "generator": "jetleaf_data_proxy",
///   "schemaVersion": 1,
///   "artifacts": [
///     {
///       "source": "lib/user_repository.dart",
///       "contract": "package:app/user_repository.dart.UserRepository",
///       "implementation": "$$JLData$$UserRepository",
///       "output": "_jetleaf/proxies/data/user_repository_user_repository.proxy.dart",
///       "podName": "userRepository"
///     }
///   ]
/// }
/// ```
///
/// Output is pretty-printed with two-space indentation for stable diffs. The
/// manifest records ownership only; the generated Dart sources are written
/// separately.
/// {@endtemplate}
final class JsonRepositoryManifestWriter implements RepositoryManifestWriter {
  /// Default manifest schema version.
  ///
  /// Bumped when the persisted document shape changes incompatibly, so
  /// readers can reject or migrate older manifests.
  static const int DEFAULT_SCHEMA_VERSION = 1;

  /// Generator identifier written to the manifest.
  ///
  /// Defaults to [Constant.DATA_PROXY_GENERATOR_NAME] and identifies which
  /// tool owns the listed artifacts.
  final String generator;

  /// Manifest schema version written to the manifest.
  final int schemaVersion;

  /// {@macro jetleaf_tools_json_repository_manifest_writer}
  const JsonRepositoryManifestWriter({
    this.generator = Constant.DATA_PROXY_GENERATOR_NAME,
    this.schemaVersion = DEFAULT_SCHEMA_VERSION,
  });

  /// Writes `repository_manifest.json` into [outputDirectory].
  ///
  /// Creates [outputDirectory] recursively, encodes the generator identity,
  /// schema version and every artifact's [RepositoryManifestArtifact.toJson],
  /// and overwrites the manifest file. Other files in the directory are left
  /// untouched.
  @override
  Future<void> write({
    required Directory outputDirectory,
    required List<RepositoryManifestArtifact> artifacts,
  }) async {
    await outputDirectory.create(recursive: true);
    final file = File(p.join(outputDirectory.path, Constant.REPOSITORY_MANIFEST_FILE_NAME));
    final content = const JsonEncoder.withIndent('  ').convert({
      'generator': generator,
      'schemaVersion': schemaVersion,
      'artifacts': [for (final artifact in artifacts) artifact.toJson()],
    });
    await file.writeAsString(content);
  }
}