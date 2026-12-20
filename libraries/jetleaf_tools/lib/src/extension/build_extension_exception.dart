import 'package:jetleaf_core/lang.dart';

/// {@template build_extension_exception_class}
/// Base class for every failure raised by the build extension system.
///
/// The extension SPI is the contract between the build pipeline and the
/// extensions that join it. A build can fail structurally (a cycle, a
/// duplicate id, a dependency on an extension that is not configured, an SPI
/// version mismatch, a reference that cannot be loaded) or while an extension
/// executes. This type groups all of those so a caller can catch one family
/// instead of enumerating every subtype.
///
/// It extends [RuntimeException], so it is an unchecked [Error] carrying a
/// message and an optional cause. The build host treats every instance as
/// fatal unless the failing extension declared `isBestEffort()`; best-effort
/// failures are reported to the diagnostic sink and then skipped.
///
/// ### Contract and invariants
/// - The message is human-readable and already names the offending extension
///   and the conflicting values, so it is useful in a log without inspecting
///   the subtype fields.
/// - Subtypes add structured fields ([BuildExtensionCycleException.cycle],
///   [BuildExtensionDuplicateIdException.id], and so on) for handlers that
///   need to react programmatically.
///
/// ### See Also
/// - [BuildExtensionCycleException]
/// - [BuildExtensionUnknownDependencyException]
/// - [BuildExtensionDuplicateIdException]
/// - [BuildExtensionUnsupportedApiVersionException]
/// - [BuildExtensionMissingException]
/// - [BuildExtensionExecutionException]
/// {@endtemplate}
class BuildExtensionException extends RuntimeException {
  /// {@template build_extension_exception_constructor}
  /// Creates a build extension failure with a human-readable [message].
  ///
  /// Subtypes call this constructor with a message built from their own
  /// fields, so the message always agrees with the structured data they
  /// expose.
  ///
  /// ### Parameters
  /// - [message]: description of the failure, ideally including the extension
  ///   id and the conflicting values.
  /// - [cause]: the lower-level error that triggered this one, if any. It is
  ///   exposed through [getCause] and rendered by [toString] when present.
  ///
  /// ### Notes
  /// The stack trace defaults to the current stack because [RuntimeException]
  /// captures it at construction time.
  /// {@endtemplate}
  BuildExtensionException(super.message, {super.cause});
}

/// {@template build_extension_cycle_exception_class}
/// Thrown when `runsAfter` declarations form a cycle.
///
/// The order resolver builds a dependency graph per phase from each
/// extension's `resolveRunsAfter()` list. If nodes remain but none of them is
/// ready, the graph contains a cycle and no valid execution order exists. The
/// exception carries the closed path so the message names the extensions that
/// point at each other.
///
/// ### Contract and invariants
/// - [cycle] is non-empty and its first and last elements are the same id.
/// - The path is extracted deterministically, starting from the smallest id in
///   the unresolved graph, so the same input always reports the same cycle.
///
/// ### See Also
/// - [BuildExtensionOrderResolver]
/// - [DefaultBuildExtensionOrderResolver]
/// {@endtemplate}
final class BuildExtensionCycleException extends BuildExtensionException {
  /// {@template build_extension_cycle_exception_cycle}
  /// The closed cycle path, for example `['a', 'b', 'c', 'a']`.
  ///
  /// The first and last entries are the same extension id, so the list reads
  /// as the loop that must be broken. It is joined with ` -> ` into the
  /// exception message.
  /// {@endtemplate}
  final List<String> cycle;

  /// {@template build_extension_cycle_exception_constructor}
  /// Creates a cycle failure from the detected [cycle] path.
  ///
  /// ### Parameters
  /// - [cycle]: the closed path, with the first and last id equal. It is
  ///   stored as given, not copied, in [cycle].
  ///
  /// ### Behavior
  /// Builds the message `Build extension ordering cycle: a -> b -> c -> a`.
  /// {@endtemplate}
  BuildExtensionCycleException(this.cycle)
      : super('Build extension ordering cycle: ${cycle.join(' -> ')}');
}

