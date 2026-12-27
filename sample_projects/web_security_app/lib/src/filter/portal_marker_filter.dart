import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_web_security/filter.dart';

/// Writes a fixed marker header, used to prove relative filter placement.
final class PortalMarkerFilter extends SecurityFilter {
  /// Value written to the header.
  final String marker;

  /// Response header that receives [marker].
  final String header;

  /// Per-request invocation count tracked on the request attributes.
  static final String _COUNT_ATTR_PREFIX = 'portal.marker.count.';

  /// Creates a marker filter.
  PortalMarkerFilter(this.marker, this.header);

  @override
  int get order => SecurityFilterOrders.AUTHENTICATION;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final attr = '$_COUNT_ATTR_PREFIX$header';
    final count = ((request.getAttribute(attr) as int?) ?? 0) + 1;
    request.setAttribute(attr, count);
    response.getHeaders().set(header, marker);
    response.getHeaders().set('$header-count', '$count');
    await chain.next(request, response);
  }
}
