import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';

import '../../builder/reachability.dart';
import '../../cache/indexer/discovered_files.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template jetleaf_default_build_context}
/// Immutable [PluginContext] assembled by `PluginContextBuilder`.
///
/// An instance is a plain value holder: every collaborator is stored in a
/// final field when the object is constructed and returned unchanged by the
/// [PluginContext] accessors. Nothing is recomputed or cached lazily, so two
/// reads of the same accessor always return the same object.
///
/// The class has no public generative constructor. Use the factory with named
/// arguments, or `PluginContextBuilder`, which validates the required
/// collaborators and forwards its defaults.
///
/// Every [PluginContext] member is an override here, so its documentation
/// lives on the interface.
/// {@endtemplate}
final class DefaultPluginContext implements PluginContext {
  /// {@template default_build_context_field_api_version}
  /// SPI version returned by `readApiVersion()`.
  ///
  /// Supplied by the factory (defaulting to [PluginApiVersion.CURRENT]) or by
  /// the builder. It is final, so it cannot change after construction.
  /// {@endtemplate}
  final int _apiVersion;

  /// {@template default_build_context_field_project_root}
  /// Project directory returned by `resolveProjectRoot()`.
  ///
  /// Always non-null; the builder defaults it to [Directory.current].
  /// {@endtemplate}
  final Directory _projectRoot;

  /// {@template default_build_context_field_package_name}
  /// Package name returned by `resolvePackageName()`.
  ///
  /// May be the empty string when the host never configured one.
  /// {@endtemplate}
  final String _packageName;

  /// {@template default_build_context_field_mode}
  /// Build kind returned by `resolveMode()`.
  ///
  /// Also the source of `isForTests()`, which is true only when this is
  /// [PluginMode.test].
  /// {@endtemplate}
  final PluginMode _mode;

  /// {@template default_build_context_field_arguments}
  /// Raw arguments returned by `readArguments()`.
  ///
  /// Stored by reference and possibly empty; the context does not copy or
  /// interpret it.
  /// {@endtemplate}
  final List<String> _arguments;

  /// {@template default_build_context_field_logger}
  /// Logger returned by `readLogger()`.
  ///
  /// Always non-null: the builder rejects a context without one.
  /// {@endtemplate}
  final Log _logger;

  /// {@template default_build_context_field_files}
  /// Discovered sources returned by `readFiles()`.
  ///
  /// Always non-null: the builder rejects a context without them.
  /// {@endtemplate}
  final DiscoveredFiles _files;

  /// {@template default_build_context_field_components}
  /// Declaration model returned by `readComponents()`.
  ///
  /// Possibly empty; the builder defaults it to a constant empty list. The
  /// list is stored by reference, so the context reflects later mutations of
  /// the caller's list.
  /// {@endtemplate}
  final List<ClassDeclaration> _components;

  /// {@template default_build_context_field_analyzer}
  /// Analyzer service returned by `readAnalyzer()`.
  ///
  /// Always non-null: the builder rejects a context without one.
  /// {@endtemplate}
  final AnalyzerService _analyzer;

  /// {@template default_build_context_field_packages}
  /// Package graph returned by `readPackages()`.
  ///
  /// Always non-null: the builder rejects a context without it.
  /// {@endtemplate}
  final PackageGraphService _packages;

  /// {@template default_build_context_field_artifacts}
  /// Artifact sink returned by `obtainArtifacts()`.
  ///
  /// Always non-null: the builder rejects a context without it.
  /// {@endtemplate}
  final ArtifactSink _artifacts;

  /// {@template default_build_context_field_diagnostics}
  /// Diagnostic sink returned by `obtainDiagnostics()`.
  ///
  /// Always non-null: the builder rejects a context without it.
  /// {@endtemplate}
  final DiagnosticSink _diagnostics;

  /// {@template default_build_context_field_reachability}
  /// Reachability result returned by `readReachability()`.
  ///
  /// `null` when tree shaking is disabled or the host did not run the
  /// analyzer; consumers must then treat every source as live.
  /// {@endtemplate}
  final ReachabilityResult? _reachability;

