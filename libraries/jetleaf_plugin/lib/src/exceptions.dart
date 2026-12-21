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

/// {@template jetleaf_plugin_exception}
/// Base error for plugin discovery, ordering and execution.
///
/// Every failure raised by the plugin pipeline extends this type, so a host can
/// catch it once and still inspect the concrete subclass to learn what went
/// wrong. It carries a human-readable message and, when the failure wraps
/// another error, the original object as its cause.
///
/// The host uses it as the single catch point around loading, ordering, version
/// validation and execution of extensions.
///
/// ### Contract and invariants
/// - The message is already formatted for humans and names the offending ids.
/// - `cause` is `null` unless the thrower supplied one.
/// - The stack trace is captured when the exception is constructed.
///
/// ### Notes
/// It is a [RuntimeException], so it is an unchecked error rather than a
/// checked exception and can be thrown from any pipeline stage.
///
/// ### See Also
/// - [PluginCycleException]
/// - [PluginUnknownDependencyException]
/// - [PluginDuplicateIdException]
/// - [PluginUnsupportedApiVersionException]
/// - [PluginMissingException]
/// - [PluginExecutionException]
/// {@endtemplate}
class PluginException extends RuntimeException {
  /// {@template jetleaf_plugin_exception_constructor}
  /// Creates a plugin error with a preformatted [message].
  ///
  /// ### Parameters
  /// - [message]: the human-readable description, usually naming the plugin
  ///   ids involved.
  /// - [cause]: the underlying error, when this exception wraps another
  ///   failure; it is exposed unchanged through the inherited `cause` field.
  ///
  /// ### Behavior
  /// The message is stored as-is, with no prefix added. The stack trace is
  /// captured from the construction site because this constructor does not
  /// forward an explicit one.
  ///
  /// ### Example
  /// ```dart
  /// throw PluginException('Plugin pipeline failed', cause: error);
  /// ```
  /// {@endtemplate}
  PluginException(super.message, {super.cause});
}

/// {@template jetleaf_plugin_cycle_exception}
/// Thrown when extension ordering contains a cycle.
///
/// The order resolver builds a dependency graph from every extension's
/// `resolveRunsAfter()` ids and processes it topologically. When no node is
/// ready while some remain, the remaining graph contains a cycle and this
/// exception reports one path through it.
///
/// ### Contract and invariants
/// - [cycle] starts and ends with the same id, for example
///   `['a', 'b', 'c', 'a']`.
/// - The message is `Plugin ordering cycle: a -> b -> c -> a`.
///
/// ### See Also
/// - [PluginException]
/// {@endtemplate}
final class PluginCycleException extends PluginException {
  /// {@template jetleaf_plugin_cycle_exception_cycle}
  /// The ids forming the cycle, in order.
  ///
  /// The first and last entries are the same id, so the list is a closed path:
  /// each entry depends on the next one. It is stored by reference, not copied,
  /// and is never empty for an exception produced by the order resolver.
  /// {@endtemplate}
  final List<String> cycle;

  /// {@template jetleaf_plugin_cycle_exception_constructor}
  /// Creates a cycle error and formats the path into the message.
  ///
  /// ### Parameters
  /// - [cycle]: the closed path of ids; it is stored in [cycle] and joined
  ///   with ` -> ` for the message.
  ///
  /// ### Example
  /// ```dart
  /// throw PluginCycleException(['a', 'b', 'a']);
  /// // Plugin ordering cycle: a -> b -> a
  /// ```
  /// {@endtemplate}
  PluginCycleException(this.cycle) : super('Plugin ordering cycle: ${cycle.join(' -> ')}');
}

/// {@template jetleaf_plugin_unknown_dependency_exception}
/// Thrown when an extension declares an ordering dependency on an unknown id.
///
/// The order resolver collects every id first, then checks each
/// `resolveRunsAfter()` entry against them. A mistyped or removed id is a build
/// configuration error, so it is reported before any ordering is attempted.
///
/// ### Contract and invariants
/// - [extensionId] is the extension that declared the dependency.
/// - [dependencyId] is the id that is not registered.
/// - [knownIds] is the sorted list of ids that were available.
/// - The message is `Plugin "X" runs after unknown plugin "Y". Known ids: ...`.
///
/// ### See Also
/// - [PluginException]
/// {@endtemplate}
final class PluginUnknownDependencyException extends PluginException {
  /// {@template jetleaf_plugin_unknown_dependency_exception_extension}
  /// The extension declaring the dependency.
  ///
  /// It is the id returned by the extension's `obtainId()`, not the extension
  /// object itself, so the exception stays cheap to log and carry around.
  /// {@endtemplate}
  final String extensionId;

