import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'dart:async';

import './authentication.dart';
import './security_context.dart';

/// {@template security_context_holder}
/// Associates a [SecurityContext] with the current asynchronous execution flow
/// using a forked [Zone], so concurrent requests on one isolate never share
/// mutable security state.
///
/// There is deliberately no process-global fallback: [obtainContext] outside a
/// bound zone returns a fresh empty context that refuses mutation. The only way
/// to bind a mutable context is [runWithContext], and [updateContext] refuses to
/// mutate a context that was not bound explicitly.
///
/// ### Zone-safety
/// - Each request should run inside its own [runWithContext] scope.
/// - The binding is restored automatically when the zone exits.
/// - [clearContext] is safe outside a zone, where it becomes a no-op.
///
/// ### Example
/// ```dart
/// SecurityContextHolder.runWithContext(() async {
///   SecurityContextHolder.updateContext(SecurityContext(token));
///   final current = SecurityContextHolder.obtainContext();
///   assert(current.authentication == token);
/// });
/// ```
///
/// ### See also
/// - [SecurityContext] — the value stored in the zone.
/// {@endtemplate}
abstract final class SecurityContextHolder {
  /// Private zone key used to store the context.
  static const Symbol _CONTEXT_KEY = #jetleafSecurityContext;

  /// {@macro security_context_holder}
  const SecurityContextHolder._();

  /// Returns the binding installed in the current [Zone], if any.
  ///
  /// The zone stores a mutable [_SecurityContextBinding] rather than the
  /// [SecurityContext] directly, so [clearContext] can detach the context
  /// without mutating an instance another owner (such as a repository) may
  /// still hold.
  ///
  /// ### Returns
  /// The binding created by [runWithContext], or `null` outside such a scope.
  static _SecurityContextBinding? _currentBinding() {
    final value = Zone.current[_CONTEXT_KEY];
    return value is _SecurityContextBinding ? value : null;
  }

  /// Returns the [SecurityContext] bound to the current [Zone].
  ///
  /// ### Returns
  /// The bound context, or a fresh empty context when called outside a
  /// [runWithContext] scope. The fallback is not installed in the zone, so each
  /// unbound call gets its own instance, and it is read-only: assigning
  /// [SecurityContext.authentication] on it throws [IllegalStateException]
  /// rather than silently discarding the value.
  static SecurityContext obtainContext() {
    final binding = _currentBinding();
    return binding?.context ?? _UnboundSecurityContext();
  }

  /// Whether a security context is bound to the current zone.
  ///
  /// ### Returns
  /// `true` when the current zone was created by [runWithContext]. A context
  /// remains bound after [clearContext]: the binding then holds a fresh empty
  /// context, so later code in the zone can still authenticate.
  static bool hasContext() => _currentBinding() != null;

  /// Executes [fn] in a forked zone bound to a context.
  ///
  /// ### Parameters
  /// - [fn]: the body to execute; asynchronous work it starts inherits the
  ///   binding.
  /// - [context]: the context to bind. When omitted, an already-bound outer
  ///   context is inherited; when no context is bound yet, a fresh empty one is
  ///   used.
  ///
  /// ### Returns
  /// Whatever [fn] returns. The previous zone binding is restored afterwards.
  ///
  /// ### Example
  /// ```dart
  /// await SecurityContextHolder.runWithContext(() => handler(request));
  /// ```
  static R runWithContext<R>(R Function() fn, [SecurityContext? context]) {
    final inherited = context ?? _currentBinding()?.context;
    final bound = inherited ?? SecurityContext();

    return runZoned(fn, zoneValues: {_CONTEXT_KEY: _SecurityContextBinding(bound)});
  }

  /// Replaces the authentication of the currently bound context.
  ///
  /// ### Parameters
  /// - [context]: the context whose authentication is copied into the bound
  ///   instance; other state on the bound context is left untouched.
  ///
  /// ### Throws
  /// [IllegalStateException] when called outside a zone created by
  /// [runWithContext].
  static void updateContext(SecurityContext context) {
    final binding = _currentBinding();
    if (binding == null) {
      throw IllegalStateException('No security context is bound to the current zone');
    }

    binding.context.authentication = context.authentication;
  }

  /// Detaches the context bound to the current zone.
  ///
  /// The binding is repointed at a fresh empty [SecurityContext] instead of
  /// nulling the fields of the current one. The previously bound instance is
  /// deliberately left untouched: a repository may have stored that same
  /// object, and mutating it here would erase the persisted authentication.
  /// Later reads through [obtainContext] see the empty context, so nothing
  /// leaks to work that runs afterwards in this zone, while that work can
  /// still authenticate normally.
  ///
  /// Safe to call outside a zone: it becomes a no-op.
  static void clearContext() {
    final binding = _currentBinding();
    if (binding == null) return;

    binding.context = SecurityContext();
  }

  /// Creates a new empty [SecurityContext].
  ///
  /// ### Returns
  /// A context with no authentication; callers may bind it with
  /// [runWithContext].
  static SecurityContext createEmptyContext() => SecurityContext();
}

/// Mutable zone slot holding the context bound by [SecurityContextHolder.runWithContext].
///
/// Storing a slot instead of the [SecurityContext] itself lets
/// [SecurityContextHolder.clearContext] repoint the binding at a fresh empty
/// context. The old context object is not mutated, so any owner that kept it -
/// a session-backed repository, for example - still reads the authentication
/// that was saved.
final class _SecurityContextBinding {
  /// The context currently visible through this binding.
  SecurityContext context;

  /// Binds [context] as the initial value.
  _SecurityContextBinding(this.context);
}

/// Empty context returned by [SecurityContextHolder.obtainContext] outside a zone.
///
/// Reading [authentication] yields `null`; writing it throws
/// [IllegalStateException] because there is no zone binding that could keep the
/// value for later reads.
final class _UnboundSecurityContext extends SecurityContext {
  @override
  Authentication? get authentication => null;

  @override
  set authentication(Authentication? value) {
    throw IllegalStateException(
      'No security context is bound to the current zone; '
      'use SecurityContextHolder.runWithContext before mutating a context',
    );
  }
}
