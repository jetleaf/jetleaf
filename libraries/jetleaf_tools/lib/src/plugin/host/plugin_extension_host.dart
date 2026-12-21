import 'package:jetleaf_core/lang.dart';

import '../registry/plugin_extension_order_resolver.dart' show PluginExtensionOrderResolver;
import '../registry/plugin_extension_registry.dart' show PluginExtensionRegistry;
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template build_extension_run_class}
/// Record of one extension invocation.
///
/// The host appends one entry per extension per phase, whether the call
/// succeeded or threw, so the resulting [PluginExtensionOutcome.runs] list is a
/// complete log of what executed and in which order.
///
/// Durations are diagnostic only; they are never written into generated
/// artifacts, so they cannot make a build non-deterministic.
///
/// Equality is value-based through [EqualsAndHashCode], which compares
/// [extensionId], [phase], [duration] and [isSuccess].
/// {@endtemplate}
final class PluginExtensionRun with EqualsAndHashCode {
  /// {@template build_extension_run_extension_id}
  /// Id of the extension that was invoked, as returned by
  /// `PluginExtension.obtainId()`.
  ///
  /// It links the record to the extension's configuration and diagnostics. It
  /// is never empty, and the same id can appear several times in one outcome
  /// when the extension joins several phases.
  ///
  /// ### See Also
  /// - [phase]
  /// - [isSuccess]
  /// {@endtemplate}
  final String extensionId;

  /// {@template build_extension_run_phase}
  /// The [PluginPhase] the extension was running in.
  ///
  /// An extension that joins several phases produces one run per phase, each
  /// tagged with its own phase.
  /// {@endtemplate}
  final PluginPhase phase;

  /// {@template build_extension_run_duration}
  /// Wall-clock duration of the invocation, measured with a [Stopwatch].
  ///
  /// It includes everything the extension awaited. It is recorded for both
  /// successful and failed runs, and is diagnostic only.
  /// {@endtemplate}
  final Duration duration;

  /// {@template build_extension_run_is_success}
  /// Whether the invocation completed without throwing.
  ///
  /// A `false` value means the host caught an error from the extension; the
  /// matching diagnostic is in the outcome and, for a non-best-effort
  /// extension, the build was aborted.
  /// {@endtemplate}
  final bool isSuccess;

  /// {@template build_extension_run_constructor}
  /// Creates a run record.
  ///
  /// The host builds one record per extension per phase immediately after the
  /// invocation, using the stopwatch it started before calling `run`. All four
  /// values are required and stored as given; the constructor does not validate
  /// the duration or derive success from anything.
  ///
  /// ### Parameters
  /// - [extensionId]: id of the invoked extension.
  /// - [phase]: phase it ran in.
  /// - [duration]: measured wall-clock duration.
  /// - [isSuccess]: whether it completed without throwing.
  ///
  /// ### Notes
  /// It is a `const` constructor, so a record with constant arguments can be
  /// built at compile time, which is useful in tests. Equality is value-based
  /// over all four fields through [EqualsAndHashCode].
  /// {@endtemplate}
  const PluginExtensionRun({
    required this.extensionId,
    required this.phase,
    required this.duration,
    required this.isSuccess,
  });

  @override
  List<Object?> equalizedProperties() => [extensionId, phase, duration, isSuccess];
}

/// {@template build_extension_outcome_class}
/// Aggregate result of one extension host run.
///
/// The host returns it after every phase has been processed, so a caller can
/// inspect both what ran and what was reported without holding on to the
/// context. It is also what a best-effort build returns when some extensions
/// failed: the failures are visible in [runs] and [diagnostics], but nothing
/// was thrown.
///
/// Equality is value-based through [EqualsAndHashCode] over [runs] and
/// [diagnostics].
/// {@endtemplate}
final class PluginExtensionOutcome with EqualsAndHashCode {
  /// {@template build_extension_outcome_runs}
  /// Every run record, in execution order: phase declaration order first,
  /// then the resolved order inside each phase.
  ///
  /// Failed runs are included with `isSuccess == false`, so the list can be
  /// filtered to find them.
  /// {@endtemplate}
  final List<PluginExtensionRun> runs;

