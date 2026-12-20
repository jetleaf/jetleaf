import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';

import '../../builder/reachability.dart';
import '../../cache/indexer/discovered_files.dart';
import '../analyzer_service.dart';
import '../artifact_sink.dart';
import '../core/build_api_version.dart';
import 'build_context.dart';
import '../core/build_mode.dart';
import '../diagnostic_sink.dart';
import '../package_graph_service.dart';
import '../build_extension_exception.dart';
import 'default_build_context.dart';

/// {@template jetleaf_build_context_builder}
/// Fluent builder for [DefaultBuildContext].
///
/// Required collaborators are validated in [build]: a context without a
/// logger, files, analyzer, package graph, artifact sink or diagnostic sink
/// cannot be created. Optional values default to an empty component list and
/// no reachability result.
/// {@endtemplate}
final class BuildContextBuilder {
  /// {@template build_context_builder_field_api_version}
  /// SPI version copied into the context.
  ///
  /// Defaults to [BuildApiVersion.CURRENT] and is replaced by
  /// [setApiVersion]. [build] passes it to the context unchanged; the builder
  /// does not validate it against any range.
  /// {@endtemplate}
  int _apiVersion = BuildApiVersion.CURRENT;

  /// {@template build_context_builder_field_project_root}
  /// Project directory copied into the context.
  ///
  /// Defaults to [Directory.current] and is replaced by [setProjectRoot].
  /// [build] forwards it as the context's project root.
  /// {@endtemplate}
  Directory _projectRoot = Directory.current;

  /// {@template build_context_builder_field_package_name}
  /// Name of the package being built.
  ///
  /// Defaults to the empty string, so a context can be built without ever
  /// naming a package. [setPackageName] replaces it and [build] forwards it.
  /// {@endtemplate}
  String _packageName = '';

  /// {@template build_context_builder_field_mode}
  /// Kind of build copied into the context.
  ///
  /// Defaults to [BuildMode.build] and is replaced by [setMode]. The context
  /// derives `isForTests()` from this value, so setting it to
  /// [BuildMode.test] is the only way to get a test-registry context.
  /// {@endtemplate}
  BuildMode _mode = BuildMode.build;

  /// {@template build_context_builder_field_arguments}
  /// Raw command-line arguments stored for the context.
  ///
  /// Defaults to an empty constant list and is replaced by [setArguments].
  /// The builder does not parse or copy the list.
  /// {@endtemplate}
  List<String> _arguments = const [];

  /// {@template build_context_builder_field_logger}
  /// Logger supplied to the context, or `null` until [setLogger] is called.
  ///
  /// It is one of the required collaborators: [build] throws when it is still
  /// `null`.
  /// {@endtemplate}
  Log? _logger;

  /// {@template build_context_builder_field_files}
  /// Discovered sources supplied to the context, or `null` until
  /// [setFiles] is called.
  ///
  /// It is required: [build] throws when it is still `null`.
  /// {@endtemplate}
  DiscoveredFiles? _files;

  /// {@template build_context_builder_field_components}
  /// Declaration model stored for the context.
  ///
  /// Defaults to an empty constant list and is replaced by [setComponents].
  /// It is optional: an empty list produces a context with no components.
  /// {@endtemplate}
  List<ClassDeclaration> _components = const [];

  /// {@template build_context_builder_field_analyzer}
  /// Shared analyzer service, or `null` until [setAnalyzer] is called.
  ///
  /// It is required: [build] throws when it is still `null`.
  /// {@endtemplate}
  AnalyzerService? _analyzer;

  /// {@template build_context_builder_field_packages}
  /// Package graph service, or `null` until [setPackages] is called.
  ///
  /// It is required: [build] throws when it is still `null`.
  /// {@endtemplate}
  PackageGraphService? _packages;

  /// {@template build_context_builder_field_artifacts}
  /// Artifact sink, or `null` until [setArtifacts] is called.
  ///
  /// It is required: [build] throws when it is still `null`.
  /// {@endtemplate}
  ArtifactSink? _artifacts;

