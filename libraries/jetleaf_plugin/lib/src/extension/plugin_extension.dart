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

import '../context/plugin_context.dart';
import './plugin_api_version.dart';
import './plugin_phase.dart';

/// {@template jetleaf_plugin_extension}
/// A unit of work in the Jetleaf build pipeline.
///
/// An extension is discovered from the project or its dependencies, validated
/// against the host's SPI version, ordered against the other extensions, and
/// executed at the [PluginPhase]s it declares. Each extension owns one concern:
/// it may generate sources, prune unreachable output, persist a manifest, or
/// register AOT entries.
///
/// ### Contract
/// - [obtainId] is stable and unique across the build.
/// - [readSupportedApiVersions] must include [PluginApiVersion.CURRENT].
/// - [resolvePhases] lists every phase the extension joins.
/// - [resolveRunsAfter] names extensions that must run first.
/// - [resolvePriority] breaks ties inside a phase (lower runs first).
/// - [isBestEffort] decides whether a failure aborts the build.
/// - [run] performs the work with a [PluginContext].
///
/// Extend [AbstractPluginExtension] to inherit conservative defaults.
///
/// ### Example
/// ```dart
/// final class OpenApiExtension extends AbstractPluginExtension {
///   @override
///   String obtainId() => 'openapi';
///
///   @override
///   Future<void> run(PluginContext context) async {
///     context.obtainArtifacts().write(
///       relativePath: 'openapi.json',
///       content: generateSpec(context.readComponents()),
///       owner: obtainId(),
///     );
///   }
/// }
/// ```
///
/// ### See Also
/// - [AbstractPluginExtension]
/// - [PluginContext]
/// - [PluginPhase]
/// - [PluginApiVersion]
/// {@endtemplate}
abstract interface class PluginExtension {
  /// {@template jetleaf_plugin_extension_class}
  /// Reflective [Class] handle for [PluginExtension].
  ///
  /// [Class] is the runtime descriptor of a Dart type, carrying the type
  /// argument and the owning package. It is used where an extension type has to
  /// be passed as a value, such as registries and reflective lookups. The
  /// handle is built with a `null` protection domain (the current one) and
  /// [PackageNames.PLUGIN] as its package.
  ///
  /// ### See Also
  /// - [PluginExtension]
  /// {@endtemplate}
  static final Class<PluginExtension> CLASS =
      Class<PluginExtension>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_extension_obtain_id}
  /// Returns the stable identifier of this extension.
  ///
  /// The id is the extension's identity for the whole build: it is used for
  /// ordering ([resolveRunsAfter]), duplicate detection, diagnostics and
  /// artifact ownership. Artifacts written through the context are recorded
  /// against it, so the host can clean up exactly what this extension produced.
  ///
  /// ### Contract and invariants
  /// - It must be unique across the build; two extensions sharing an id are a
  ///   configuration error.
  /// - It must not change between runs, otherwise ordering and cleanup lose
  ///   track of the extension.
  /// - It should be a short, human-readable token rather than a class name.
  ///
  /// ### Returns
  /// The extension id.
  ///
  /// ### Example
  /// ```dart
  /// @override
  /// String obtainId() => 'openapi';
  /// ```
  ///
  /// ### See Also
  /// - [resolveRunsAfter]
  /// {@endtemplate}
  String obtainId();

  /// {@template jetleaf_plugin_extension_read_version}
  /// Returns the extension's own version, for diagnostics and manifests.
  ///
  /// This is the version of the extension as a piece of software, independent
  /// from the SPI version it implements ([PluginApiVersion]): an extension can
  /// be at version `2.3.1` while targeting SPI version `1`. The value is
  /// recorded in manifests and error messages so a build can be traced back to
  /// the exact extension release that produced it.
  ///
  /// ### Returns
  /// A human-readable version string. There is no required format, but a
  /// semantic version is conventional.
  ///
  /// ### See Also
  /// - [readSupportedApiVersions]
  /// {@endtemplate}
  String readVersion();

  /// {@template jetleaf_plugin_extension_read_supported_api_versions}
  /// Returns the range of SPI versions this extension supports.
  ///
  /// The host validates the extension before running it: when
  /// [PluginApiVersion.CURRENT] is outside the returned range, the extension
  /// is rejected with a `PluginUnsupportedApiVersionException` rather than
  /// run against an API it was not written for. Return
  /// [PluginApiVersion.CURRENT_RANGE] to support exactly the host's version,
  /// or a wider range when the extension is known to work with several.
  ///
  /// ### Returns
  /// The inclusive range of supported SPI versions; never `null`.
  ///
  /// ### Throws
  /// `PluginUnsupportedApiVersionException` is thrown by the host, not by this
  /// method, when the host version is outside the returned range.
  ///
  /// ### See Also
  /// - [PluginApiVersionRange]
  /// - [PluginApiVersion.CURRENT_RANGE]
  /// {@endtemplate}
  PluginApiVersionRange readSupportedApiVersions();

  /// {@template jetleaf_plugin_extension_resolve_phases}
  /// Returns the pipeline phases this extension participates in.
  ///
  /// An extension may join several phases and runs once per declared phase, in
  /// pipeline order. Declaring a phase means accepting to be invoked at that
  /// point with the context appropriate to it, so only list phases you need:
  /// an empty set means the extension never runs.
  ///
  /// ### Returns
  /// The set of phases to join. `AbstractPluginExtension` defaults it to
  /// `{PluginPhase.generation}`.
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  Set<PluginPhase> resolvePhases();

  /// {@template jetleaf_plugin_extension_resolve_runs_after}
  /// Returns ids of extensions that must run before this one in the same
  /// phase.
  ///
  /// The order resolver treats the entries as edges in a dependency graph.
  /// Referencing an id that no extension declares is rejected, and a cycle is
  /// reported with the full path so the offending chain is obvious. Use it
  /// when this extension consumes output another extension produces; leave it
  /// empty when ordering can be decided by [resolvePriority] instead.
  ///
  /// ### Returns
  /// The ids to run after. `AbstractPluginExtension` defaults it to an empty
  /// list.
  ///
  /// ### See Also
  /// - [obtainId]
  /// - [resolvePriority]
  /// {@endtemplate}
  List<String> resolveRunsAfter();

  /// {@template jetleaf_plugin_extension_resolve_priority}
  /// Returns the tie-breaking priority inside a phase.
  ///
  /// Ordering is decided in stages: the dependency graph from
  /// [resolveRunsAfter] first, then this priority, then ascending id for
  /// determinism. Lower values run first, so a default of `0` places an
  /// extension ahead of anything with a positive priority and behind anything
  /// negative.
  ///
  /// ### Returns
  /// The priority; `AbstractPluginExtension` defaults it to `0`.
  ///
  /// ### See Also
  /// - [resolveRunsAfter]
  /// {@endtemplate}
  int resolvePriority();

  /// {@template jetleaf_plugin_extension_is_best_effort}
  /// Returns `true` when a failure should be reported but not abort the
  /// build.
  ///
  /// A best-effort extension is invoked for its side effects when they are
  /// available, not because the build depends on them: an error is recorded as
  /// a diagnostic and the pipeline continues. A non-best-effort failure is
  /// rethrown as a `PluginExecutionException`, stopping the build. Choose it
  /// for optional generators and reports, not for extensions whose output
  /// later phases require.
  ///
  /// ### Returns
  /// `true` to tolerate failures; `AbstractPluginExtension` defaults it to
  /// `false`.
  ///
  /// ### See Also
  /// - [run]
  /// {@endtemplate}
  bool isBestEffort();

  /// {@template jetleaf_plugin_extension_run}
  /// Runs the extension against [context].
  ///
  /// This is the entry point the host calls once per declared phase. Read
  /// inputs from [PluginContext] (project root, mode, files, components,
  /// reachability) and write output through `context.obtainArtifacts()`; report
  /// problems through `context.obtainDiagnostics()` rather than throwing when
  /// they are recoverable. The future must complete before the host moves on,
  /// so await all asynchronous writes.
  ///
  /// ### Parameters
  /// - [context]: the services for this invocation, scoped to one phase.
  ///
  /// ### Throws
  /// Any error thrown by a non-best-effort extension is rethrown by the host as
  /// a `PluginExecutionException` and aborts the build; see [isBestEffort].
  ///
  /// ### See Also
  /// - [PluginContext]
  /// - [resolvePhases]
  /// {@endtemplate}
  Future<void> run(PluginContext context);
}