  /// {@template jetleaf_plugin_unknown_dependency_exception_dependency}
  /// The missing dependency id.
  ///
  /// This is one entry of the declaring extension's `resolveRunsAfter()` list
  /// that no registered extension provides.
  /// {@endtemplate}
  final String dependencyId;

  /// {@template jetleaf_plugin_unknown_dependency_exception_known}
  /// Every known extension id.
  ///
  /// The resolver passes a sorted snapshot of the registered ids, so the
  /// message is deterministic and the reader can spot the intended id next to
  /// the misspelled one.
  /// {@endtemplate}
  final List<String> knownIds;

  /// {@template jetleaf_plugin_unknown_dependency_exception_constructor}
  /// Creates an unknown-dependency error.
  ///
  /// ### Parameters
  /// - [extensionId]: the extension that declared the dependency.
  /// - [dependencyId]: the id that could not be found.
  /// - [knownIds]: the ids that were registered.
  ///
  /// ### Behavior
  /// Each field is stored as given and the message is assembled from them.
  /// {@endtemplate}
  PluginUnknownDependencyException({
    required this.extensionId,
    required this.dependencyId,
    required this.knownIds,
  }) : super(
          'Plugin "$extensionId" runs after unknown plugin "$dependencyId". '
          'Known ids: ${knownIds.join(', ')}',
        );
}

/// {@template jetleaf_plugin_duplicate_id_exception}
/// Thrown when two extensions share an id.
///
/// Extension ids identify a unit for ordering, diagnostics and artifact
/// ownership, so the resolver rejects a build where the same id appears more
/// than once instead of silently keeping one of them.
///
/// ### Contract and invariants
/// - [id] is the duplicated value.
/// - The message is `Plugin id "X" is declared more than once`.
///
/// ### See Also
/// - [PluginException]
/// {@endtemplate}
final class PluginDuplicateIdException extends PluginException {
  /// {@template jetleaf_plugin_duplicate_id_exception_id}
  /// The duplicated id.
  ///
  /// It is the shared value of two or more extensions; the exception does not
  /// record which extensions declared it.
  /// {@endtemplate}
  final String id;

  /// {@template jetleaf_plugin_duplicate_id_exception_constructor}
  /// Creates a duplicate-id error for [id].
  ///
  /// ### Parameters
  /// - [id]: the id declared by more than one extension; it is stored and
  ///   quoted in the message.
  /// {@endtemplate}
  PluginDuplicateIdException(this.id) : super('Plugin id "$id" is declared more than once');
}

/// {@template jetleaf_plugin_unsupported_api_version_exception}
/// Thrown when an extension does not support the host's SPI version.
///
/// Before running anything, the host compares each extension's declared
/// `PluginApiVersionRange` with the version it implements. The first extension
/// whose range excludes the host version aborts validation with this
/// exception, so an incompatible plugin fails fast instead of misbehaving
/// later.
///
/// The range is inclusive, so [hostVersion] equal to [minimumVersion] or
/// [maximumVersion] is accepted.
///
/// ### Contract and invariants
/// - [minimumVersion] is less than or equal to [maximumVersion].
/// - [hostVersion] lies outside `[minimumVersion, maximumVersion]`, otherwise
///   the exception would not be thrown.
/// - The message is `Plugin "X" supports SPI versions A..B but the host
///   implements H`.
///
/// ### See Also
/// - [PluginException]
/// {@endtemplate}
final class PluginUnsupportedApiVersionException extends PluginException {
  /// {@template jetleaf_plugin_unsupported_api_version_exception_extension}
  /// The extension id.
  ///
  /// It identifies which plugin was rejected; the extension is not
  /// instantiated further after this exception is thrown.
  /// {@endtemplate}
  final String extensionId;

  /// {@template jetleaf_plugin_unsupported_api_version_exception_host}
  /// The version implemented by the host.
  ///
  /// It is the SPI version the running toolchain advertises, and it is outside
  /// the extension's supported range when this exception exists.
  /// {@endtemplate}
  final int hostVersion;

  /// {@template jetleaf_plugin_unsupported_api_version_exception_minimum}
  /// Lowest version the extension supports.
  ///
  /// It is the inclusive lower bound of the extension's declared range.
  /// {@endtemplate}
  final int minimumVersion;

