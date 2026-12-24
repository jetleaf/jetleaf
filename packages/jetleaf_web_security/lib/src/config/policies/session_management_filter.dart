import 'package:jetleaf_web/jetleaf_web.dart';

import '../../filter/chain/filter_orders.dart';
import '../../filter/chain/security_filter.dart';

/// {@template session_creation_filter}
/// Materializes an HTTP session for the `always` session-creation policy.
///
/// `HttpSessionSecurityContextRepository` creates a session only when a
/// non-empty context is saved. The `always` policy promises a session on every
/// request instead, so this filter asks the request for one eagerly, before the
/// remaining chain runs. Later filters and handlers then observe an existing
/// session even when the request never authenticates.
///
/// ### Contract and invariants
/// - It only runs when the configured policy is `always`; other policies do not
///   install it.
/// - It occupies the `SecurityFilterOrders.SESSION_MANAGEMENT` slot, after a
///   principal has been established and before authorization.
/// - It never reads or writes session attributes; it only ensures existence.
///
/// ### Example
/// ```dart
/// final chain = (HttpSecurity()
///       ..sessionManagement((session) =>
///           session.sessionCreationPolicy(SessionCreationPolicy.always)))
///     .build();
/// ```
///
/// ### See also
/// - `SessionCreationPolicy`
/// - `HttpSessionSecurityContextRepository`
/// {@endtemplate}
final class SessionCreationFilter extends SecurityFilter {
  /// {@macro session_creation_filter}
  SessionCreationFilter();

  @override
  int get order => SecurityFilterOrders.SESSION_MANAGEMENT;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    request.getSession(true);
    await chain.next(request, response);
  }
}
