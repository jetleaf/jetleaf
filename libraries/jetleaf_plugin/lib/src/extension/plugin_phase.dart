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

/// {@template jetleaf_plugin_phase}
/// A stage of the build pipeline that extensions can join.
///
/// Phases run in declaration order. An extension declares the phases it needs
/// through `PluginExtension.resolvePhases`, and the host executes it at each of
/// them, so generated sources exist before reachability is computed and before
/// AOT registration. Joining an early phase means seeing less of the model but
/// influencing more of what later phases see; joining a late phase means
/// working with the finished reachable set.
///
/// The order below is the pipeline order and the index of each value is
/// meaningful: a phase only sees the results of the phases before it.
///
/// | Phase | Runs after | Typical use |
/// | --- | --- | --- |
/// | [discovery] | source and package discovery | add locations or package roots |
/// | [analysis] | declaration building | inspect the declaration model |
/// | [generation] | analysis | write generated sources |
/// | [pruning] | reachability | inspect the reachable set |
/// | [persistence] | pruning | write manifests and caches |
/// | [registration] | persistence | contribute pods and declarations |
/// | [finalization] | registration | cleanup and reporting |
///
/// ### See Also
/// - `PluginExtension.resolvePhases`
/// - `PluginContext`
/// {@endtemplate}
enum PluginPhase {
  /// {@template jetleaf_plugin_phase_discovery}
  /// Locating sources and packages.
  ///
  /// The first phase: the host is still discovering the Dart files, package
  /// roots and ownership map. Extensions join it to add locations or package
  /// roots before anything is parsed, so everything downstream sees them.
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  discovery,

  /// {@template jetleaf_plugin_phase_analysis}
  /// Parsing sources and building the declaration model.
  ///
  /// The host has located the sources and is resolving declarations. An
  /// extension joins it to inspect the declaration model (the same one later
  /// consumed by the AOT registrar) and to record findings before generation.
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  analysis,

  /// {@template jetleaf_plugin_phase_generation}
  /// Producing generated sources and metadata.
  ///
  /// The phase where output is written: generated Dart sources, metadata and
  /// any file later phases or the runtime will read. It is the default phase
  /// for an `AbstractPluginExtension`, because most extensions generate
  /// something and need the declaration model from [analysis].
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  generation,

  /// {@template jetleaf_plugin_phase_pruning}
  /// Pruning unreachable declarations.
  ///
  /// The reachability walk has produced the set of declarations actually used.
  /// An extension joins it to inspect that reachable set or to influence what
  /// is kept; `PluginContext.readReachability()` is populated from this phase
  /// onward.
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  pruning,

  /// {@template jetleaf_plugin_phase_persistence}
  /// Writing artifacts and manifests.
  ///
  /// Used to persist the result of earlier phases: manifests, caches and
  /// bookkeeping files. Work here should be durable output rather than model
  /// mutation, since later phases expect the pruned result to be stable.
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  persistence,

  /// {@template jetleaf_plugin_phase_registration}
  /// Contributing pods and declarations to the AOT registry.
  ///
  /// The registry is being assembled for ahead-of-time compilation. An
  /// extension joins it to register pod definitions and declarations that must
  /// exist at runtime, after the reachable set has been fixed.
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  registration,

  /// {@template jetleaf_plugin_phase_finalization}
  /// Cleanup after registration.
  ///
  /// The last phase: the registry is complete and the build is winding down.
  /// Use it for cleanup, summaries and reporting rather than for producing
  /// sources that later phases would need.
  ///
  /// ### See Also
  /// - [PluginPhase]
  /// {@endtemplate}
  finalization,
}