/// {@template build_extension_unknown_dependency_exception_class}
/// Thrown when `runsAfter` names an extension that is not configured.
///
/// A dependency on an id that is not part of the build can never be satisfied.
/// The resolver rejects it before ordering rather than silently dropping the
/// edge, which would silently change the execution order.
///
/// ### Contract and invariants
/// - [knownIds] is the sorted list of every id configured for the build, so a
///   typo in [dependencyId] can be spotted directly in the message.
/// - The message names both [extensionId] (the declarer) and [dependencyId]
///   (the unknown target).
///
/// ### See Also
/// - [BuildExtension.resolveRunsAfter]
/// - [DefaultBuildExtensionOrderResolver]
/// {@endtemplate}
final class BuildExtensionUnknownDependencyException extends BuildExtensionException {
  /// {@template build_extension_unknown_dependency_exception_extension_id}
  /// Id of the extension that declared the unknown dependency.
  ///
  /// This is the value `BuildExtension.obtainId()` returned for the extension
  /// being ordered, never `null` or empty. The message quotes it as the
  /// declarer, so a reader can tell which extension's `runsAfter` entry is
  /// wrong, and a handler can attribute the configuration error without
  /// parsing the message.
  ///
  /// ### See Also
  /// - [dependencyId]
  /// - [knownIds]
  /// {@endtemplate}
  final String extensionId;

  /// {@template build_extension_unknown_dependency_exception_dependency_id}
  /// The dependency id that no configured extension provides.
  ///
  /// It comes verbatim from the declaring extension's `runsAfter` list, and no
  /// extension in the build returned it from `obtainId()`. The edge can never
  /// be satisfied, so the resolver rejects the build instead of silently
  /// dropping it; the value is usually a typo or an extension that is not
  /// enabled. The message quotes it next to [extensionId], and [knownIds]
  /// lists the valid alternatives.
  ///
  /// ### See Also
  /// - [extensionId]
  /// - [knownIds]
  /// {@endtemplate}
  final String dependencyId;

  /// {@template build_extension_unknown_dependency_exception_known_ids}
  /// Every id known to the build, sorted ascending.
  ///
  /// The resolver builds this list after rejecting duplicates, so each
  /// configured id appears exactly once. It is stored as given and is included
  /// so the message can show the valid alternatives and so a caller can
  /// suggest the closest match to the misspelled [dependencyId]. It is empty
  /// only when no extension is configured, in which case no `runsAfter` entry
  /// could have been valid either.
  ///
  /// ### See Also
  /// - [extensionId]
  /// - [dependencyId]
  /// {@endtemplate}
  final List<String> knownIds;

  /// {@template build_extension_unknown_dependency_exception_constructor}
  /// Creates a failure for a dependency that is not configured.
  ///
  /// ### Parameters
  /// - [extensionId]: id of the declaring extension.
  /// - [dependencyId]: the unknown id it runs after.
  /// - [knownIds]: all configured ids, joined verbatim into the message.
  ///
  /// ### Behavior
  /// Builds a message of the form
  /// `Build extension "a" runs after unknown extension "b". Known ids: a, c`.
  /// {@endtemplate}
  BuildExtensionUnknownDependencyException({
    required this.extensionId,
    required this.dependencyId,
    required this.knownIds,
  }) : super(
    'Build extension "$extensionId" runs after unknown extension '
    '"$dependencyId". Known ids: ${knownIds.join(', ')}',
  );
}

/// {@template build_extension_duplicate_id_exception_class}
/// Thrown when two extensions declare the same id.
///
/// The id is the identity used by `runsAfter`, by run records and by
/// diagnostics. Two extensions sharing one id make ordering and reporting
/// ambiguous, so the resolver rejects the build instead of picking one
/// arbitrarily.
///
/// ### See Also
/// - [BuildExtension.obtainId]
/// - [DefaultBuildExtensionOrderResolver]
/// {@endtemplate}
final class BuildExtensionDuplicateIdException extends BuildExtensionException {
  /// {@template build_extension_duplicate_id_exception_id}
  /// The id declared more than once.
  ///
  /// It is the exact string returned by `obtainId()` from two or more
  /// configured extensions. The resolver detects the repeat while indexing the
  /// extensions, before any ordering, and quotes it in the message. Use it to
  /// locate the offending declarations; the exception does not name which
  /// extensions declared it, only the shared value.
  ///
  /// ### See Also
  /// - [BuildExtensionDuplicateIdException]
  /// {@endtemplate}
  final String id;

