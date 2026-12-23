// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

/// {@template jetleaf_tools_reload_hooks_tooling_trigger}
/// Describes where an explicit reload/restart request came from.
///
/// Tooling (the `jl` CLI, the VS Code panel, a future Jetleaf extension, or
/// an external Dart command) sends a request with one of these origins so a
/// registered handler can decide how to react. The trigger is carried on
/// [ReloadRequest] and [RestartRequest] and is the only hint a handler gets
/// about the caller's intent before it inspects [ReloadRequest.changedUris] or
/// [ReloadRequest.entry].
///
/// ### Contract and invariants
/// - A trigger is descriptive only: it never changes how [ReloadHooks]
///   dispatches a request, it is passed through untouched.
/// - Handlers should treat it as advisory. A `fileChange` request can still
///   target a single entry, and a `command` request can target every entry.
///
/// ### See Also
/// - [ReloadRequest]
/// - [RestartRequest]
/// - [ReloadHooks]
/// {@endtemplate}
enum ToolingTrigger {
  /// {@template jetleaf_tools_reload_hooks_tooling_trigger_panel}
  /// A panel action in a developer tool (for example the VS Code side panel).
  ///
  /// Use it when a human pressed a reload/restart control in a UI. The
  /// request usually names a concrete [ReloadRequest.entry] because the panel
  /// acts on the entry the developer is looking at.
  /// {@endtemplate}
  panel,

  /// {@template jetleaf_tools_reload_hooks_tooling_trigger_command}
  /// A developer command such as a future `jl reload` / `jl restart`.
  ///
  /// Use it when the request comes from a terminal invocation. It may target
  /// one entry or, with no entry, every live entry of the project.
  /// {@endtemplate}
  command,

  /// {@template jetleaf_tools_reload_hooks_tooling_trigger_file_change}
  /// An automatic file-system change observed by the manager's watcher.
  ///
  /// Use it when the watcher noticed edited files. The matching URIs are
  /// carried in [ReloadRequest.changedUris] so a handler can decide whether
  /// the change is worth reloading.
  /// {@endtemplate}
  fileChange,

  /// {@template jetleaf_tools_reload_hooks_tooling_trigger_external}
  /// A trigger raised by external Dart tooling or a third-party integration.
  ///
  /// This is the default when a request does not state an origin, so it also
  /// covers programmatic callers that have no more specific classification.
  /// {@endtemplate}
  external,
}

/// {@template jetleaf_tools_reload_hooks_reload_request}
/// A request to reload source in one or more live entry VMs.
///
/// Tooling creates a [ReloadRequest] and hands it to [ReloadHooks.reload],
/// which forwards it to the active [ReloadHandler] (or a fallback). The
/// request is immutable, so the same instance can be logged, inspected and
/// passed to several handlers without defensive copying.
///
/// ### Contract and invariants
/// - A `null` [entry] means "every live entry"; an empty [changedUris] means
///   "reload all", not "nothing changed".
/// - The request carries no VM handle: resolution from [entry] to a live VM
///   is the handler's job.
///
/// ### See Also
/// - [RestartRequest]
/// - [ReloadOutcome]
/// - [ReloadHandler]
/// {@endtemplate}
final class ReloadRequest {
  /// {@template jetleaf_tools_reload_hooks_reload_request_trigger}
  /// Where the request originated.
  ///
  /// Defaults to [ToolingTrigger.external]. Handlers can use it to log the
  /// source of a reload or to apply different policies per origin; it is
  /// never used to route the request.
  /// {@endtemplate}
  final ToolingTrigger trigger;

  /// {@template jetleaf_tools_reload_hooks_reload_request_entry}
  /// Entry key to reload, or `null` for every live entry.
  ///
  /// The key identifies an entry registered with the manager, not a file
  /// path. When it is `null` the handler is expected to reload all running
  /// entries; when it names an unknown entry the handler decides whether
  /// that is an error or a no-op.
  /// {@endtemplate}
  final String? entry;

  /// {@template jetleaf_tools_reload_hooks_reload_request_changed_uris}
  /// Absolute URIs known to have changed, or an empty list for "reload all".
  ///
  /// The watcher fills this list for [ToolingTrigger.fileChange] requests so
  /// a handler can reload only the affected libraries or entries. An empty
  /// list does not mean nothing changed; it means the caller has no URI
  /// information and the handler should assume a full reload.
  /// {@endtemplate}
  final List<String> changedUris;