  /// {@template build_context_builder_field_diagnostics}
  /// Diagnostic sink, or `null` until [setDiagnostics] is called.
  ///
  /// It is required: [build] throws when it is still `null`.
  /// {@endtemplate}
  DiagnosticSink? _diagnostics;

  /// {@template build_context_builder_field_reachability}
  /// Reachability result stored for the context.
  ///
  /// Defaults to `null`, meaning tree shaking is disabled or was not analyzed.
  /// [setReachability] replaces it; it is optional.
  /// {@endtemplate}
  ReachabilityResult? _reachability;

  /// {@template build_context_builder_set_api_version}
  /// Sets the SPI version the host implements.
  ///
  /// The value is stored as-is and copied into the context by [build]; no
  /// range check happens here.
  ///
  /// ### Parameters
  /// - [version]: the integer SPI version to advertise.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setApiVersion(int version) {
    _apiVersion = version;
    return this;
  }

  /// {@template build_context_builder_set_project_root}
  /// Sets the project directory the context reports.
  ///
  /// ### Parameters
  /// - [root]: the project root; it replaces [Directory.current].
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Notes
  /// The directory is stored as given: it is not checked for existence and is
  /// not resolved to an absolute path.
  /// {@endtemplate}
  BuildContextBuilder setProjectRoot(Directory root) {
    _projectRoot = root;
    return this;
  }

  /// {@template build_context_builder_set_package_name}
  /// Sets the name of the package being built.
  ///
  /// ### Parameters
  /// - [name]: the package name; it replaces the empty default.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Notes
  /// The name is stored verbatim; it is not trimmed or checked against the
  /// project's `pubspec.yaml`.
  /// {@endtemplate}
  BuildContextBuilder setPackageName(String name) {
    _packageName = name;
    return this;
  }

  /// {@template build_context_builder_set_mode}
  /// Sets the kind of build.
  ///
  /// The context derives `isForTests()` from this value, so pass
  /// [BuildMode.test] for a test-registry build.
  ///
  /// ### Parameters
  /// - [mode]: one of the [BuildMode] values; the default is
  ///   [BuildMode.build].
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setMode(BuildMode mode) {
    _mode = mode;
    return this;
  }

  /// {@template build_context_builder_set_arguments}
  /// Sets the raw command-line arguments.
  ///
  /// The list is stored by reference and later handed to the context
  /// unchanged; the builder does not parse or copy it.
  ///
  /// ### Parameters
  /// - [arguments]: the argv entries the build was started with.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Notes
  /// Because the list is kept by reference, mutating it after this call also
  /// changes what the context reports.
  /// {@endtemplate}
  BuildContextBuilder setArguments(List<String> arguments) {
    _arguments = arguments;
    return this;
  }

  /// {@template build_context_builder_set_logger}
  /// Sets the logger shared by the build.
  ///
  /// This is a required collaborator: [build] throws when no logger was set.
  ///
  /// ### Parameters
  /// - [logger]: the [Log] extensions write progress to.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setLogger(Log logger) {
    _logger = logger;
    return this;
  }

  /// {@template build_context_builder_set_files}
  /// Sets the discovered project sources and package metadata.
  ///
  /// This is a required collaborator: [build] throws when no files were set.
  ///
  /// ### Parameters
  /// - [files]: the [DiscoveredFiles] produced by discovery.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setFiles(DiscoveredFiles files) {
    _files = files;
    return this;
  }

  /// {@template build_context_builder_set_components}
  /// Sets the declaration model available to extensions.
  ///
  /// Optional: leaving it unset produces a context with an empty component
  /// list.
  ///
  /// ### Parameters
  /// - [components]: the [ClassDeclaration]s built for this run.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setComponents(List<ClassDeclaration> components) {
    _components = components;
    return this;
  }

  /// {@template build_context_builder_set_analyzer}
  /// Sets the shared analyzer service.
  ///
  /// This is a required collaborator: [build] throws when no analyzer was
  /// set.
  ///
  /// ### Parameters
  /// - [analyzer]: the [AnalyzerService] extensions resolve source through.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setAnalyzer(AnalyzerService analyzer) {
    _analyzer = analyzer;
    return this;
  }

  /// {@template build_context_builder_set_packages}
  /// Sets the package graph service.
  ///
  /// This is a required collaborator: [build] throws when no package graph
  /// was set.
  ///
  /// ### Parameters
  /// - [packages]: the [PackageGraphService] for the project.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setPackages(PackageGraphService packages) {
    _packages = packages;
    return this;
  }

  /// {@template build_context_builder_set_artifacts}
  /// Sets the artifact sink used for generated output.
  ///
  /// This is a required collaborator: [build] throws when no sink was set.
  ///
  /// ### Parameters
  /// - [artifacts]: the [ArtifactSink] extensions write through.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setArtifacts(ArtifactSink artifacts) {
    _artifacts = artifacts;
    return this;
  }

  /// {@template build_context_builder_set_diagnostics}
  /// Sets the diagnostic sink used to report build messages.
  ///
  /// This is a required collaborator: [build] throws when no sink was set.
  ///
  /// ### Parameters
  /// - [diagnostics]: the [DiagnosticSink] that collects errors, warnings and
  ///   infos.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  /// {@endtemplate}
  BuildContextBuilder setDiagnostics(DiagnosticSink diagnostics) {
    _diagnostics = diagnostics;
    return this;
  }

  /// {@template build_context_builder_set_reachability}
  /// Sets the reachability analysis result.
  ///
  /// Optional: when it is never set, the context reports `null` and
  /// extensions must treat every source as live.
  ///
  /// ### Parameters
  /// - [reachability]: the [ReachabilityResult] from the import-graph walk.
  ///
  /// ### Returns
  /// This builder, so calls can be chained.
  ///
  /// ### Notes
  /// There is no way to clear the value once set: the context reports either
  /// the last result passed here or `null` when this method was never called.
  /// {@endtemplate}
  BuildContextBuilder setReachability(ReachabilityResult reachability) {
    _reachability = reachability;
    return this;
  }

  /// {@template build_context_builder_build}
  /// Creates the context, validating the required collaborators.
  ///
  /// The six required values are a logger, discovered files, an analyzer, a
  /// package graph, an artifact sink and a diagnostic sink. Everything else
  /// has a default: the current SPI version, [Directory.current], an empty
  /// package name, [BuildMode.build], an empty argument list, an empty
  /// component list and no reachability result.
  ///
  /// ### Returns
  /// A new [DefaultBuildContext] holding the configured values.
  ///
  /// ### Throws
  /// [BuildExtensionException] when any required collaborator is still
  /// `null`. The message names all six, so the check does not say which one
  /// is missing.
  ///
  /// ### Example
  /// ```dart
  /// final builder = BuildContextBuilder().setPackageName('my_app');
  ///
  /// try {
  ///   builder.build();
  /// } on BuildExtensionException {
  ///   // The required collaborators were never supplied.
  /// }
  /// ```
  /// {@endtemplate}
  BuildContext build() {
    final logger = _logger;
    final files = _files;
    final analyzer = _analyzer;
    final packages = _packages;
    final artifacts = _artifacts;
    final diagnostics = _diagnostics;

    if (logger == null || files == null || analyzer == null || packages == null || artifacts == null || diagnostics == null) {
      throw BuildExtensionException(
        'BuildContext requires a logger, files, analyzer, packages, '
        'artifacts and diagnostics',
      );
    }

    return DefaultBuildContext(
      apiVersion: _apiVersion,
      projectRoot: _projectRoot,
      packageName: _packageName,
      mode: _mode,
      arguments: _arguments,
      logger: logger,
      files: files,
      components: _components,
      analyzer: analyzer,
      packages: packages,
      artifacts: artifacts,
      diagnostics: diagnostics,
      reachability: _reachability,
    );
  }
}