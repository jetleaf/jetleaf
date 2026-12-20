/// Build-extension SPI for the Jetleaf build pipeline.
///
/// The Jetleaf build is not a single program but an ordered composition of
/// extensions. Each extension contributes one concern -- discovering sources,
/// analyzing declarations, generating code, pruning unreachable output,
/// persisting caches, registering AOT entries or finalizing the run -- and the
/// host executes them in a deterministic order. This library defines the
/// contracts an extension implements, the services it receives, and the
/// infrastructure that loads, orders and runs it.
///
/// ### The pipeline
///
/// Work is grouped into [BuildPhase]s that run in declaration order:
/// `discovery`, `analysis`, `generation`, `pruning`, `persistence`,
/// `registration` and `finalization`. Within a phase, extensions are ordered by
/// their `runsAfter` graph, then by priority (higher first), then by ascending
/// id. [BuildMode] distinguishes an application build, a test-registry build,
/// proxy generation and development/hot-reload generation.
///
/// ### Authoring an extension
///
/// Implement [BuildExtension], or extend [AbstractBuildExtension] to inherit
/// conservative defaults -- version `1.0.0`, the host's current SPI range, the
/// `generation` phase, no ordering dependencies, priority `0` and
/// non-best-effort -- and override only what changes:
///
/// - `obtainId()` returns a stable id that is unique across the build.
/// - `readSupportedApiVersions()` must include [BuildApiVersion.CURRENT].
/// - `resolvePhases()` declares the phases the extension joins.
/// - `resolveRunsAfter()` names ids that must run first in the same phase.
/// - `resolvePriority()` breaks ties inside a phase.
/// - `isBestEffort()` decides whether a failure aborts the build.
/// - `run(BuildContext)` performs the work.
///
/// Inside `run` you read everything through the immutable [BuildContext]:
/// project root, package name, mode, arguments, logger, discovered files, the
/// declaration model, the shared [AnalyzerService] and [PackageGraphService],
/// and the reachability result. You write output only through [ArtifactSink],
/// which records every path against its owner so cleanup deletes exactly your
/// files and never another extension's, and you report problems through
/// [DiagnosticSink]. An error diagnostic stops the build unless the extension is
/// best-effort.
///
/// ### Example
///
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
///
/// ### Lifecycle
///
/// 1. Load: a [BuildExtensionLoader] produces the configured extensions, for
///    example [BuiltInExtensionLoader] reading a [BuildExtensionRegistry].
/// 2. Order: the host validates each extension's SPI range against
///    `BuildContext.readApiVersion()`, then the
///    [BuildExtensionOrderResolver] groups them by phase and rejects duplicate
///    ids, unknown dependencies and cycles.
/// 3. Host: [BuildExtensionHost] runs the extensions phase by phase, records a
///    [BuildExtensionRun] per invocation and aggregates a
///    [BuildExtensionOutcome]. A failing best-effort extension is reported and
///    skipped; any other failure is reported and rethrown as
///    [BuildExtensionExecutionException].
///
/// ### Entry points
///
/// - [BuildExtension] and [AbstractBuildExtension] -- the contract to
///   implement and its default base.
/// - [BuildContext] and [BuildContextBuilder] -- the per-run services and the
///   builder that assembles them.
/// - [ArtifactSink] and [DiagnosticSink] -- output and reporting.
/// - [BuildExtensionRegistry] and [BuildExtensionLoader] -- discovery.
/// - [BuildExtensionOrderResolver] and [BuildExtensionHost] -- ordering and
///   execution.
/// - [BuildApiVersion] and [BuildApiVersionRange] -- the SPI version the host
///   advertises and the range an extension supports.
///
/// ### See Also
///
/// - [BuildPhase] and [BuildMode]
/// - [BuildExtensionException] and its subtypes
/// - [AnalyzerService] and [PackageGraphService]
library;

// Build extension SPI (contracts, defaults and infrastructure).
export 'src/extension/analyzer_service.dart';
export 'src/extension/artifact_sink.dart';
export 'src/extension/core/build_api_version.dart';
export 'src/extension/context/build_context.dart';
export 'src/extension/core/build_extension.dart';
export 'src/extension/core/build_mode.dart';
export 'src/extension/core/build_phase.dart';
export 'src/extension/diagnostic_sink.dart';
export 'src/extension/package_graph_service.dart';
export 'src/extension/core/abstract_build_extension.dart';
export 'src/extension/context/build_context_builder.dart';
export 'src/extension/context/default_build_context.dart';
export 'src/extension/build_extension_exception.dart';
export 'src/extension/build_extension_host.dart';
export 'src/extension/build_extension_loader.dart';
export 'src/extension/build_extension_order_resolver.dart';
export 'src/extension/build_extension_registry.dart';
export 'src/extension/builtin/build_extension_catalog.dart';
export 'src/extension/builtin/build_summary_extension.dart';
export 'src/extension/project/project_extension_runner.dart';