  /// {@template jetleaf_tools_reload_hooks_reload_request_constructor}
  /// Creates a reload request.
  ///
  /// ### Parameters
  /// - [trigger]: the origin of the request; defaults to
  ///   [ToolingTrigger.external].
  /// - [entry]: the entry key to reload, or `null` for every live entry.
  /// - [changedUris]: absolute URIs known to have changed; defaults to an
  ///   empty list, which means "reload all".
  ///
  /// ### Returns
  /// An immutable request ready to be passed to [ReloadHooks.reload].
  /// {@endtemplate}
  const ReloadRequest({
    this.trigger = ToolingTrigger.external,
    this.entry,
    this.changedUris = const [],
  });
}

/// {@template jetleaf_tools_reload_hooks_restart_request}
/// A request to restart one or more live entry VMs.
///
/// A restart tears the entry down and starts it again, so unlike a reload it
/// cannot reuse the running isolate. Tooling creates a [RestartRequest] and
/// hands it to [ReloadHooks.restart], which forwards it to the active
/// [RestartHandler] (or a fallback).
///
/// ### Contract and invariants
/// - A `null` [entry] means "every live entry".
/// - The request is immutable and carries no VM handle; the handler resolves
///   [entry] to the live entries.
///
/// ### See Also
/// - [ReloadRequest]
/// - [RestartHandler]
/// - [ReloadOutcome]
/// {@endtemplate}
final class RestartRequest {
  /// {@template jetleaf_tools_reload_hooks_restart_request_trigger}
  /// Where the request originated.
  ///
  /// Defaults to [ToolingTrigger.external]. It is informational: handlers can
  /// log it or vary their policy, but [ReloadHooks] does not route on it.
  /// {@endtemplate}
  final ToolingTrigger trigger;

  /// {@template jetleaf_tools_reload_hooks_restart_request_entry}
  /// Entry key to restart, or `null` for every live entry.
  ///
  /// The key identifies an entry registered with the manager. A restart
  /// request has no changed-URI list because restarting is all-or-nothing per
  /// entry.
  /// {@endtemplate}
  final String? entry;

  /// {@template jetleaf_tools_reload_hooks_restart_request_constructor}
  /// Creates a restart request.
  ///
  /// ### Parameters
  /// - [trigger]: the origin of the request; defaults to
  ///   [ToolingTrigger.external].
  /// - [entry]: the entry key to restart, or `null` for every live entry.
  ///
  /// ### Returns
  /// An immutable request ready to be passed to [ReloadHooks.restart].
  /// {@endtemplate}
  const RestartRequest({
    this.trigger = ToolingTrigger.external,
    this.entry,
  });
}

/// {@template jetleaf_tools_reload_hooks_reload_outcome}
/// Result of handling a reload or restart request.
///
/// A [ReloadHandler] or [RestartHandler] returns this value so the caller
/// knows whether the request succeeded, which entries were touched and what
/// human-readable detail to surface. It is a plain immutable value object; it
/// never carries the exception itself.
///
/// ### Contract and invariants
/// - [ok] is the single success flag; a handler that could not act must set
///   it to `false` and should fill [message].
/// - [entries] lists only entries that were actually reloaded or restarted,
///   so it can be shorter than the entries the request targeted.
///
/// ### See Also
/// - [ReloadRequest]
/// - [RestartRequest]
/// - [ReloadHandler]
/// {@endtemplate}
final class ReloadOutcome {
  /// {@template jetleaf_tools_reload_hooks_reload_outcome_ok}
  /// Whether the request was handled successfully.
  ///
  /// `true` means the handler completed the reload/restart for the entries it
  /// decided to act on. It does not imply every requested entry was touched;
  /// compare [entries] for that.
  /// {@endtemplate}
  final bool ok;

  /// {@template jetleaf_tools_reload_hooks_reload_outcome_entries}
  /// Entry identities that were actually reloaded/restarted.
  ///
  /// The list is empty for a no-op or a failure, and can be a subset of the
  /// requested entries when some were skipped.
  /// {@endtemplate}
  final List<String> entries;

  /// {@template jetleaf_tools_reload_hooks_reload_outcome_message}
  /// Optional human-readable detail surfaced to the caller.
  ///
  /// Typically a failure reason, but a successful handler may also use it to
  /// report what it did. `null` when there is nothing to add.
  /// {@endtemplate}
  final String? message;