  /// {@template default_build_context_private_constructor}
  /// Const constructor that stores every collaborator in declaration order.
  ///
  /// It is private, so instances are only created by the factory in this
  /// file. All arguments are positional and required; the factory supplies
  /// the named API and its defaults.
  ///
  /// ### Parameters
  /// In order:
  /// - `_apiVersion`: the SPI version.
  /// - `_projectRoot`: the project directory.
  /// - `_packageName`: the package name.
  /// - `_mode`: the build kind.
  /// - `_arguments`: the raw arguments.
  /// - `_logger`: the build logger.
  /// - `_files`: the discovered files.
  /// - `_components`: the declaration model.
  /// - `_analyzer`: the shared analyzer.
  /// - `_packages`: the package graph.
  /// - `_artifacts`: the artifact sink.
  /// - `_diagnostics`: the diagnostic sink.
  /// - `_reachability`: the optional reachability result.
  /// {@endtemplate}
  const DefaultPluginContext._(
    this._apiVersion,
    this._projectRoot,
    this._packageName,
    this._mode,
    this._arguments,
    this._logger,
    this._files,
    this._components,
    this._analyzer,
    this._packages,
    this._artifacts,
    this._diagnostics,
    this._reachability,
  );

  /// {@template default_build_context_factory}
  /// Creates a context from named collaborators.
  ///
  /// Every argument is forwarded verbatim to the private constructor; the
  /// factory adds no validation and copies nothing. Required arguments are
  /// enforced by the type system rather than by a runtime check.
  ///
  /// ### Parameters
  /// - [apiVersion]: SPI version to report; defaults to
  ///   [PluginApiVersion.CURRENT].
  /// - [projectRoot]: project directory.
  /// - [packageName]: package being built.
  /// - [mode]: build kind; drives `isForTests()`.
  /// - [arguments]: raw command-line arguments.
  /// - [logger]: build logger.
  /// - [files]: discovered sources.
  /// - [components]: declaration model.
  /// - [analyzer]: shared analyzer.
  /// - [packages]: package graph.
  /// - [artifacts]: artifact sink.
  /// - [diagnostics]: diagnostic sink.
  /// - [reachability]: optional reachability result; `null` means no pruning
  ///   information.
  ///
  /// ### Returns
  /// An immutable context exposing exactly the supplied values.
  /// {@endtemplate}
  factory DefaultPluginContext({
    int apiVersion = PluginApiVersion.CURRENT,
    required Directory projectRoot,
    required String packageName,
    required PluginMode mode,
    required List<String> arguments,
    required Log logger,
    required DiscoveredFiles files,
    required List<ClassDeclaration> components,
    required AnalyzerService analyzer,
    required PackageGraphService packages,
    required ArtifactSink artifacts,
    required DiagnosticSink diagnostics,
    ReachabilityResult? reachability,
  }) => DefaultPluginContext._(
    apiVersion,
    projectRoot,
    packageName,
    mode,
    arguments,
    logger,
    files,
    components,
    analyzer,
    packages,
    artifacts,
    diagnostics,
    reachability,
  );

  @override
  int readApiVersion() => _apiVersion;

  @override
  Directory resolveProjectRoot() => _projectRoot;

  @override
  String resolvePackageName() => _packageName;

  @override
  PluginMode resolveMode() => _mode;

  @override
  bool isForTests() => _mode == PluginMode.test;

  @override
  List<String> readArguments() => _arguments;

  @override
  Log readLogger() => _logger;

  @override
  DiscoveredFiles readFiles() => _files;

  @override
  List<ClassDeclaration> readComponents() => _components;

  @override
  AnalyzerService readAnalyzer() => _analyzer;

  @override
  PackageGraphService readPackages() => _packages;

  @override
  ArtifactSink obtainArtifacts() => _artifacts;

  @override
  DiagnosticSink obtainDiagnostics() => _diagnostics;

  @override
  ReachabilityResult? readReachability() => _reachability;
}