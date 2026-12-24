import 'package:jetleaf_web/jetleaf_web.dart';

import './filter_orders.dart';
import './security_filter.dart';

/// {@template security_request_firewall}
/// Rejects ambiguous request targets before any matcher or router sees them.
///
/// Path matchers and downstream routers may normalise encoded or relative path
/// segments differently, allowing a request to bypass a security rule while
/// still reaching a protected handler. This filter applies the conservative
/// rule: reject rather than interpret.
///
/// ### Contract and invariants
/// - Only the request path is validated. The query string is data, not routing:
///   a query value such as `?redirect=%2e` must not turn into a 400.
/// - The path is rejected when it contains `//`, `.`/`..` segments, `;`, a raw
///   backslash, control characters, a malformed percent escape, or an encoded
///   form of any of these: `%2e`, `%2f`, `%5c`, `%3b`, `%00`, encoded control
///   bytes, and `%25` (which could hide a second encoding layer).
/// - A rejected request is answered with `400 Bad Request`, the body is closed,
///   and the chain is not called.
/// - It runs before every other security filter.
/// - `FilterChainProxy` calls [validate] before chain matching, so an unmatched
///   path is validated too, not only a path that reaches a chain.
/// {@endtemplate}
final class SecurityRequestFirewall extends SecurityFilter {
  /// {@template security_request_firewall.encoded_deny_list}
  /// Lower-case percent-encoded sequences that are always ambiguous.
  ///
  /// `%25` is included because it encodes `%`: any double encoding contains it,
  /// so rejecting it closes the whole class instead of chasing each payload.
  /// {@endtemplate}
  static const List<String> _ENCODED_DENY_LIST = ['%2e', '%2f', '%5c', '%3b', '%00', '%25'];

  /// Matches one `%XX` escape and captures its two hexadecimal digits.
  static final RegExp _PERCENT_ESCAPE = RegExp(r'%([0-9a-fA-F]{2})');

  /// {@macro security_request_firewall}
  SecurityRequestFirewall();

  @override
  int get order => SecurityFilterOrders.REQUEST_FIREWALL;

  /// Validates [request]'s path and writes a `400` response when it is unsafe.
  ///
  /// This is the reusable half of [doFilter]: callers such as
  /// `FilterChainProxy` can validate a request before running any matcher. The
  /// request is not modified.
  ///
  /// ### Parameters
  /// - [request]: the incoming request; only its path is inspected.
  /// - [response]: the response written when the path is rejected.
  ///
  /// ### Returns
  /// `true` when the path is safe and processing may continue; `false` after a
  /// `400` response has been written and closed.
  ///
  /// ### Example
  /// ```dart
  /// if (!await firewall.validate(request, response)) return;
  /// ```
  Future<bool> validate(ServerHttpRequest request, ServerHttpResponse response) async {
    if (_isUnsafePath(request.getRequestURI().path)) {
      response.setStatus(HttpStatus.BAD_REQUEST);
      await response.getBody().close();
      return false;
    }
    return true;
  }

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    if (!await validate(request, response)) return;
    await chain.next(request, response);
  }

  /// Decides whether [path] is ambiguous for routing.
  ///
  /// ### Parameters
  /// - [path]: the raw path component of the request URI.
  ///
  /// ### Returns
  /// `true` when the path must be rejected.
  static bool _isUnsafePath(String path) {
    if (path.isEmpty) return false;

    if (path.contains('\\') || path.contains(';') || path.contains('//')) {
      return true;
    }
    for (final rune in path.runes) {
      if (rune < 0x20 || rune == 0x7f) return true;
    }
    for (final segment in path.split('/')) {
      if (segment == '.' || segment == '..') return true;
    }

    final lowered = path.toLowerCase();
    for (final token in _ENCODED_DENY_LIST) {
      if (lowered.contains(token)) return true;
    }

    // Inspect every escape: malformed ones are ambiguous, and encoded control
    // bytes must be rejected even when they are not in the deny list.
    var index = 0;
    while ((index = path.indexOf('%', index)) != -1) {
      final match = _PERCENT_ESCAPE.matchAsPrefix(path, index);
      if (match == null) return true;
      final byte = int.tryParse(match.group(1)!, radix: 16);
      if (byte == null || byte < 0x20 || byte == 0x7f) return true;
      index = match.end;
    }

    return false;
  }
}