  /// {@template jetleaf_tools_reload_hooks_reload_outcome_constructor}
  /// Creates an outcome.
  ///
  /// ### Parameters
  /// - [ok]: whether the request was handled successfully; required.
  /// - [entries]: the entries actually reloaded/restarted; defaults to empty.
  /// - [message]: optional human-readable detail; defaults to `null`.
  ///
  /// ### Returns
  /// An immutable outcome value.
  /// {@endtemplate}
  const ReloadOutcome({
    required this.ok,
    this.entries = const [],
    this.message,
  });

  /// {@template jetleaf_tools_reload_hooks_reload_outcome_none}
  /// A successful no-op outcome.
  ///
  /// Use it when the request was accepted but nothing needed to be done, for
  /// example when no live entry matched. It is `ok: true` with no entries and
  /// no message.
  /// {@endtemplate}
  static const ReloadOutcome none = ReloadOutcome(ok: true);

  /// {@template jetleaf_tools_reload_hooks_reload_outcome_failure}
  /// A failed outcome carrying [message].
  ///
  /// ### Parameters
  /// - [message]: the failure reason to surface to the caller.
  ///
  /// ### Returns
  /// A [ReloadOutcome] with `ok: false`, no entries and the given message.
  /// {@endtemplate}
  static ReloadOutcome failure(String message) =>
      ReloadOutcome(ok: false, message: message);
}

/// {@template jetleaf_tools_reload_hooks_reload_handler}
/// Decides what happens when tooling requests a reload.
///
/// A handler receives the immutable [ReloadRequest] and returns a
/// [ReloadOutcome] describing whether it succeeded, which entries it touched
/// and an optional message. Handlers are registered process-wide through
/// [ReloadHooks.onReload]; the built-in VM behaviour is used as the fallback
/// when none is registered.
///
/// ### Contract and invariants
/// - The handler must not throw for an ordinary failure; return
///   [ReloadOutcome.failure] instead so the caller gets a structured result.
/// - It must complete the returned future even when it decides to do nothing.
///
/// ### See Also
/// - [ReloadRequest]
/// - [ReloadOutcome]
/// - [RestartHandler]
/// {@endtemplate}
typedef ReloadHandler = Future<ReloadOutcome> Function(ReloadRequest request);

/// {@template jetleaf_tools_reload_hooks_restart_handler}
/// Decides what happens when tooling requests a restart.
///
/// A handler receives the immutable [RestartRequest] and returns a
/// [ReloadOutcome]. It is registered process-wide through
/// [ReloadHooks.onRestart], with the built-in VM behaviour as the fallback
/// when none is registered.
///
/// ### Contract and invariants
/// - A restart is destructive for the target entry; the handler owns the
///   policy for refusing it (for example while work is in flight) and should
///   report refusal as [ReloadOutcome.failure].
/// - It must not throw for an ordinary failure.
///
/// ### See Also
/// - [RestartRequest]
/// - [ReloadOutcome]
/// - [ReloadHandler]
/// {@endtemplate}
typedef RestartHandler = Future<ReloadOutcome> Function(RestartRequest request);

/// {@template jetleaf_tools_reload_hooks}
/// Central hook point for reload and restart requests raised by tooling.
///
/// The manager calls [reload] / [restart] for every explicit trigger. By
/// default the built-in VM behaviour (registered by `JetleafVM`) runs. Any
/// library can replace a handler with [onReload] / [onRestart] to "key into"
/// the request and decide what happens, for example to reload a subset of
/// entries, delegate to a remote worker, or refuse a restart while a
/// transaction is in flight.
///
/// Handlers are process-wide by design: a single manager serves every entry
/// of a project, and the decision is a tooling concern rather than an
/// application-pod concern. Application-level hooks live in
/// `HotReloadCoordinator` inside the target isolate.
///
/// ### Contract and invariants
/// - At most one reload handler and one restart handler are registered at a
///   time; registering a new one replaces the previous one.
/// - A `null` handler restores the built-in fallback passed to [reload] or
///   [restart].
/// - The class cannot be instantiated; all state is static.
///
/// ### Behavior
/// [reload] and [restart] never queue: they invoke the registered handler (or
/// the fallback) immediately and return its future.
///
/// ### Example
/// ```dart
/// ReloadHooks.onReload((request) async {
///   // custom policy: reload only the requested entry
///   return ReloadOutcome.none;
/// });
///
/// final outcome = await ReloadHooks.reload(
///   const ReloadRequest(entry: 'main'),
///   fallback: builtInReload,
/// );
/// ```
///
/// ### See Also
/// - [ReloadHandler]
/// - [RestartHandler]
/// - [ReloadRequest]
/// - [RestartRequest]
/// - [ReloadOutcome]
/// {@endtemplate}
final class ReloadHooks {
  /// {@template jetleaf_tools_reload_hooks_constructor}
  /// Prevents instantiation of [ReloadHooks].
  ///
  /// The class only holds static state, so every member is reached through
  /// the type itself. The private constructor exists solely to make
  /// `ReloadHooks()` a compile-time error.
  /// {@endtemplate}
  ReloadHooks._();

