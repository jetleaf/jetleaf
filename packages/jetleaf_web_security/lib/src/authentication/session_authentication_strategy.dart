import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/authentication.dart';

/// {@template session_authentication_strategy}
/// A hook invoked after a successful authentication when the application uses a
/// stateful session policy.
///
/// Implementations can regenerate a session identifier, bind the authenticated
/// principal to a session, or record session metadata. The hook receives both
/// the HTTP request and response so it can read the current session and write
/// any required cookie or header changes.
///
/// ### Contract
/// - [onAuthentication] is called only after credentials have been verified.
/// - It must complete normally for the authentication to be considered fully
///   processed; a thrown error prevents the response from being finalised.
/// - Implementations must be safe to call concurrently for different requests.
/// - Stateless applications can use [NullAuthenticatedSessionStrategy].
///
/// ### Example
/// ```dart
/// final class BindPrincipalToSession implements SessionAuthenticationStrategy {
///   const BindPrincipalToSession();
///
///   @override
///   Future<void> onAuthentication(
///     Authentication authentication,
///     ServerHttpRequest request,
///     ServerHttpResponse response,
///   ) async {
///     request.getSession(true).setAttribute('principal', authentication.obtainName());
///   }
/// }
/// ```
///
/// ### See also
/// - [ChangeSessionIdAuthenticationStrategy]
/// - [NullAuthenticatedSessionStrategy]
/// - [CompositeSessionAuthenticationStrategy]
/// {@endtemplate}
abstract interface class SessionAuthenticationStrategy {
  /// Runs the session policy for [authentication] after it succeeds.
  ///
  /// ### Parameters
  /// - [authentication] — the trusted authentication result.
  /// - [request] — the request that triggered authentication; use it to obtain
  ///   the current session.
  /// - [response] — the response to which session cookies or headers can be
  ///   written.
  ///
  /// ### Returns
  /// A future that completes when the session work is finished.
  ///
  /// ### Throws
  /// Implementations may throw if the session cannot be created or migrated;
  /// callers should treat that as a failed authentication flow.
  Future<void> onAuthentication(Authentication authentication, ServerHttpRequest request, ServerHttpResponse response);
}

/// {@template null_authenticated_session_strategy}
/// A [SessionAuthenticationStrategy] that performs no work.
///
/// Use it for stateless or token-based flows where authentication must not
/// create or modify an HTTP session.
///
/// ### Contract and invariants
/// - [onAuthentication] always completes normally without touching the request
///   or response.
/// - The class is stateless and has a `const` constructor.
///
/// ### Example
/// ```dart
/// const strategy = NullAuthenticatedSessionStrategy();
/// await strategy.onAuthentication(result, request, response);
/// ```
///
/// ### See also
/// - [SessionAuthenticationStrategy]
/// {@endtemplate}
final class NullAuthenticatedSessionStrategy implements SessionAuthenticationStrategy {
  /// {@macro null_authenticated_session_strategy}
  const NullAuthenticatedSessionStrategy();

  @override
  Future<void> onAuthentication(Authentication authentication, ServerHttpRequest request, ServerHttpResponse response) async {
    // Intentionally empty.
  }
}

/// {@template composite_session_authentication_strategy}
/// A [SessionAuthenticationStrategy] that runs a list of delegates in order.
///
/// Each delegate is awaited before the next begins, so strategies that depend
/// on an earlier strategy's session changes observe them reliably.
///
/// ### Contract and invariants
/// - Delegates execute in list order, one at a time.
/// - A thrown error stops the sequence and propagates to the caller.
/// - The delegates list is used as supplied; callers should avoid mutating it
///   while authentication is in progress.
///
/// ### Example
/// ```dart
/// const strategy = CompositeSessionAuthenticationStrategy([
///   ChangeSessionIdAuthenticationStrategy(),
///   BindPrincipalToSession(),
/// ]);
/// await strategy.onAuthentication(result, request, response);
/// ```
///
/// ### See also
/// - [SessionAuthenticationStrategy]
/// {@endtemplate}
final class CompositeSessionAuthenticationStrategy implements SessionAuthenticationStrategy {
  /// Strategies to run, in order.
  final List<SessionAuthenticationStrategy> delegates;

  /// {@macro composite_session_authentication_strategy}
  const CompositeSessionAuthenticationStrategy(this.delegates);

  /// Runs every delegate in order, awaiting each one.
  ///
  /// ### Parameters
  /// - [authentication] — the trusted authentication result passed through to
  ///   each delegate.
  /// - [request] — the current HTTP request.
  /// - [response] — the current HTTP response.
  ///
  /// ### Returns
  /// A future completing after the last delegate finishes.
  ///
  /// ### Throws
  /// Any exception thrown by a delegate; later delegates are then skipped.
  @override
  Future<void> onAuthentication(Authentication authentication, ServerHttpRequest request, ServerHttpResponse response) async {
    for (final strategy in delegates) {
      await strategy.onAuthentication(authentication, request, response);
    }
  }
}

