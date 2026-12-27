import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_web_security/filter.dart';

/// Sets an application-owned header before the security header writer runs.
///
/// The security header writers never replace a header the application already
/// set, so this filter proves that an application value wins over the
/// framework default (`DENY`) even though the writer runs later.
final class AppHeaderFilter extends SecurityFilter {
  /// Creates the filter.
  AppHeaderFilter();

  @override
  int get order => SecurityFilterOrders.HEADERS - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    response.getHeaders().set('X-Frame-Options', 'SAMEORIGIN');
    response.getHeaders().set('X-App-Owned', 'portal');
    await chain.next(request, response);
  }
}
