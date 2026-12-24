import 'package:jetleaf_web/jetleaf_web.dart';

import '../authentication/authentication_filter_orders.dart';
import './request_cache.dart';
import '../chain/security_filter.dart';

/// Exposes a request saved by the [RequestCache] to the rest of the filter chain.
///
/// After an authentication challenge the user is sent to a login page and then
/// back into the application. The snapshot of the interrupted request is stored
/// in the configured [requestCache]; this filter loads it and publishes it as
/// [RequestCache.SAVED_REQUEST_ATTRIBUTE] so a success handler or the login page
/// can read it without knowing the cache implementation.
///
/// ### Contract and invariants
/// - The filter never terminates the chain: it always calls
///   `chain.next(request, response)`.
/// - When no request is cached, no attribute is written.
/// - The attribute holds a [SavedRequest], not a replaced request. The web
///   request contract has no wrapper hook here, so the original method, URI and
///   body are not replayed; consumers read the snapshot instead. This is the
///   documented limitation compared with frameworks that wrap the request.
/// - It runs at [AuthenticationFilterOrders.REQUEST_CACHE_AWARE], after the
///   authentication mechanisms and before anonymous authentication.
///
/// ### Example
/// ```dart
/// final filter = RequestCacheAwareFilter(cache: HttpSessionRequestCache());
/// await filter.doFilter(request, response, chain);
/// final saved = request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE);
/// ```
///
/// ### See also
/// - [RequestCache]
/// - [SavedRequest]
class RequestCacheAwareFilter extends SecurityFilter {
  /// Cache consulted for the current request.
  final RequestCache requestCache;

  /// {@macro request_cache_aware_filter}
  RequestCacheAwareFilter({RequestCache? requestCache})
      : requestCache = requestCache ?? const NullRequestCache();

  @override
  int get order => AuthenticationFilterOrders.REQUEST_CACHE_AWARE;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    final saved = await requestCache.obtainRequest(request);
    if (saved != null) {
      request.setAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE, saved);
    }
    await chain.next(request, response);
  }
}