  /// {@template build_extension_outcome_diagnostics}
  /// Diagnostics collected during the run, in report order.
  ///
  /// This is a snapshot read from the context's diagnostic sink after the
  /// run, so it includes messages reported by extensions as well as the
  /// `BUILD_EXTENSION_FAILED` errors the host reports for thrown extensions.
  /// {@endtemplate}
  final List<PluginDiagnostic> diagnostics;

  /// {@template build_extension_outcome_constructor}
  /// Creates an outcome from the recorded runs and diagnostics.
  ///
  /// The host calls it once, after the phase loop, with the list it has built
  /// incrementally and a snapshot of the context's diagnostic sink. Both
  /// arguments are required and stored as given; no copying or filtering is
  /// performed.
  ///
  /// ### Parameters
  /// - [runs]: run records in execution order.
  /// - [diagnostics]: diagnostics collected during the run.
  ///
  /// ### Notes
  /// It is a `const` constructor. Equality is value-based over both lists
  /// through [EqualsAndHashCode], so two outcomes are equal only when their
  /// lists compare equal element by element.
  /// {@endtemplate}
  const PluginExtensionOutcome({
    required this.runs,
    required this.diagnostics,
  });

  /// {@template build_extension_outcome_has_failures}
  /// Whether any run failed.
  ///
  /// ### Returns
  /// `true` when at least one record in [runs] has `isSuccess == false`,
  /// `false` for an empty or fully successful run list.
  ///
  /// ### Notes
  /// It is computed as the negation of `noneMatch` over unsuccessful runs. It
  /// says nothing about diagnostics: an extension can report an error
  /// diagnostic without its run being marked failed, and a failed
  /// best-effort run does not throw despite setting this to `true`.
  /// {@endtemplate}
  bool hasFailures() => !runs.noneMatch((run) => !run.isSuccess);

  @override
  List<Object?> equalizedProperties() => [runs, diagnostics];
}

/// {@template build_extension_host_class}
/// Executes the configured extensions in deterministic phase order.
///
/// The host is the single entry point of the extension system: it validates
/// SPI compatibility, orders the extensions, runs them and owns the failure
/// policy. Callers depend on this interface so the implementation can be
/// swapped through the constructor of the build pipeline, for example in
/// tests.
///
/// ### Contract and invariants
/// - A run either returns an outcome or throws; it never both returns and
///   leaves a fatal failure unreported.
/// - Structural problems are detected before any extension runs.
///
/// ### See Also
/// - [DefaultBuildExtensionHost]
/// - [PluginExtensionRegistry]
/// - [PluginExtensionOrderResolver]
/// {@endtemplate}
abstract interface class PluginExtensionHost {
  /// {@template build_extension_host_run}
  /// Runs every configured extension for [context].
  ///
  /// ### Parameters
  /// - [context]: the capability-scoped build view handed to every extension.
  ///   The host reads the configured extensions, the SPI version and the
  ///   diagnostic sink from it.
  ///
  /// ### Returns
  /// The recorded runs and the diagnostics collected during the run.
  ///
  /// ### Throws
  /// - [PluginUnsupportedApiVersionException] when an extension's
  ///   range excludes the host version.
  /// - [PluginDuplicateIdException] for repeated ids.
  /// - [PluginUnknownDependencyException] for unknown `runsAfter`.
  /// - [PluginCycleException] when dependencies form a cycle.
  /// - [PluginExecutionException] when a non-best-effort extension
  ///   fails.
  /// {@endtemplate}
  Future<PluginExtensionOutcome> run(PluginContext context);
}

/// {@template default_build_extension_host_class}
/// Default [PluginExtensionHost], composed from a registry and an order
/// resolver.
///
/// ### Pipeline
/// 1. Read the configured extensions from the registry.
/// 2. Validate every extension's SPI range against the host version reported
///    by `PluginContext.readApiVersion()`.
/// 3. Resolve the deterministic per-phase order.
/// 4. Run phase by phase (in [PluginPhase] declaration order), recording the
///    duration and success of each invocation.
/// 5. Aggregate the runs and the diagnostics into a [PluginExtensionOutcome].
///
/// A failing best-effort extension is reported and skipped; the loop then
/// continues with the next extension. Any other failure is reported and
/// rethrown as [PluginExecutionException], which stops the build.
///
/// ### See Also
/// - [PluginExtensionRegistry]
/// - [PluginExtensionOrderResolver]
/// {@endtemplate}
final class DefaultBuildExtensionHost implements PluginExtensionHost {
  /// {@template default_build_extension_host_registry}
  /// Source of the configured extensions.
  ///
  /// It is read once per [run] call; the host never caches the list.
  /// {@endtemplate}
  final PluginExtensionRegistry _registry;

