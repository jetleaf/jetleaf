import 'build_api_version.dart';
import '../context/build_context.dart';
import 'build_phase.dart';

/// {@template jetleaf_build_extension}
/// A participant in the Jetleaf build pipeline.
///
/// Extensions are grouped by [BuildPhase] and ordered deterministically:
/// `runsAfter` dependencies first, then `resolvePriority()`, then id.
///
/// ### Contract and invariants
/// - `obtainId()` is unique across the build.
/// - `readSupportedApiVersions()` must include
///   [BuildApiVersion.CURRENT] or the build fails before running.
/// - `run(BuildContext)` must be deterministic and must write only through the
///   context's artifact sink.
/// - A failure stops the build unless `isBestEffort()` is true.
///
/// ### Example
/// ```dart
/// final class BuildInfoExtension extends AbstractBuildExtension {
///   @override
///   String obtainId() => 'build-info';
///
///   @override
///   Future<void> run(BuildContext context) async {
///     await context.obtainArtifacts().write(
///       relativePath: '.jetleaf/build/build_info.txt',
///       content: context.resolvePackageName(),
///       owner: obtainId(),
///     );
///   }
/// }
/// ```
/// {@endtemplate}
abstract interface class BuildExtension {
  /// {@template jetleaf_build_extension_obtain_id}
  /// Returns the stable identifier of this extension.
  ///
  /// The id is the key the build uses everywhere: the order resolver rejects
  /// duplicates with `BuildExtensionDuplicateIdException`, `runsAfter` lists
  /// refer to extensions by id, diagnostics name it, and the manifest records
  /// it. It must therefore be unique across the whole build and stable between
  /// runs so incremental caches stay valid.
  ///
  /// ### Returns
  /// A non-empty identifier, conventionally `kebab-case` (for example
  /// `build-info`).
  ///
  /// ### Contract and invariants
  /// - Two configured extensions may never return the same value.
  /// - The value must not depend on the environment or on the build phase.
  ///
  /// ### See Also
  /// - [resolveRunsAfter]
  /// - [readVersion]
  /// {@endtemplate}
  String obtainId();

  /// {@template jetleaf_build_extension_read_version}
  /// Returns the version of this extension, independent of the SPI version.
  ///
  /// It describes the extension implementation itself and is meant for the
  /// build manifest and diagnostics, so an artifact can be traced back to the
  /// extension that produced it. [readSupportedApiVersions] answers a
  /// different question: which host API the extension can talk to.
  ///
  /// ### Returns
  /// A human-readable version string such as `1.0.0`.
  ///
  /// ### Notes
  /// The current extension host does not read this value; it is intended for
  /// the manifest. `AbstractBuildExtension` defaults it to `1.0.0`.
  ///
  /// ### See Also
  /// - [readSupportedApiVersions]
  /// - [BuildApiVersion]
  /// {@endtemplate}
  String readVersion();

  /// {@template jetleaf_build_extension_read_supported_api_versions}
  /// Returns the range of build SPI versions this extension can run against.
  ///
  /// Before any extension runs, the host compares this range with the version
  /// implemented by the context (`BuildContext.readApiVersion()`, currently
  /// [BuildApiVersion.CURRENT]) using [BuildApiVersionRange.includes]. An
  /// out-of-range extension aborts the build with
  /// `BuildExtensionUnsupportedApiVersionException`, which reports the
  /// extension id, the host version and both bounds.
  ///
  /// ### Returns
  /// An inclusive [BuildApiVersionRange]. `AbstractBuildExtension` defaults to
  /// [BuildApiVersion.CURRENT_RANGE].
  ///
  /// ### See Also
  /// - [BuildApiVersionRange]
  /// - [BuildApiVersion]
  /// {@endtemplate}
  BuildApiVersionRange readSupportedApiVersions();

  /// {@template jetleaf_build_extension_resolve_phases}
  /// Returns the phases this extension participates in.
  ///
  /// The order resolver puts the extension into each listed phase, and the
  /// host invokes [run] once per phase. Listing several phases is therefore
  /// how one extension does work at different points in the pipeline;
  /// returning an empty set means it never runs.
  ///
  /// ### Returns
  /// A set of [BuildPhase] values. `AbstractBuildExtension` defaults to
  /// `{BuildPhase.generation}`.
  ///
  /// ### See Also
  /// - [BuildPhase]
  /// - [run]
  /// {@endtemplate}
  Set<BuildPhase> resolvePhases();

  /// {@template jetleaf_build_extension_resolve_runs_after}
  /// Returns the ids of extensions that must run before this one.
  ///
  /// Dependencies are honoured only when both extensions share a phase; a
  /// dependency in an earlier phase is already satisfied by phase order.
  /// Inside a phase the resolver builds a graph from these declarations: an
  /// id that is not configured raises
  /// `BuildExtensionUnknownDependencyException`, and a cycle raises
  /// `BuildExtensionCycleException` with the closed path.
  ///
  /// ### Returns
  /// Extension ids, matching values returned by [obtainId].
  /// `AbstractBuildExtension` defaults to an empty list.
  ///
  /// ### See Also
  /// - [resolvePriority]
  /// - [obtainId]
  /// {@endtemplate}
  List<String> resolveRunsAfter();

  /// {@template jetleaf_build_extension_resolve_priority}
  /// Returns the tie-break used among extensions of the same phase.
  ///
  /// When several extensions are ready (their dependencies satisfied), the
  /// resolver sorts them by descending priority and then by ascending id. A
  /// higher number therefore runs earlier; the default `0` leaves the id as
  /// the only tie-break. Use it when order matters but no explicit
  /// [resolveRunsAfter] dependency exists.
  ///
  /// ### Returns
  /// An integer priority. `AbstractBuildExtension` defaults to `0`.
  ///
  /// ### See Also
  /// - [resolveRunsAfter]
  /// {@endtemplate}
  int resolvePriority();

  /// {@template jetleaf_build_extension_is_best_effort}
  /// Whether a failure of this extension is tolerated.
  ///
  /// When [run] throws, the host always records the failed run and reports a
  /// `BUILD_EXTENSION_FAILED` diagnostic. If this returns `false` it then
  /// rethrows as `BuildExtensionExecutionException` and stops the build; if it
  /// returns `true` it moves on to the next extension. Best effort suits
  /// optional outputs such as reports, never artifacts the rest of the build
  /// depends on.
  ///
  /// ### Returns
  /// `false` by default in `AbstractBuildExtension`.
  /// {@endtemplate}
  bool isBestEffort();

  /// {@template jetleaf_build_extension_run}
  /// Runs this extension for one phase invocation.
  ///
  /// The host calls it once for every phase returned by [resolvePhases], in
  /// the order resolved from [resolveRunsAfter] and [resolvePriority], passing
  /// the capability-scoped [BuildContext]. Implementations must be
  /// deterministic and write only through the context's artifact sink, so
  /// identical inputs produce identical artifacts.
  ///
  /// ### Parameters
  /// - [context]: the services and data for this build; it never exposes the
  ///   application object and cannot reconfigure the pipeline.
  ///
  /// ### Returns
  /// A future that completes when the work for this phase is done. The host
  /// awaits it before starting the next extension.
  ///
  /// ### Throws
  /// Anything the implementation throws is caught by the host, recorded, and
  /// rethrown as `BuildExtensionExecutionException` unless [isBestEffort] is
  /// `true`.
  /// {@endtemplate}
  Future<void> run(BuildContext context);
}