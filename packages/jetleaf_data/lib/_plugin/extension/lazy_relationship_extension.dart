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
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

import '../lazy/lazy_manifest_writer.dart';
import '../lazy/lazy_relationship_writer.dart';
import './data_repository_extension.dart';

/// {@template jetleaf_data_lazy_relationship_extension}
/// Build extension that generates explicit async accessors for `@Lazy()`
/// relationship fields.
///
/// It joins [PluginPhase.generation] after
/// [DataRepositoryExtension] and delegates to [LazyRelationshipWriter].
/// Running after the repository extension matters because both contribute to
/// `lib/_jetleaf/proxies/data/`: the repository extension recreates that tree,
/// so lazy output is written afterwards and survives.
///
/// ### Inputs
/// - the project root and package name from the [PluginContext];
/// - the shared analyzer and package graph;
/// - the artifact and diagnostic sinks.
///
/// ### Outputs
/// - `lib/_jetleaf/proxies/data/lazy/<entity>.lazy.dart`;
/// - `.jetleaf/proxy/lazy_manifest.json`.
///
/// Generated files stay under the data proxy directory, so the host's
/// generated-data-proxy discovery already treats them as build output: they
/// are excluded from normal analysis but remain visible to reachability and
/// declaration building.
///
/// ### Opt-in
/// The writer only emits an extension for an `@Entity` field annotated with
/// `@Lazy()`. No annotation means no generated code.
///
/// ### See Also
/// - [LazyRelationshipWriter]
/// - [DataRepositoryExtension]
/// {@endtemplate}
final class LazyRelationshipExtension extends AbstractPluginExtension {
  /// Stable identifier of the extension: `jetleaf.data.lazy`.
  static const String ID = 'jetleaf.data.lazy';

  /// Reflective [Class] handle for [LazyRelationshipExtension].
  static final Class<LazyRelationshipExtension> CLASS =
      Class<LazyRelationshipExtension>(null, PackageNames.DATA);

  /// {@macro jetleaf_data_lazy_relationship_extension}
  const LazyRelationshipExtension();

  @override
  String obtainId() => ID;

  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.generation};

  /// Runs after the repository proxy extension so the shared data tree is
  /// recreated before lazy files are written into it.
  @override
  List<String> resolveRunsAfter() => const [DataRepositoryExtension.ID];

  /// Runs after the repository extension at the same phase.
  @override
  int resolvePriority() => 1;

  @override
  Future<void> run(PluginContext context) async {
    final artifacts = context.obtainArtifacts();
    final diagnostics = context.obtainDiagnostics();
    final logger = context.readLogger();

    final writer = LazyRelationshipWriter(
      manifestWriter: JsonLazyManifestWriter(
        artifactSink: artifacts,
        owner: obtainId(),
      ),
    );

    final written = await writer.emitProjectLazyAccessors(
      projectRoot: context.resolveProjectRoot(),
      packageName: context.resolvePackageName(),
      log: (message) => logger.info(message),
      artifacts: artifacts,
      diagnostics: diagnostics,
      analyzer: context.readAnalyzer(),
      packages: context.readPackages(),
      artifactOwner: obtainId(),
    );

    logger.info('data-lazy: generated $written lazy relationship extension(s).');
  }
}
