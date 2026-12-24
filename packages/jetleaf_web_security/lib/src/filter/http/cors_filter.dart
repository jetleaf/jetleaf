import 'package:jetleaf_web/jetleaf_web.dart';

import '../../config/policies/cors_configuration.dart' as sec;
import '../chain/filter_orders.dart';
import '../chain/security_filter.dart';

/// {@template jetleaf_security_cors_filter}
/// Applies Cross-Origin Resource Sharing (CORS) rules from a
/// `CorsConfiguration` and short-circuits valid cross-origin preflight
/// (`OPTIONS`) requests.
///
/// Requests without an `Origin` header pass through unchanged. A request whose
/// origin is not permitted is rejected with `403 Forbidden` and never reaches
/// the rest of the chain, for both simple and preflight requests: a browser
/// would block the response anyway, so processing it would waste work and could
/// trigger side effects the caller is not allowed to observe. For permitted
/// origins the filter writes the appropriate `Access-Control-*` headers and,
/// for a preflight carrying `Access-Control-Request-Method`, validates the
/// requested method and headers before responding with `204 No Content` or
/// `403 Forbidden`.
///
/// ### Contract and invariants
/// - A wildcard origin never emits `Vary: Origin`; an echoed origin does.
/// - `Vary` is appended to, never replaced, so an earlier cache key survives.
///   Preflight responses also vary on `Access-Control-Request-Method` and
///   `Access-Control-Request-Headers`.
/// - Credentialed responses always carry
///   `Access-Control-Allow-Credentials: true`.
/// - Disallowed origins, preflight methods and preflight headers terminate the
///   request with 403; allowed preflights never reach the downstream handler.
/// - Simple (non-preflight) requests with an allowed origin advance the chain.
/// - It occupies the `SecurityFilterOrders.CORS` slot so cross-origin handling
///   happens before any authentication decision.
///
/// ### Notes
/// - Because it runs at `-100`, before the headers filter (`-80`) and rate
///   limiting (`-95`), an answered preflight receives no security response
///   headers and is not rate limited. That ordering is deliberate: a preflight
///   must not be gated by credentials or charged against a quota, and browsers
///   do not expose most response headers to preflight callers. The ordering is
///   owned by `SecurityFilterOrders`, not by this filter.
///
/// ### See also
/// - `CorsConfiguration`
/// - `SecurityFilterChain`
/// {@endtemplate}
class CorsFilter extends SecurityFilter {
  /// CORS policy configuration.
  final sec.CorsConfiguration configuration;

  /// Execution priority: first in the chain, so preflight and CORS headers are
  /// handled before any other security decision.
  @override
  int get order => SecurityFilterOrders.CORS;

  /// Creates a filter for [configuration].
  ///
  /// The configuration is validated immediately, so an impossible policy such
  /// as a wildcard origin combined with credentials fails here instead of at
  /// request time.
  ///
  /// ### Throws
  /// - `IllegalArgumentException` when [configuration] is invalid; see
  ///   `CorsConfiguration.validate`.
  CorsFilter(this.configuration) {
    configuration.validate();
  }

