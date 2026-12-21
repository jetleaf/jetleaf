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

import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:path/path.dart' as p;

/// {@template jetleaf_data_lazy_manifest_artifact}
/// One generated lazy-accessor file recorded in the lazy manifest.
///
/// The manifest is the generator's ownership record: it connects the entity
/// source to the generated extension and lists the relationship properties it
/// covers, so a later build can detect stale output after a rename or delete.
/// {@endtemplate}
final class LazyManifestArtifact with EqualsAndHashCode {
  /// Project-relative path of the entity source, using `/` separators.
  final String source;

  /// Simple name of the entity class.
  final String entity;

  /// Name of the generated extension.
  final String extension;

  /// Project-relative path of the generated file, using `/` separators.
  final String output;

  /// Relationship properties covered by the generated extension.
  final List<String> properties;

  /// {@macro jetleaf_data_lazy_manifest_artifact}
  const LazyManifestArtifact({
    required this.source,
    required this.entity,
    required this.extension,
    required this.output,
    required this.properties,
  });

  /// Converts the artifact to its stable JSON representation.
  Map<String, Object?> toJson() => {
    'source': source,
    'entity': entity,
    'extension': extension,
    'output': output,
    'properties': properties,
  };

  @override
  List<Object?> equalizedProperties() => [
    source,
    entity,
    extension,
    output,
    properties,
  ];
}

/// {@template jetleaf_data_lazy_manifest_writer}
/// Persists the artifacts produced by the lazy relationship generator.
///
/// Implementations overwrite their own manifest deterministically and never
/// delete generated sources: the manifest is an index, not the output.
/// {@endtemplate}
abstract interface class LazyManifestWriter {
  /// Writes [artifacts] into [outputDirectory].
  Future<void> write({
    required Directory outputDirectory,
    required List<LazyManifestArtifact> artifacts,
  });
}

/// {@template jetleaf_data_json_lazy_manifest_writer}
/// JSON implementation of [LazyManifestWriter].
///
/// The document lives at `.jetleaf/proxy/lazy_manifest.json` and is a full
/// snapshot:
///
/// ```json
/// {
///   "generator": "jetleaf_data_lazy",
///   "schemaVersion": 1,
///   "artifacts": [
///     {
///       "source": "lib/user.dart",
///       "entity": "User",
///       "extension": "$UserLazy",
///       "output": "lib/_jetleaf/proxies/data/lazy/user.lazy.dart",
///       "properties": ["profile", "orders"]
///     }
///   ]
/// }
/// ```
///
/// When [artifactSink] is supplied the manifest is written through it, so the
/// build extension keeps ownership of everything it produces.
/// {@endtemplate}
final class JsonLazyManifestWriter implements LazyManifestWriter {
  /// Manifest schema version.
  static const int DEFAULT_SCHEMA_VERSION = 1;

  /// Generator identifier recorded in the manifest.
  final String generator;

  /// Manifest schema version recorded in the manifest.
  final int schemaVersion;

  /// Optional owner-scoped sink used instead of the filesystem.
  final ArtifactSink? artifactSink;

  /// Owner recorded on writes through [artifactSink].
  final String owner;

  /// {@macro jetleaf_data_json_lazy_manifest_writer}
  const JsonLazyManifestWriter({
    this.generator = 'jetleaf_data_lazy',
    this.schemaVersion = DEFAULT_SCHEMA_VERSION,
    this.artifactSink,
    this.owner = 'jetleaf.data.lazy',
  });

  /// Encodes [artifacts] as the persisted manifest document.
  String encode(List<LazyManifestArtifact> artifacts) => const JsonEncoder.withIndent('  ').convert({
    'generator': generator,
    'schemaVersion': schemaVersion,
    'artifacts': [for (final artifact in artifacts) artifact.toJson()],
  });

  @override
  Future<void> write({
    required Directory outputDirectory,
    required List<LazyManifestArtifact> artifacts,
  }) async {
    final content = encode(artifacts);
    if (artifactSink != null) {
      await artifactSink!.write(
        relativePath: p.join(
          Constant.WORKSPACE_DIR_NAME,
          Constant.PROXY_DIR_NAME,
          'lazy_manifest.json',
        ),
        content: content,
        owner: owner,
      );
      return;
    }

    await outputDirectory.create(recursive: true);
    final file = File(p.join(outputDirectory.path, 'lazy_manifest.json'));
    await file.writeAsString(content);
  }
}