  /// {@template build_extension_duplicate_id_exception_constructor}
  /// Creates a duplicate-id failure for [id].
  ///
  /// ### Parameters
  /// - [id]: the repeated extension id.
  ///
  /// ### Behavior
  /// The message is `Build extension id "x" is declared more than once`.
  /// {@endtemplate}
  BuildExtensionDuplicateIdException(this.id)
      : super('Build extension id "$id" is declared more than once');
}

/// {@template build_extension_unsupported_api_version_exception_class}
/// Thrown when an extension does not support the host's SPI version.
///
/// The host advertises one version (`BuildContext.readApiVersion()`) and every
/// extension declares an inclusive range. An extension compiled against an
/// incompatible SPI could fail unpredictably at run time, so the host
/// validates all ranges before running anything.
///
/// ### Contract and invariants
/// - [hostVersion] lies outside [minimumVersion]..[maximumVersion]. The range
///   is inclusive, so a version equal to either bound is accepted and never
///   reaches this exception.
///
/// ### See Also
/// - [BuildApiVersionRange]
/// - [BuildExtension.readSupportedApiVersions]
/// - [DefaultBuildExtensionHost]
/// {@endtemplate}
final class BuildExtensionUnsupportedApiVersionException extends BuildExtensionException {
  /// {@template build_extension_unsupported_api_version_exception_extension_id}
  /// Id of the extension whose declared range excludes the host version.
  ///
  /// It is the value from `BuildExtension.obtainId()` and identifies the
  /// extension that must be upgraded, rebuilt, or disabled. The host reports it
  /// together with [hostVersion] and both range bounds, so the mismatch is
  /// visible without inspecting the extension.
  ///
  /// ### See Also
  /// - [hostVersion]
  /// - [minimumVersion]
  /// - [maximumVersion]
  /// {@endtemplate}
  final String extensionId;

  /// {@template build_extension_unsupported_api_version_exception_host_version}
  /// The SPI version implemented by the host, as reported by
  /// `BuildContext.readApiVersion()`.
  ///
  /// It is the value the extension's inclusive range was checked against. By
  /// the time this exception exists it lies strictly outside
  /// [minimumVersion]..[maximumVersion]; a version equal to either bound is
  /// accepted and never reported.
  ///
  /// ### See Also
  /// - [minimumVersion]
  /// - [maximumVersion]
  /// {@endtemplate}
  final int hostVersion;

  /// {@template build_extension_unsupported_api_version_exception_minimum_version}
  /// Lowest SPI version accepted by the extension (inclusive).
  ///
  /// Copied from `BuildApiVersionRange.minimum` for the failing extension. The
  /// range is inclusive, so [hostVersion] is rejected as too old only when it
  /// is strictly less than this value. A range with `minimum > maximum` is
  /// inverted and accepts nothing.
  ///
  /// ### See Also
  /// - [maximumVersion]
  /// - [hostVersion]
  /// {@endtemplate}
  final int minimumVersion;

  /// {@template build_extension_unsupported_api_version_exception_maximum_version}
  /// Highest SPI version accepted by the extension (inclusive).
  ///
  /// Copied from `BuildApiVersionRange.maximum` for the failing extension. The
  /// range is inclusive, so [hostVersion] is rejected as too new only when it
  /// is strictly greater than this value. It may be smaller than
  /// [minimumVersion] when the extension declared an inverted range, in which
  /// case every host version is rejected.
  ///
  /// ### See Also
  /// - [minimumVersion]
  /// - [hostVersion]
  /// {@endtemplate}
  final int maximumVersion;

