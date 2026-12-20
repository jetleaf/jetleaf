import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';

import '../../builder/reachability.dart';
import '../../cache/indexer/discovered_files.dart';
import '../analyzer_service.dart';
import '../artifact_sink.dart';
import '../core/build_mode.dart';
import '../diagnostic_sink.dart';
import '../package_graph_service.dart';

/// {@template jetleaf_build_context}
/// Capability-scoped view of one build handed to an extension.
///
/// The context exposes services and data, never the application object. It is
/// immutable: extensions cannot reconfigure the pipeline, they only act on what
/// they are given and report through the sinks.
///
/// ### Contract and invariants
/// - A context is immutable: it exposes services and data but never lets an
///   extension reconfigure the pipeline.
/// - The values it returns are fixed for the lifetime of one build, so
///   repeated calls return the same objects.
/// - Generated output goes through [obtainArtifacts] and structured reports
///   through [obtainDiagnostics]; nothing is written or reported elsewhere.
/// - A context describes exactly one build: its project, package, mode and
///   collaborators are fixed when it is created.
///
/// ### Naming
/// Accessors are methods, not getters, and each uses the verb that fits it:
/// `obtain…` acquires a dependency, `read…` inspects data, `resolve…` derives a
/// value, `is…` is a predicate.
/// {@endtemplate}
abstract interface class BuildContext {
  /// {@template build_context_read_api_version}
  /// Reports the build-extension SPI version implemented by the host.
  ///
  /// Every extension declares the range of versions it supports, and the host
  /// compares that range with this value before invoking the extension.
  /// Reading the version through the context keeps the check on the same value
  /// the extension actually runs against.
  ///
  /// ### Returns
  /// The integer SPI version advertised by the host. The current release
  /// implements version `1`.
  ///
  /// ### Notes
  /// The value is fixed for the lifetime of a build and never changes between
  /// calls on the same context.
  /// {@endtemplate}
  int readApiVersion();

  /// {@template build_context_resolve_project_root}
  /// Returns the project directory the build is operating on.
  ///
  /// Extensions resolve relative output paths and locate package sources
  /// against this directory rather than the process working directory, so a
  /// build started from anywhere still reads and writes the right tree.
  ///
  /// ### Returns
  /// The [Directory] supplied by the host. The builder defaults it to
  /// [Directory.current] when nothing else is configured.
  ///
  /// ### Notes
  /// Treat the directory as read-only input. Generated output goes through
  /// [obtainArtifacts], not direct writes here.
  /// {@endtemplate}
  Directory resolveProjectRoot();

  /// {@template build_context_resolve_package_name}
  /// Returns the name of the package being built.
  ///
  /// Extensions use it to attribute diagnostics, to name generated files and
  /// to look up the package's own root in [readPackages]. It is the package
  /// declared by the project's `pubspec.yaml`, not the name of an extension.
  ///
  /// ### Returns
  /// The package name, or an empty string when the host did not configure one.
  /// {@endtemplate}
  String resolvePackageName();

  /// {@template build_context_resolve_mode}
  /// Returns the kind of build currently running.
  ///
  /// The mode tells an extension whether it is producing a normal application
  /// build, a test registry, standalone proxies or development output.
  /// Combine it with [isForTests] when the distinction matters: [isForTests]
  /// is true only for [BuildMode.test].
  ///
  /// ### Returns
  /// One of the [BuildMode] values; [BuildMode.build] when none was
  /// configured.
  /// {@endtemplate}
  BuildMode resolveMode();

  /// {@template build_context_is_for_tests}
  /// Whether this build targets the test registry.
  ///
  /// It is a convenience over checking [resolveMode] against
  /// [BuildMode.test]. [BuildMode.proxy] and [BuildMode.dev] are not test
  /// builds, so they return `false`.
  ///
  /// ### Returns
  /// `true` only when the current [BuildMode] is [BuildMode.test].
  /// {@endtemplate}
  bool isForTests();

  /// {@template build_context_read_arguments}
  /// Returns the raw command-line arguments the build was started with.
  ///
  /// Extensions that expose their own flags parse this list themselves; the
  /// context does not interpret it. It is the unmodified argv, so it still
  /// contains commands and options meant for other parts of the tool.
  ///
  /// ### Returns
  /// The argument list, or an empty list when none were passed.
  ///
  /// ### Notes
  /// Do not assume every entry is addressed to your extension.
  /// {@endtemplate}
  List<String> readArguments();