  /// {@template jetleaf_plugin_unsupported_api_version_exception_maximum}
  /// Highest version the extension supports.
  ///
  /// It is the inclusive upper bound of the extension's declared range, so the
  /// extension accepts versions between [minimumVersion] and this value.
  /// {@endtemplate}
  final int maximumVersion;

  /// {@template jetleaf_plugin_unsupported_api_version_exception_constructor}
  /// Creates an unsupported-version error.
  ///
  /// ### Parameters
  /// - [extensionId]: the rejected extension.
  /// - [hostVersion]: the SPI version the host implements.
  /// - [minimumVersion]: the lowest version the extension supports.
  /// - [maximumVersion]: the highest version the extension supports.
  ///
  /// ### Behavior
  /// All four values are stored as fields and the message is assembled from
  /// them. No validation is performed here; the caller is expected to have
  /// already established that the range excludes the host version.
  /// {@endtemplate}
  PluginUnsupportedApiVersionException({
    required this.extensionId,
    required this.hostVersion,
    required this.minimumVersion,
    required this.maximumVersion,
  }) : super(
          'Plugin "$extensionId" supports SPI versions $minimumVersion..$maximumVersion '
          'but the host implements $hostVersion',
        );
}

/// {@template jetleaf_plugin_missing_exception}
/// Thrown when a configured extension id has no registered factory.
///
/// The catalog maps ids to factories for the built-in extensions. When a
/// command or configuration names an id that is not registered, this exception
/// reports the raw entry and a reason, usually listing the available ids.
///
/// ### Contract and invariants
/// - [reference] is the configured entry exactly as received.
/// - The reason is folded into the message and is not stored as a field.
/// - The message is `Plugin "X" could not be loaded: <reason>`.
///
/// ### See Also
/// - [PluginException]
/// {@endtemplate}
final class PluginMissingException extends PluginException {
  /// {@template jetleaf_plugin_missing_exception_reference}
  /// The raw configured entry.
  ///
  /// It is the id or reference string as the caller supplied it, before any
  /// lookup, so it preserves typos and casing for the error message.
  /// {@endtemplate}
  final String reference;

  /// {@template jetleaf_plugin_missing_exception_constructor}
  /// Creates a missing-plugin error.
  ///
  /// ### Parameters
  /// - [reference]: the entry that could not be resolved; it is stored in
  ///   [reference].
  /// - [reason]: a human-readable explanation, typically including the list of
  ///   available ids. It appears in the message but is not retained.
  ///
  /// ### Example
  /// ```dart
  /// throw PluginMissingException(
  ///   'build-summary',
  ///   'no built-in extension with that id',
  /// );
  /// ```
  /// {@endtemplate}
  PluginMissingException(this.reference, String reason)
      : super('Plugin "$reference" could not be loaded: $reason');
}

/// {@template jetleaf_plugin_execution_exception}
/// Thrown when a non-best-effort extension fails.
///
/// The host runs each extension inside a guard that records a failed run and
/// reports a diagnostic. Extensions that declare themselves best-effort let
/// the build continue; every other failure is rethrown as this exception so
/// the build stops with the failing id attached.
///
/// ### Contract and invariants
/// - [extensionId] is the id of the extension that failed.
/// - The original error is interpolated into the message.
/// - The original error object is not stored as a field.
///
/// ### Notes
/// The constructor accepts a [StackTrace] but does not forward it, so the
/// recorded stack trace is the one captured at construction, not the trace of
/// the original failure.
///
/// ### See Also
/// - [PluginException]
/// {@endtemplate}
final class PluginExecutionException extends PluginException {
  /// {@template jetleaf_plugin_execution_exception_extension}
  /// The extension id.
  ///
  /// It identifies which plugin failed so the host can correlate the exception
  /// with the diagnostics already reported for that run.
  /// {@endtemplate}
  final String extensionId;

  /// {@template jetleaf_plugin_execution_exception_constructor}
  /// Creates an execution error for a failed extension.
  ///
  /// ### Parameters
  /// - [extensionId]: the id of the extension that failed; stored in
  ///   [extensionId].
  /// - [error]: the failure raised by the extension. It is interpolated into
  ///   the message and then discarded.
  /// - [stackTrace]: the trace of the original failure. It is accepted but not
  ///   forwarded to the superclass, so it has no effect on the exception's
  ///   stack trace.
  ///
  /// ### Behavior
  /// The message is `Plugin "X" failed: <error>`.
  /// {@endtemplate}
  PluginExecutionException(this.extensionId, Object error, {StackTrace? stackTrace})
      : super('Plugin "$extensionId" failed: $error');
}