  /// {@template build_extension_unsupported_api_version_exception_constructor}
  /// Creates a failure for an extension that rejects [hostVersion].
  ///
  /// ### Parameters
  /// - [extensionId]: the incompatible extension.
  /// - [hostVersion]: the version the host implements.
  /// - [minimumVersion]: lowest version the extension accepts.
  /// - [maximumVersion]: highest version the extension accepts.
  ///
  /// ### Behavior
  /// The message is
  /// `Build extension "x" supports SPI versions 1..2 but the host implements 3`.
  /// {@endtemplate}
  BuildExtensionUnsupportedApiVersionException({
    required this.extensionId,
    required this.hostVersion,
    required this.minimumVersion,
    required this.maximumVersion,
  }) : super(
    'Build extension "$extensionId" supports SPI versions '
    '$minimumVersion..$maximumVersion but the host implements '
    '$hostVersion',
  );
}

/// {@template build_extension_missing_exception_class}
/// Thrown when a configured extension cannot be loaded.
///
/// The reference is the configuration entry (`pkg:Class`) and the reason
/// explains why it could not be produced, such as a missing package or an
/// unknown class. Keeping both in the message means a broken entry is never
/// silently skipped.
///
/// ### See Also
/// - [BuildExtensionLoader]
/// {@endtemplate}
final class BuildExtensionMissingException extends BuildExtensionException {
  /// {@template build_extension_missing_exception_reference}
  /// The configured extension reference that could not be loaded, for example
  /// `pkg:Class`.
  ///
  /// It is the raw configuration entry, not a normalized class name, and the
  /// message quotes it verbatim so a user can find the line that needs fixing.
  /// It is always non-null; the reason for the failure is folded into the
  /// message rather than stored in a field.
  ///
  /// ### See Also
  /// - [BuildExtensionMissingException]
  /// {@endtemplate}
  final String reference;

  /// {@template build_extension_missing_exception_constructor}
  /// Creates a failure for an extension reference that could not be loaded.
  ///
  /// ### Parameters
  /// - [reference]: the configured entry that failed to load.
  /// - [reason]: why loading failed. It is folded into the message but not
  ///   stored in a field, so recover it from the message or the cause.
  ///
  /// ### Behavior
  /// The message is `Build extension "ref" could not be loaded: reason`.
  /// {@endtemplate}
  BuildExtensionMissingException(this.reference, String reason)
      : super('Build extension "$reference" could not be loaded: $reason');
}

/// {@template build_extension_execution_exception_class}
/// Thrown when an extension fails during execution and is not best-effort.
///
/// The host records the failed run, reports a `BUILD_EXTENSION_FAILED`
/// diagnostic, and then throws this exception to abort the build. A
/// best-effort extension produces the same record and diagnostic but does not
/// throw this, so the build continues with the next extension.
///
/// ### Contract and invariants
/// - [extensionId] identifies the extension that threw.
/// - The original error is only embedded in the message; it is not exposed as
///   the cause, so the message is the only place to recover its text.
///
/// ### See Also
/// - [BuildExtension.isBestEffort]
/// - [DefaultBuildExtensionHost]
/// {@endtemplate}
final class BuildExtensionExecutionException extends BuildExtensionException {
  /// {@template build_extension_execution_exception_extension_id}
  /// Id of the extension that failed.
  ///
  /// It is the `obtainId()` value of the extension whose `run` threw. The host
  /// uses it in the `BUILD_EXTENSION_FAILED` diagnostic and quotes it in this
  /// exception's message, so it links the thrown failure back to the run record
  /// with `isSuccess == false` and to the extension's configuration entry.
  ///
  /// ### See Also
  /// - [BuildExtensionExecutionException]
  /// - `BuildExtensionRun`
  /// {@endtemplate}
  final String extensionId;

  /// {@template build_extension_execution_exception_constructor}
  /// Creates a fatal execution failure for [extensionId].
  ///
  /// ### Parameters
  /// - [extensionId]: the extension that threw.
  /// - [error]: the original error. Its text is embedded in the message.
  /// - [stackTrace]: accepted for call-site symmetry but currently ignored, so
  ///   the recorded stack trace is the one captured when this exception was
  ///   constructed.
  ///
  /// ### Behavior
  /// The message is `Build extension "x" failed: <error>`.
  /// {@endtemplate}
  BuildExtensionExecutionException(
    this.extensionId,
    Object error, {
    StackTrace? stackTrace,
  }) : super('Build extension "$extensionId" failed: $error');
}