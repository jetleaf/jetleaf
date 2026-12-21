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

import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';

import '../service/analyzer_service.dart';
import '../output/artifact_sink.dart';
import '../extension/plugin_mode.dart';
import '../output/diagnostic_sink.dart';
import '../files/plugin_file_set.dart';
import '../service/package_graph_service.dart';
import '../reachability/plugin_reachability.dart';

/// {@template jetleaf_plugin_context}
/// The services an extension receives for one run.
///
/// A context is scoped to a single extension invocation and a single
/// [PluginPhase]: read-only views are always available, while
/// [readReachability] is only populated once the reachability walk has run.
///
/// ### What you can read
/// - [resolveProjectRoot], [resolvePackageName], [resolveMode],
///   [isForTests], [readArguments] - the invocation.
/// - [readLogger] - the build logger.
/// - [readFiles] - discovered sources and the package graph.
/// - [readComponents] - the declaration model.
/// - [readAnalyzer] - resolved-unit analysis.
/// - [readPackages] - package ownership.
/// - [readReachability] - the import-graph result, after pruning.
///
/// ### What you can write
/// - [obtainArtifacts] - owner-scoped generated files.
/// - [obtainDiagnostics] - warnings and errors.
///
/// ### Example
/// ```dart
/// Future<void> run(PluginContext context) async {
///   final name = context.resolvePackageName();
///   context.obtainDiagnostics().reportInfo('GEN001', 'generating for $name');
///   await context.obtainArtifacts().write(
///     relativePath: 'generated/info.txt',
///     content: name,
///     owner: 'info-extension',
///   );
/// }
/// ```
///
/// ### See Also
/// - [PluginExtension]
/// - [PluginPhase]
/// {@endtemplate}
abstract interface class PluginContext {
  /// {@template jetleaf_plugin_context_class}
  /// Reflective [Class] handle for [PluginContext].
  ///
  /// [Class] is the framework's reified type descriptor. This constant lets
  /// code identify the context interface as a type - for lookups, logging and
  /// reflective dispatch - without constructing an instance. The second
  /// argument, [PackageNames.PLUGIN], records the package that declares it.
  ///
  /// ### See Also
  /// - [PluginContext]
  /// {@endtemplate}
  static final Class<PluginContext> CLASS = Class<PluginContext>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_context_read_api_version}
  /// Returns the SPI version implemented by the host.
  ///
  /// The plugin API is versioned so extensions built against one release can
  /// detect a host that speaks a different contract. Compare the value with the
  /// versions an extension declares in
  /// [PluginExtension.readSupportedApiVersions] before using host features
  /// that were added in a newer version.
  ///
  /// ### Returns
  /// The host's numeric API version.
  ///
  /// ### See Also
  /// - [PluginExtension.readSupportedApiVersions]
  /// {@endtemplate}
  int readApiVersion();

  /// {@template jetleaf_plugin_context_resolve_project_root}
  /// Returns the project root directory being built.
  ///
  /// This is the directory of the package the build was invoked for. Every
  /// path an extension reports or writes through [obtainArtifacts] is
  /// interpreted relative to it, so resolving against this directory keeps
  /// output inside the project.
  ///
  /// ### Returns
  /// The root [Directory] of the project.
  /// {@endtemplate}
  Directory resolveProjectRoot();

  /// {@template jetleaf_plugin_context_resolve_package_name}
  /// Returns the name of the root package being built.
  ///
  /// The name comes from the package configuration of the project root and is
  /// the pub-style name (for example `my_app`), not a file path. Extensions use
  /// it to namespace generated artifacts and diagnostics.
  ///
  /// ### Returns
  /// The root package name.
  /// {@endtemplate}
  String resolvePackageName();

  /// {@template jetleaf_plugin_context_resolve_mode}
  /// Returns the build mode of this run.
  ///
  /// The mode tells an extension what kind of output the host expects:
  /// production sources ([PluginMode.build]), a test registry
  /// ([PluginMode.test]), proxy-only generation ([PluginMode.proxy]) or
  /// iterative development work ([PluginMode.dev]). It is fixed for the
  /// duration of the run.
  ///
  /// ### Returns
  /// The [PluginMode] of the current invocation.
  ///
  /// ### See Also
  /// - [isForTests]
  /// {@endtemplate}
  PluginMode resolveMode();

  /// {@template jetleaf_plugin_context_is_for_tests}
  /// Whether this build targets the test registry.
  ///
  /// A convenience over [resolveMode] for the common binary decision: an
  /// extension that only needs to know "tests or not" can call this instead of
  /// comparing the mode itself.
  ///
  /// ### Returns
  /// `true` when the run produces test output.
  /// {@endtemplate}
  bool isForTests();

  /// {@template jetleaf_plugin_context_read_arguments}
  /// Returns the command-line arguments forwarded to the build.
  ///
  /// Arguments the user passed to the build command are exposed unchanged so
  /// extensions can read their own options without parsing the process
  /// invocation themselves.
  ///
  /// ### Returns
  /// The raw argument list; empty when none were supplied.
  /// {@endtemplate}
  List<String> readArguments();

  /// {@template jetleaf_plugin_context_read_logger}
  /// Returns the logger of the build.
  ///
  /// Extensions should log through this [Log] rather than writing to the
  /// console directly, so output is attributed to the build and honours its
  /// verbosity settings.
  ///
  /// ### Returns
  /// The shared build logger.
  /// {@endtemplate}
  Log readLogger();

  /// {@template jetleaf_plugin_context_read_files}
  /// Returns the discovered sources and package metadata.
  ///
  /// The [PluginFileSet] view exposes the analyzable Dart files, the generated
  /// data proxy files, package roots and file-to-package ownership. It is the
  /// cheapest way to enumerate what the build sees before touching the
  /// analyzer.
  ///
  /// ### Returns
  /// The file set of the current build.
  ///
  /// ### See Also
  /// - [PackageGraphService]
  /// {@endtemplate}
  PluginFileSet readFiles();

  /// {@template jetleaf_plugin_context_read_components}
  /// Returns the declarations indexed for the project and its packages.
  ///
  /// This is the same [ClassDeclaration] model the AOT registrar consumes, so
  /// an extension sees exactly what the build sees: every indexed class with
  /// its annotations, members and library location. Do not mutate the list;
  /// treat it as a read-only snapshot.
  ///
  /// ### Returns
  /// The indexed class declarations.
  /// {@endtemplate}
  List<ClassDeclaration> readComponents();

  /// {@template jetleaf_plugin_context_read_analyzer}
  /// Returns the shared analyzer service.
  ///
  /// One analysis context serves every extension in the run. Use
  /// [AnalyzerService.withResolvedUnit] to resolve a single file and inspect
  /// its AST, element model or diagnostics; resolving the same file twice is
  /// cheap because the unit is cached.
  ///
  /// ### Returns
  /// The [AnalyzerService] of the build.
  /// {@endtemplate}
  AnalyzerService readAnalyzer();

  /// {@template jetleaf_plugin_context_read_packages}
  /// Returns the package graph, for resolving package roots and ownership.
  ///
  /// The [PackageGraphService] answers "which package owns this file?" and
  /// "where is this package?" from the package configuration, without going
  /// through the analyzer.
  ///
  /// ### Returns
  /// The [PackageGraphService] of the build.
  /// {@endtemplate}
  PackageGraphService readPackages();

  /// {@template jetleaf_plugin_context_obtain_artifacts}
  /// Returns the owner-scoped artifact sink for generated output.
  ///
  /// Every write is recorded against the extension id, so the host can clean up
  /// exactly the files an extension produced. Paths are relative to the
  /// project root (see [resolveProjectRoot]).
  ///
  /// ### Returns
  /// The [ArtifactSink] bound to the calling extension.
  ///
  /// ### See Also
  /// - [ArtifactSink.write]
  /// - [obtainDiagnostics]
  /// {@endtemplate}
  ArtifactSink obtainArtifacts();

  /// {@template jetleaf_plugin_context_obtain_diagnostics}
  /// Returns the diagnostic sink for warnings and errors.
  ///
  /// Use it to report problems with a stable code, a message and an optional
  /// source location. An error diagnostic fails the build unless the extension
  /// declared itself best-effort through [PluginExtension.isBestEffort].
  ///
  /// ### Returns
  /// The [DiagnosticSink] bound to the calling extension.
  ///
  /// ### See Also
  /// - [PluginExtension.isBestEffort]
  /// {@endtemplate}
  DiagnosticSink obtainDiagnostics();

  /// {@template jetleaf_plugin_context_read_reachability}
  /// Returns the reachability result, or `null` before the walk has run.
  ///
  /// The reachability view lists the files reached from the project roots and
  /// the files that may therefore be pruned. It is available in the
  /// [PluginPhase.pruning], [PluginPhase.persistence],
  /// [PluginPhase.registration] and [PluginPhase.finalization] phases; in
  /// earlier phases this returns `null`.
  ///
  /// ### Returns
  /// The [PluginReachability] of the run, or `null` when the walk has not run
  /// yet.
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  PluginReachability? readReachability();
}