/// {@template register_session_authentication_strategy}
/// A [SessionAuthenticationStrategy] that records the current HTTP session in a
/// [SessionRegistry] after authentication succeeds.
///
/// Recording makes a principal's live sessions visible to concurrency control
/// and forced-logout code. The strategy reads the session that already exists on
/// the request; it never creates one, because session creation belongs to the
/// configured `SessionCreationPolicy` and the context repository.
///
/// ### Contract and invariants
/// - The principal key is [Authentication.obtainName], so the same principal is found
///   again on later requests even when the token object is rebuilt from a
///   repository.
/// - A request without a valid session is ignored: nothing is recorded and no
///   session is created.
/// - Registering an already tracked session id replaces its record, refreshing
///   [SessionInformation.lastRequest].
///
/// ### Example
/// ```dart
/// final strategy = RegisterSessionAuthenticationStrategy(registry);
/// await strategy.onAuthentication(authentication, request, response);
/// ```
///
/// ### See also
/// - [SessionRegistry]
/// - [ConcurrentSessionControlAuthenticationStrategy]
/// {@endtemplate}
final class RegisterSessionAuthenticationStrategy implements SessionAuthenticationStrategy {
  /// Registry receiving the authenticated session.
  final SessionRegistry sessionRegistry;

  /// {@macro register_session_authentication_strategy}
  ///
  /// ### Parameters
  /// - [sessionRegistry]: the registry that records the session.
  const RegisterSessionAuthenticationStrategy(this.sessionRegistry);

  @override
  Future<void> onAuthentication(Authentication authentication, ServerHttpRequest request, ServerHttpResponse response) async {
    final session = request.getSession(false);
    if (session == null || !session.isValid()) return;
    sessionRegistry.registerNewSession(session.getId(), authentication.obtainName());
  }
}

/// {@template concurrent_session_control_authentication_strategy}
/// A [SessionAuthenticationStrategy] that caps how many sessions one principal
/// may keep, expiring the least recently used ones.
///
/// It runs before a new session is registered: when the principal already holds
/// [maximumSessions] sessions, the oldest records are marked expired so the
/// incoming session stays within the limit. Expiry is recorded in the
/// [SessionRegistry]; the corresponding HTTP session is invalidated by the
/// session-management filter the next time it is used.
///
/// ### Contract and invariants
/// - [maximumSessions] less than or equal to zero means unlimited and the
///   strategy does nothing.
/// - The session attached to the current request is never expired by this call,
///   so a re-authentication on an existing session does not log itself out.
/// - Ordering is by [SessionInformation.lastRequest], oldest first; records with
///   equal timestamps keep registry iteration order.
/// - Expired records remain until the registry prunes them, so callers can still
///   observe [SessionInformation.isExpired()].
///
/// ### Example
/// ```dart
/// final strategy = ConcurrentSessionControlAuthenticationStrategy(
///   registry,
///   maximumSessions: 1,
/// );
/// await strategy.onAuthentication(authentication, request, response);
/// ```
///
/// ### See also
/// - [SessionRegistry]
/// - [RegisterSessionAuthenticationStrategy]
/// {@endtemplate}
final class ConcurrentSessionControlAuthenticationStrategy implements SessionAuthenticationStrategy {
  /// Registry consulted and updated by this strategy.
  final SessionRegistry sessionRegistry;

  /// Maximum sessions allowed per principal; zero or less means unlimited.
  final int maximumSessions;

  /// {@macro concurrent_session_control_authentication_strategy}
  ///
  /// ### Parameters
  /// - [sessionRegistry]: the registry that tracks the principal's sessions.
  /// - [maximumSessions]: the cap, defaulting to `-1` (unlimited).
  const ConcurrentSessionControlAuthenticationStrategy(
    this.sessionRegistry, {
    this.maximumSessions = -1,
  });

  @override
  Future<void> onAuthentication(Authentication authentication, ServerHttpRequest request, ServerHttpResponse response) async {
    if (maximumSessions <= 0) return;

    final currentSessionId = request.getSession(false)?.getId();
    final sessions = sessionRegistry
        .obtainAllSessions(authentication.obtainName())
        .where((information) => information.sessionId != currentSessionId)
        .toList()
      ..sort((a, b) => a.lastRequest.compareTo(b.lastRequest));

    // One slot is reserved for the session that is about to be registered.
    var excess = sessions.length - maximumSessions + 1;
    for (final information in sessions) {
      if (excess <= 0) break;
      information.expire();
      excess--;
    }
  }
}