  /// {@template build_context_read_logger}
  /// Returns the logger shared by the build.
  ///
  /// Extensions write human-readable progress through it. Diagnostics the
  /// host must act on belong in [obtainDiagnostics] instead: the logger is for
  /// narration, the sink is for structured, machine-readable reports.
  ///
  /// ### Returns
  /// The [Log] configured for this build.
  ///
  /// ### See Also
  /// - [DiagnosticSink]
  /// {@endtemplate}
  Log readLogger();

  /// {@template build_context_read_files}
  /// Returns the discovered project sources and package metadata.
  ///
  /// The value is the result of file discovery: every Dart file found plus
  /// the package-to-root and file-to-package maps. Extensions read it to
  /// enumerate sources; the maps let them resolve `package:` URIs and
  /// attribute a file to its owning package without re-reading configuration.
  ///
  /// ### Returns
  /// The [DiscoveredFiles] for this build. It may contain generated and build
  /// output, so use its filtered getters before scanning or analyzing.
  ///
  /// ### See Also
  /// - [DiscoveredFiles.getScannableDartFiles]
  /// - [DiscoveredFiles.getAnalyzableDartFiles]
  /// {@endtemplate}
  DiscoveredFiles readFiles();

  /// {@template build_context_read_components}
  /// Returns the declaration model built for this run.
  ///
  /// Each entry is a [ClassDeclaration] produced by the declaration builder,
  /// so extensions can inspect annotations, members and metadata without
  /// parsing source again. It is the input most generators work from.
  ///
  /// ### Returns
  /// The component declarations, or an empty list when none were configured.
  ///
  /// ### Notes
  /// The list is a snapshot for this build; do not mutate it.
  /// {@endtemplate}
  List<ClassDeclaration> readComponents();

  /// {@template build_context_read_analyzer}
  /// Returns the shared analyzer service for this build.
  ///
  /// Extensions resolve source through it instead of creating their own
  /// analysis context, which keeps build time and memory independent of the
  /// number of extensions. Exactly one service exists per build.
  ///
  /// ### Returns
  /// The [AnalyzerService] every extension shares.
  ///
  /// ### Notes
  /// Resolved units are valid only for the duration of a request; do not
  /// retain references to them. The host disposes the service when the build
  /// ends.
  /// {@endtemplate}
  AnalyzerService readAnalyzer();

  /// {@template build_context_read_packages}
  /// Returns the resolved package graph.
  ///
  /// It maps package names to their roots and file paths to their owning
  /// package, so an extension can find where a dependency lives or decide
  /// which package a source belongs to. The same data backs [readFiles].
  ///
  /// ### Returns
  /// The [PackageGraphService] for this build.
  /// {@endtemplate}
  PackageGraphService readPackages();

  /// {@template build_context_obtain_artifacts}
  /// Returns the owner-scoped sink for generated files.
  ///
  /// Extensions write output exclusively through it, tagging each path with
  /// an owner. The sink records ownership so a later cleanup can delete
  /// exactly one extension's files and never another's.
  ///
  /// ### Returns
  /// The [ArtifactSink] for this build. Ownership is supplied per write, so
  /// an extension must pass its own id.
  ///
  /// ### Notes
  /// The method uses `obtain` rather than `read` because it acquires a
  /// capability instead of inspecting data.
  /// {@endtemplate}
  ArtifactSink obtainArtifacts();

  /// {@template build_context_obtain_diagnostics}
  /// Returns the collector for structured build diagnostics.
  ///
  /// Extensions report errors, warnings and informational messages through it
  /// with a stable code. The host reads [DiagnosticSink.hasErrors] afterwards
  /// to decide whether the build can continue.
  ///
  /// ### Returns
  /// The [DiagnosticSink] for this build.
  ///
  /// ### Notes
  /// An extension cannot suppress diagnostics reported by another one.
  /// {@endtemplate}
  DiagnosticSink obtainDiagnostics();

  /// {@template build_context_read_reachability}
  /// Returns the reachability analysis result, when tree shaking is enabled.
  ///
  /// The result lists reachable, pruned and root paths from the import-graph
  /// walk. Extensions that emit registries use it to skip sources the build
  /// will delete.
  ///
  /// ### Returns
  /// The [ReachabilityResult], or `null` when tree shaking is disabled or the
  /// host did not run the analyzer.
  ///
  /// ### Notes
  /// A `null` result means "no pruning information", not "nothing is
  /// reachable": treat every source as live in that case.
  /// {@endtemplate}
  ReachabilityResult? readReachability();
}