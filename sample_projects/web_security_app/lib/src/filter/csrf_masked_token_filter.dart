import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfToken;

import 'package:jetleaf_web_security/filter.dart';

/// Exposes the masked CSRF token the request handler put on the request.
///
/// The XOR request handler masks the raw token per request and stores the
/// masked value under [CsrfToken.DEFAULT_ATTRIBUTE_NAME]. Echoing it in a
/// response header lets the verification client submit a genuinely masked
/// token instead of only the raw cookie value.
final class CsrfMaskedTokenFilter extends SecurityFilter {
  /// Creates the filter.
  CsrfMaskedTokenFilter();

  @override
  int get order => SecurityFilterOrders.CSRF + 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final token = request.getAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME);
    if (token is CsrfToken) {
      response.getHeaders().set('X-CSRF-MASKED', token.token);
    }
    await chain.next(request, response);
  }
}
