/// {@template jetleaf_build_phase}
/// A named stage of the Jetleaf build pipeline that extensions can join.
///
/// Phases run in declaration order: the host iterates `BuildPhase.values`, so
/// the order written in this enum is the execution order. Within one phase
/// extensions are ordered by their `runsAfter` graph, then priority, then id
/// (see `DefaultBuildExtensionOrderResolver`).
///
/// An extension declares the phases it joins through `resolvePhases()` and is
/// invoked once per phase. The order resolver returns every phase, possibly
/// with an empty list, so a phase with no extensions is simply skipped by the
/// host loop.
///
/// ### See Also
/// - [BuildPhase.discovery]
/// - [BuildPhase.analysis]
/// - [BuildPhase.generation]
/// - [BuildPhase.pruning]
/// - [BuildPhase.persistence]
/// - [BuildPhase.registration]
/// - [BuildPhase.finalization]
/// {@endtemplate}
enum BuildPhase {
  /// {@template jetleaf_build_phase_discovery}
  /// The first phase: locating sources and packages.
  ///
  /// Extensions here discover the Dart files to analyze and resolve the
  /// package graph. Later phases consume what discovery produces, so an
  /// extension that needs both a resource and a later stage declares this
  /// phase as well as the one where it consumes it.
  ///
  /// ### See Also
  /// - [analysis]
  /// - [generation]
  /// {@endtemplate}
  discovery,

  /// {@template jetleaf_build_phase_analysis}
  /// Parsing sources and building the declaration model.
  ///
  /// Runs after [discovery] with the discovered sources available. Extensions
  /// here read source text and produce or enrich the declaration model that
  /// generation and registration consume. They should not write final
  /// artifacts; that belongs to [generation].
  ///
  /// ### See Also
  /// - [discovery]
  /// - [generation]
  /// {@endtemplate}
  analysis,

  /// {@template jetleaf_build_phase_generation}
  /// Producing generated sources and metadata.
  ///
  /// This is the phase `AbstractBuildExtension` joins by default. Extensions
  /// here turn the declaration model into generated Dart sources and metadata,
  /// writing through the context's artifact sink. Ordering inside the phase
  /// matters because one generator may consume another's output through
  /// `runsAfter`.
  ///
  /// ### See Also
  /// - [analysis]
  /// - [pruning]
  /// {@endtemplate}
  generation,

  /// {@template jetleaf_build_phase_pruning}
  /// Deciding what survives reachability.
  ///
  /// Runs after generation. Reachability analysis marks the declarations that
  /// can be reached from entry points; extensions here remove or flag what
  /// cannot, so [persistence] and [registration] only see the surviving set.
  /// `BuildContext.readReachability()` returns `null` when tree shaking is
  /// disabled, so extensions must handle that case.
  ///
  /// ### See Also
  /// - [generation]
  /// - [persistence]
  /// {@endtemplate}
  pruning,

  /// {@template jetleaf_build_phase_persistence}
  /// Writing caches and manifests.
  ///
  /// Extensions here persist the results of earlier phases: caches that speed
  /// up the next build and manifests that record what was produced and by
  /// which extension version. Writes go through the artifact sink so the build
  /// stays deterministic.
  ///
  /// ### See Also
  /// - [pruning]
  /// - [registration]
  /// {@endtemplate}
  persistence,

  /// {@template jetleaf_build_phase_registration}
  /// Emitting the AOT registries.
  ///
  /// The last content-producing phase: extensions generate the ahead-of-time
  /// registry code that wires declarations into the runtime. It runs after
  /// [pruning], so pruned declarations are not registered, and before
  /// [finalization], which no longer expects new artifacts.
  ///
  /// ### See Also
  /// - [persistence]
  /// - [finalization]
  /// {@endtemplate}
  registration,

  /// {@template jetleaf_build_phase_finalization}
  /// Reporting, cleanup and post-build work.
  ///
  /// Always last. Extensions here read the accumulated diagnostics, remove
  /// temporary state and perform any other post-build work. Nothing runs after
  /// them, so they must not produce artifacts that other phases consume.
  ///
  /// ### See Also
  /// - [registration]
  /// {@endtemplate}
  finalization,
}
