import 'package:jetleaf_web/jetleaf_web.dart';

import '../../core/identity/security_context_holder.dart';
import './filter_orders.dart';
import './security_filter.dart';
import './security_filter_chain.dart';
import './security_request_firewall.dart';

/// {@template filter_chain_proxy}
/// Single web [Filter] that selects the first matching [SecurityFilterChain]
/// and runs it.
///
/// Register this filter as a pod; `FilterManager` discovers it automatically.
/// Chains are sorted when the proxy is constructed, so the most specific or
/// highest-priority chain is considered first. Sorting is deterministic: by
/// `order` ascending, then chains with an explicit matcher before matcher-less
/// fallback chains, then registration order. A chain without a matcher can
/// therefore never shadow a more specific chain registered later at the same
/// order.
///
/// The proxy validates the raw request target with [SecurityRequestFirewall]
/// *before* any chain matcher runs, so a path that is ambiguous for the router
/// is rejected even when no chain would have matched it.
///
/// ### Contract and invariants
/// - Exactly one matching chain is executed per request; the rest are skipped.
/// - A request with no matching chain is denied (403 Forbidden): the proxy
///   never passes an ungoverned request into the application.
/// - The [SecurityContextHolder] context is cleared in an outer `finally` block,
///   on every path including matcher and firewall failures.
/// - The proxy runs at most once per request; it marks the request as handled
///   so an error or async dispatch does not repeat security processing.
/// - Its [order] is [SecurityFilterOrders.chainProxy], an external web-filter
///   order that is distinct from every internal chain slot.
///
/// ### Example
/// ```dart
/// final proxy = FilterChainProxy([
///   HttpSecurity()
///     ..securityMatcher(PathPatternMatcher('/api/**'))
///     // ... configuration ...
///     ..build(),
/// ]);
/// ```
/// {@endtemplate}
final class FilterChainProxy extends SecurityFilter {
  /// Ordered chains considered in sequence.
  final List<SecurityFilterChain> chains;

  /// Validator applied to the raw request target before chain matching.
  final SecurityRequestFirewall firewall;

  /// Position among the web filters discovered by `FilterManager`.
  @override
  final int order;

  /// {@macro filter_chain_proxy}
  ///
  /// ### Parameters
  /// - [chains]: the candidate chains; they are copied and ordered.
  /// - [order]: external web-filter position; defaults to
  ///   [SecurityFilterOrders.chainProxy].
  /// - [firewall]: request-target validator; a default instance when omitted.
  FilterChainProxy(
    List<SecurityFilterChain> chains, {
    this.order = SecurityFilterOrders.chainProxy,
    SecurityRequestFirewall? firewall,
  })  : chains = List.unmodifiable(_sortedChains(chains)),
        firewall = firewall ?? SecurityRequestFirewall();

  /// Validates the request target, runs the first matching security chain, or
  /// denies the request.
  ///
  /// [request] is first checked by [firewall]. It is then offered to each
  /// chain's matcher in priority order. [response] is handed to the selected
  /// chain, which may write headers or a status. [chain] is invoked with
  /// `chain.next(request, response)` only after the selected chain (or the
  /// denial response) completes; a selected chain is responsible for invoking
  /// the downstream web filter chain itself.
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest].
  /// - [response]: The outgoing [ServerHttpResponse].
  /// - [chain]: The downstream web filter chain.
  ///
  /// ### Returns
  /// A [Future] that completes after the selected chain, the denial response,
  /// or the pass-through finishes.
  ///
  /// ### Throws
  /// Propagates errors from the firewall, a chain matcher or the selected chain
  /// after clearing the security context.
  ///
  /// ### Example
  /// ```dart
  /// await proxy.doFilter(request, response, webFilterChain);
  /// ```
  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    // Once per request: a nested, error or async dispatch must not run the
    // security chain twice. The marker deliberately outlives this call.
    if (request.getAttribute(SecurityFilterChain.HANDLED_ATTRIBUTE) == true) {
      await chain.next(request, response);
      return;
    }
    request.setAttribute(SecurityFilterChain.HANDLED_ATTRIBUTE, true);

    try {
      // Validate before matching: chain matchers must never interpret a target
      // the router could resolve differently.
      if (!await firewall.validate(request, response)) return;

      SecurityFilterChain? selected;
      for (final securityChain in chains) {
        if (securityChain.matches(request)) {
          selected = securityChain;
          break;
        }
      }

      if (selected == null) {
        // Deny closed: an unmatched request is not implicitly trusted.
        response.setStatus(HttpStatus.FORBIDDEN);
        await response.getBody().close();
        return;
      }

      request.setAttribute(SecurityFilterChain.PROXY_ATTRIBUTE, selected);
      try {
        await selected.doFilter(request, response, chain);
      } finally {
        request.removeAttribute(SecurityFilterChain.PROXY_ATTRIBUTE);
      }
    } finally {
      SecurityContextHolder.clearContext();
    }
  }
}

/// Sorts [chains] for deterministic selection.
///
/// The ordering key is, in sequence:
/// 1. [SecurityFilterChain.order] ascending (an explicit order always wins);
/// 2. specific chains before fallback chains, where a fallback is a chain whose
///    matcher is [AnyRequestMatcher];
/// 3. registration order.
///
/// [List.sort] is not stable, so the original index is the explicit final
/// tie-break. Without step 2 a matcher-less chain registered first would shadow
/// every more specific chain that happened to share its order.
///
/// ### Parameters
/// - [chains]: the chains to order; the input list is not modified.
///
/// ### Returns
/// A new list in selection order.
List<SecurityFilterChain> _sortedChains(List<SecurityFilterChain> chains) {
  final indexed = <MapEntry<int, SecurityFilterChain>>[
    for (var index = 0; index < chains.length; index++)
      MapEntry(index, chains[index]),
  ];
  indexed.sort((a, b) {
    final byOrder = a.value.order.compareTo(b.value.order);
    if (byOrder != 0) return byOrder;

    final aFallback = a.value.isFallback;
    final bFallback = b.value.isFallback;
    if (aFallback != bFallback) return aFallback ? 1 : -1;

    return a.key.compareTo(b.key);
  });
  return [for (final entry in indexed) entry.value];
}
