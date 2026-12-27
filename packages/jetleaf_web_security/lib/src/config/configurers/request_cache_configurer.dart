import '../../filter/request/request_cache.dart';
import '../../filter/request/request_cache_aware_filter.dart';
import './authentication_configurer_orders.dart';
import '../core/security_configurer.dart';
import '../core/security_filter_chain_builder.dart';
import '../core/shared_objects.dart';

/// Configures request caching for the chain.
///
/// The configurer contributes a [RequestCacheAwareFilter] and publishes its
/// [RequestCache] through [SharedObjects], where entry points and success
/// handlers read it. A saved request lets a login flow return the user to the
/// page that triggered the challenge.
///
/// ### Contract and invariants
/// - Request caching is enabled by default with an [HttpSessionRequestCache].
/// - A cache already present in [SharedObjects] wins over the configurer's own
///   value, so an application can supply one without touching the DSL.
/// - [NullRequestCache] disables storage while keeping the filter inert.
///
/// ### Example
/// ```dart
/// HttpSecurity()..requestCache((cache) => cache.requestCache(NullRequestCache()));
/// ```
///
/// ### See also
/// - [RequestCache]
/// - [RequestCacheAwareFilter]
/// - [HttpSessionRequestCache]
class RequestCacheConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  bool _enabled = true;
  RequestCache _requestCache = const HttpSessionRequestCache();

  @override
  int obtainOrder() => AuthenticationConfigurerOrders.REQUEST_CACHE;

  @override
  void init(SharedObjects sharedObjects) {
    _requestCache = sharedObjects.get<RequestCache>() ?? _requestCache;
    sharedObjects.put<RequestCache>(_requestCache);
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    if (!_enabled) return;
    object.contributeFilter(RequestCacheAwareFilter, () => RequestCacheAwareFilter(requestCache: _requestCache));
  }

  /// Disables the request-cache filter.
  void disable() {
    _enabled = false;
  }

  /// Replaces the request cache.
  ///
  /// ### Parameters
  /// - [requestCache]: the cache used by the filter and published to entry
  ///   points.
  void requestCache(RequestCache requestCache) {
    _requestCache = requestCache;
  }
}
