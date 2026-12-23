import 'package:jetleaf_web/jetleaf_web.dart';

import '../../authentication/session/session_registry.dart';
import '../../core/identity/authentication_trust_resolver.dart';
import '../../core/identity/security_context_holder.dart';
import '../chain/filter_orders.dart';
import '../chain/security_filter.dart';

/// {@template session_management_filter}
/// Keeps the [SessionRegistry] in step with the session of an authenticated
/// request.
///
/// The filter runs after authentication mechanisms and before authorization. On
/// every request that carries an authenticated, non-anonymous principal and a
/// valid HTTP session it:
/// - registers the session when the registry has no record for it, covering
///   mechanisms that authenticate without a session strategy;
/// - refreshes [SessionInformation.lastRequest] for a live record so
///   concurrency control can find the oldest session;
/// - invalidates the HTTP session when its record was expired, which is how a
///   session evicted by `ConcurrentSessionControlAuthenticationStrategy` is
///   actually terminated on its next use.
///
/// ### Contract and invariants
/// - Anonymous and unauthenticated requests are ignored.
/// - The filter never creates a session; a request without one passes through
///   unchanged.
/// - It occupies the `SecurityFilterOrders.sessionManagement` slot.
///
/// ### Example
/// ```dart
/// final filter = SessionManagementFilter(sessionRegistry: registry);
/// await filter.doFilter(request, response, chain);
/// ```
///
/// ### See also
/// - [SessionRegistry]
/// - `RegisterSessionAuthenticationStrategy`
/// - `ConcurrentSessionControlAuthenticationStrategy`
/// {@endtemplate}
final class SessionManagementFilter extends SecurityFilter {
  /// Registry synchronised with the request's session.
  final SessionRegistry sessionRegistry;

  /// Classifier that keeps anonymous tokens out of the registry.
  final AuthenticationTrustResolver trustResolver;

  /// {@macro session_management_filter}
  ///
  /// ### Parameters
  /// - [sessionRegistry]: the registry to read and update.
  /// - [trustResolver]: anonymous/remember-me classifier; the default
  ///   implementation when omitted.
  SessionManagementFilter({
    required this.sessionRegistry,
    this.trustResolver = const AuthenticationTrustResolverImpl(),
  });

  @override
  int get order => SecurityFilterOrders.sessionManagement;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final authentication = SecurityContextHolder.getContext().authentication;
    final session = request.getSession(false);

    if (authentication != null &&
        authentication.isAuthenticated &&
        !trustResolver.isAnonymous(authentication) &&
        session != null &&
        session.isValid()) {
      final sessionId = session.getId();
      SessionInformation? tracked;
      for (final information in sessionRegistry.getAllSessions(authentication.name, includeExpired: true)) {
        if (information.sessionId == sessionId) {
          tracked = information;
          break;
        }
      }

      if (tracked == null) {
        sessionRegistry.registerNewSession(sessionId, authentication.name);
      } else if (tracked.isExpired) {
        sessionRegistry.removeSessionInformation(sessionId);
        session.invalidate();
      } else {
        tracked.touch();
      }
    }

    await chain.next(request, response);
  }
}