  /// {@template jetleaf_tools_reload_hooks_reload_handler_field}
  /// The currently registered reload handler, or `null` for the fallback.
  ///
  /// Read and written only through [onReload], [reload] and [reset]. It is
  /// static because one handler serves every live entry of the process.
  /// {@endtemplate}
  static ReloadHandler? _reloadHandler;
  /// {@template jetleaf_tools_reload_hooks_restart_handler_field}
  /// The currently registered restart handler, or `null` for the fallback.
  ///
  /// Read and written only through [onRestart], [restart] and [reset]. It is
  /// static because one handler serves every live entry of the process.
  /// {@endtemplate}
  static RestartHandler? _restartHandler;

  /// {@template jetleaf_tools_reload_hooks_on_reload}
  /// Registers the handler used for reload requests.
  ///
  /// Pass `null` to restore the built-in fallback.
  ///
  /// ### Parameters
  /// - [handler]: the new reload handler, or `null` to clear it.
  ///
  /// ### Behavior
  /// Replaces any previously registered handler. The handler applies to
  /// every subsequent [reload] call in the process.
  ///
  /// ### See Also
  /// - [ReloadHandler]
  /// - [reset]
  /// {@endtemplate}
  static void onReload(ReloadHandler? handler) => _reloadHandler = handler;

  /// {@template jetleaf_tools_reload_hooks_on_restart}
  /// Registers the handler used for restart requests.
  ///
  /// Pass `null` to restore the built-in fallback.
  ///
  /// ### Parameters
  /// - [handler]: the new restart handler, or `null` to clear it.
  ///
  /// ### Behavior
  /// Replaces any previously registered handler. The handler applies to
  /// every subsequent [restart] call in the process.
  ///
  /// ### See Also
  /// - [RestartHandler]
  /// - [reset]
  /// {@endtemplate}
  static void onRestart(RestartHandler? handler) => _restartHandler = handler;

  /// {@template jetleaf_tools_reload_hooks_reload}
  /// Dispatches [request] to the registered reload handler, or [fallback]
  /// when none is registered.
  ///
  /// ### Parameters
  /// - [request]: the reload request to handle.
  /// - [fallback]: the built-in handler to use when [onReload] has not
  ///   registered one; it is required so the caller always states what the
  ///   default behaviour is.
  ///
  /// ### Returns
  /// The future produced by whichever handler was selected. Its outcome is
  /// never inspected or rewritten here.
  ///
  /// ### See Also
  /// - [onReload]
  /// - [ReloadHandler]
  /// {@endtemplate}
  static Future<ReloadOutcome> reload(
    ReloadRequest request, {
    required ReloadHandler fallback,
  }) =>
      (_reloadHandler ?? fallback)(request);

  /// {@template jetleaf_tools_reload_hooks_restart}
  /// Dispatches [request] to the registered restart handler, or [fallback]
  /// when none is registered.
  ///
  /// ### Parameters
  /// - [request]: the restart request to handle.
  /// - [fallback]: the built-in handler to use when [onRestart] has not
  ///   registered one; it is required so the caller always states what the
  ///   default behaviour is.
  ///
  /// ### Returns
  /// The future produced by whichever handler was selected. Its outcome is
  /// never inspected or rewritten here.
  ///
  /// ### See Also
  /// - [onRestart]
  /// - [RestartHandler]
  /// {@endtemplate}
  static Future<ReloadOutcome> restart(
    RestartRequest request, {
    required RestartHandler fallback,
  }) =>
      (_restartHandler ?? fallback)(request);

  /// {@template jetleaf_tools_reload_hooks_reset}
  /// Clears registered handlers. Intended for tests and host shutdown.
  ///
  /// ### Behavior
  /// The next [reload] or [restart] call uses its fallback until a handler is
  /// registered again. It clears both handlers at once, so a test can start
  /// from a known state.
  ///
  /// ### See Also
  /// - [onReload]
  /// - [onRestart]
  /// {@endtemplate}
  static void reset() {
    _reloadHandler = null;
    _restartHandler = null;
  }
}