  /// {@template default_build_extension_host_order_resolver}
  /// Resolver that turns the flat extension list into a per-phase order.
  ///
  /// It is also responsible for validating ids and dependencies, so the host
  /// does not repeat those checks.
  /// {@endtemplate}
  final PluginExtensionOrderResolver _orderResolver;

  /// Optional callback invoked right before an extension runs.
  final void Function(PluginExtension extension, PluginPhase phase)? onRunStart;

  /// Optional callback invoked right after an extension finishes, successfully
  /// or not.
  final void Function(PluginExtensionRun run)? onRunEnd;

  /// {@template default_build_extension_host_constructor}
  /// Creates a host over the given collaborators.
  ///
  /// All collaborators are used on every [run] call; the host keeps no other
  /// state between calls, so one instance can be reused.
  ///
  /// ### Parameters
  /// - `_registry`: where the configured extensions come from.
  /// - `_orderResolver`: how they are ordered inside each phase.
  /// - [onRunStart]: optional observer called before each extension runs.
  /// - [onRunEnd]: optional observer called after each extension finishes.
  ///
  /// ### Notes
  /// The constructor is `const` and does not validate the collaborators. They
  /// are expected to agree: every extension returned by the registry must be
  /// acceptable to the resolver, which is why the resolver performs the id and
  /// dependency checks.
  /// {@endtemplate}
  const DefaultBuildExtensionHost(
    this._registry,
    this._orderResolver, {
    this.onRunStart,
    this.onRunEnd,
  });

  @override
  Future<PluginExtensionOutcome> run(PluginContext context) async {
    final extensions = _registry.readExtensions();
    _validateVersions(extensions, context.readApiVersion());

    final ordered = _orderResolver.resolve(extensions);
    final runs = <PluginExtensionRun>[];
    final diagnostics = context.obtainDiagnostics();

    for (final phase in PluginPhase.values) {
      for (final extension in ordered[phase] ?? const <PluginExtension>[]) {
        onRunStart?.call(extension, phase);
        final stopwatch = Stopwatch()..start();
        try {
          await extension.run(context);
          final record = PluginExtensionRun(
            extensionId: extension.obtainId(),
            phase: phase,
            duration: stopwatch.elapsed,
            isSuccess: true,
          );
          runs.add(record);
          onRunEnd?.call(record);
        } catch (error) {
          final record = PluginExtensionRun(
            extensionId: extension.obtainId(),
            phase: phase,
            duration: stopwatch.elapsed,
            isSuccess: false,
          );
          runs.add(record);
          onRunEnd?.call(record);
          diagnostics.reportError(
            'BUILD_EXTENSION_FAILED',
            'Extension "${extension.obtainId()}" failed in phase '
            '${phase.name}: $error',
          );

          if (!extension.isBestEffort()) {
            throw PluginExecutionException(
              extension.obtainId(),
              error,
            );
          }
        }
      }
    }

    return PluginExtensionOutcome(
      runs: runs,
      diagnostics: diagnostics.readDiagnostics(),
    );
  }

  /// {@template default_build_extension_host_validate_versions}
  /// Rejects extensions that do not support [hostVersion].
  ///
  /// It walks [extensions] in list order and compares each declared range with
  /// the host version using the range's inclusive `includes` check. The first
  /// incompatible extension aborts the walk with
  /// [PluginUnsupportedApiVersionException], carrying that extension's
  /// id, the host version and both range bounds.
  ///
  /// ### Parameters
  /// - [extensions]: the configured extensions, already read from the
  ///   registry.
  /// - [hostVersion]: the SPI version the host implements.
  ///
  /// ### Throws
  /// [PluginUnsupportedApiVersionException] when a range excludes
  /// [hostVersion].
  /// {@endtemplate}
  void _validateVersions(List<PluginExtension> extensions, int hostVersion) {
    for (final extension in extensions) {
      final range = extension.readSupportedApiVersions();
      if (!range.includes(hostVersion)) {
        throw PluginUnsupportedApiVersionException(
          extensionId: extension.obtainId(),
          hostVersion: hostVersion,
          minimumVersion: range.minimum,
          maximumVersion: range.maximum,
        );
      }
    }
  }
}