  /// Applies CORS headers to [response] and conditionally continues the chain.
  ///
  /// [request] supplies the `Origin`, `Access-Control-Request-Method` and
  /// `Access-Control-Request-Headers` headers used for validation. [response]
  /// receives `Access-Control-*` headers and may be terminated with 204 for an
  /// accepted preflight or 403 for a rejected origin, method or header.
  /// [chain] is called with `chain.next(request, response)` only for non-CORS
  /// requests, simple cross-origin requests with an allowed origin, and never
  /// for a rejected request or an answered preflight.
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest].
  /// - [response]: The outgoing [ServerHttpResponse].
  /// - [chain]: The remaining filter chain to delegate to for non-preflight
  ///   requests.
  ///
  /// ### Returns
  /// A [Future] that completes either after the chain finishes or immediately
  /// after a preflight or rejection response is written.
  ///
  /// ### Throws
  /// Propagates errors raised by filters further down the chain.
  ///
  /// ### Example
  /// ```dart
  /// final filter = CorsFilter(
  ///   CorsConfiguration(allowedOrigins: ['https://app.example.com']),
  /// );
  /// await filter.doFilter(request, response, chain);
  /// ```
  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    final origin = request.getHeaders().getFirst('Origin');
    if (origin == null || origin.isEmpty) {
      await chain.next(request, response);
      return;
    }

    final allowedOrigin = configuration.resolveAllowedOrigin(origin);
    if (allowedOrigin == null) {
      await _reject(response);
      return;
    }

    final isPreflight = request.getMethod().toString().toUpperCase() == 'OPTIONS' && request.getHeaders().getFirst('Access-Control-Request-Method') != null;

    final resHeaders = response.getHeaders();
    resHeaders.set('Access-Control-Allow-Origin', allowedOrigin);
    if (allowedOrigin != '*') {
      _appendVary(resHeaders, 'Origin');
    }
    if (isPreflight) {
      _appendVary(resHeaders, 'Access-Control-Request-Method');
      _appendVary(resHeaders, 'Access-Control-Request-Headers');
    }
    if (configuration.allowCredentials) {
      resHeaders.set('Access-Control-Allow-Credentials', 'true');
    }
    if (configuration.exposedHeaders.isNotEmpty) {
      resHeaders.set(
        'Access-Control-Expose-Headers',
        configuration.exposedHeaders.join(', '),
      );
    }

    if (isPreflight) {
      final requestedMethod = request
        .getHeaders()
        .getFirst('Access-Control-Request-Method')
        ?.toUpperCase();
      if (requestedMethod == null || !configuration.allowedMethods.map((m) => m.toUpperCase()).contains(requestedMethod)) {
        await _reject(response);
        return;
      }

      final requestedHeaders = request.getHeaders().getFirst('Access-Control-Request-Headers');
      if (requestedHeaders != null) {
        final allowed = configuration.allowedHeaders
          .map((h) => h.toLowerCase())
          .toSet();
        final requested = requestedHeaders
          .split(',')
          .map((h) => h.trim().toLowerCase())
          .where((h) => h.isNotEmpty);
        if (requested.any((h) => !allowed.contains(h))) {
          await _reject(response);
          return;
        }
      }

      if (configuration.allowedMethods.isNotEmpty) {
        resHeaders.set(
          'Access-Control-Allow-Methods',
          configuration.allowedMethods.join(', '),
        );
      }
      if (configuration.allowedHeaders.isNotEmpty) {
        resHeaders.set(
          'Access-Control-Allow-Headers',
          configuration.allowedHeaders.join(', '),
        );
      }
      if (configuration.maxAgeSeconds != null) {
        resHeaders.set(
          'Access-Control-Max-Age',
          configuration.maxAgeSeconds.toString(),
        );
      }
      response.setStatus(HttpStatus.NO_CONTENT);
      await response.getBody().close();
      return;
    }

    await chain.next(request, response);
  }

  /// Terminates [response] with `403 Forbidden` and an empty closed body.
  static Future<void> _reject(ServerHttpResponse response) async {
    response.setStatus(HttpStatus.FORBIDDEN);
    await response.getBody().close();
  }

  /// Appends [value] to the `Vary` header of [headers] unless it is already
  /// listed.
  ///
  /// Appending preserves cache keys written earlier (for example
  /// `Accept-Encoding`) instead of replacing them, and the membership check
  /// keeps repeated filter passes from duplicating the same token.
  static void _appendVary(HttpHeaders headers, String value) {
    final existing = headers.get('Vary') ?? const <String>[];
    final normalized = value.toLowerCase();
    if (existing.any((token) {
      final trimmed = token.trim().toLowerCase();
      return trimmed == '*' || trimmed == normalized;
    })) {
      return;
    }
    headers.add('Vary', value);
  }
}
