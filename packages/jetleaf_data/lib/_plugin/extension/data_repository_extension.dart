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

import '../manifest/json_repository_manifest_writer.dart';
import '../validator/analysis_context_repository_source_validator.dart';
import './aot_data_proxy_writer.dart';

/// {@template jetleaf_data_repository_extension}
/// Build extension that generates concrete repository implementations for
/// abstract Jetleaf Data repository contracts.
///
/// The extension is discovered by class scanning, not exported from the
/// package's public library, because it pulls in the analyzer. It joins the
/// [PluginPhase.generation] phase and delegates to [AotDataProxyWriter], which
/// resolves contracts, validates derived queries, emits implementations and
/// records them in the repository manifest.
///
/// ### Inputs
/// - the project root and package name from the [PluginContext];
/// - the shared analyzer, so sources are resolved once per build;
/// - the package graph, so generation stays scoped to the project;
/// - the artifact and diagnostic sinks, so every output is owned and every
///   `JDR` diagnostic reaches the build.
///
/// ### Outputs
/// - `lib/_jetleaf/proxies/data/**.proxy.dart` implementation files;
/// - `.jetleaf/proxy/repository_manifest.json`.
///
/// ### See Also
/// - [AotDataProxyWriter]
/// - [AbstractPluginExtension]
/// {@endtemplate}
final class DataRepositoryExtension extends AbstractPluginExtension {
  /// {@template jetleaf_data_repository_extension_id}
  /// Stable identifier of the extension: `jetleaf.data.repository`.
  ///
  /// It is used for ordering, diagnostics and artifact ownership.
  /// {@endtemplate}
  static const String ID = 'jetleaf.data.repository';

  /// Reflective [Class] handle for [DataRepositoryExtension].
  static final Class<DataRepositoryExtension> CLASS =
      Class<DataRepositoryExtension>(null, PackageNames.DATA);

  /// {@template jetleaf_data_repository_extension_constructor}
  /// Creates the extension.
  ///
  /// The extension is stateless: every run reads its inputs from the
  /// [PluginContext], so one instance can be reused across builds.
  /// {@endtemplate}
  const DataRepositoryExtension();

  /// {@macro jetleaf_data_repository_extension_id}
  @override
  String obtainId() => ID;

  /// {@template jetleaf_data_repository_extension_phases}
  /// Joins only [PluginPhase.generation].
  ///
  /// Generated repository sources must exist before pruning, persistence and
  /// AOT registration run, which is exactly what the generation phase
  /// guarantees.
  /// {@endtemplate}
  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.generation};

  /// {@macro jetleaf_data_repository_extension}
  @override
  Future<void> run(PluginContext context) async {
    final artifacts = context.obtainArtifacts();
    final diagnostics = context.obtainDiagnostics();
    final logger = context.readLogger();

    final writer = AotDataProxyWriter(
      validator: const AnalysisContextRepositorySourceValidator(),
      manifestWriter: JsonRepositoryManifestWriter(
        artifactSink: artifacts,
        owner: obtainId(),
      ),
    );

    await writer.emitProjectDataProxies(
      projectRoot: context.resolveProjectRoot(),
      packageName: context.resolvePackageName(),
      log: (message) => logger.info(message),
      artifacts: artifacts,
      diagnostics: diagnostics,
      analyzer: context.readAnalyzer(),
      packages: context.readPackages(),
      artifactOwner: obtainId(),
    );
  }
}
