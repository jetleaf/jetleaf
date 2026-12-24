import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_security/core.dart';

import '../../core/security_context_repository.dart';
import '../../core/null_security_context_repository.dart';
import '../chain/filter_orders.dart';
import '../chain/security_filter.dart';

/// {@template security_context_holder_filter}
/// Loads the `SecurityContext` through the configured repository, binds it to a
/// forked Zone for the request, saves it on completion and clears it in a
/// `finally` block on every path.
///
/// The forked zone gives downstream filters and handlers a stable view of the
/// context for the lifetime of the request, even when work is scheduled
/// asynchronously. The repository decides whether the context is persistent
/// (session-backed) or transient.
///
/// ### Contract and invariants
/// - The filter runs at most once per request. A request attribute marks it as
///   applied, so a forward, error dispatch or nested invocation does not load,
///   rebind or prematurely clear the context.
/// - If a context is already bound when the filter runs, it is reused and left
///   for the outer owner to save and clear.
/// - The context is loaded before the chain runs and saved after it completes.
/// - Saving happens before clearing; clearing happens in a nested `finally`, so
///   a failing save cannot leave a context bound.
/// - With `NullSecurityContextRepository` the context is request-scoped only.
/// - It occupies the `SecurityFilterOrders.SECURITY_CONTEXT_HOLDER` slot so all
///   later filters see an initialized context.
///
/// ### Notes
/// Binding a context requires its value before the chain starts, so the
/// deferred loader is resolved here exactly once. Deferral still avoids work for
/// requests that never reach this filter and for re-dispatches that find the
/// context already bound.
///
/// ### Example
/// ```dart
/// final filter = SecurityContextHolderFilter(
///   contextRepository: HttpSessionSecurityContextRepository(),
/// );
/// ```
/// {@endtemplate}
class SecurityContextHolderFilter extends SecurityFilter {
  /// Request attribute marking that this filter has already run.
  static const String APPLIED_ATTRIBUTE = 'jetleaf.security.securityContextHolder.applied';

  /// Execution priority: before authentication, which reads and writes the
  /// context established here.
  @override
  int get order => SecurityFilterOrders.SECURITY_CONTEXT_HOLDER;

  /// Repository used to load and save the context.
  final SecurityContextRepository contextRepository;

  /// {@macro security_context_holder_filter}
  SecurityContextHolderFilter({SecurityContextRepository? contextRepository})
      : contextRepository = contextRepository ?? const NullSecurityContextRepository();

  /// Binds a loaded context around the downstream chain, then saves and clears
  /// it.
  ///
  /// [request] is passed to the repository to locate a stored context.
  /// [response] is passed to the repository when saving, allowing session
  /// creation where the policy permits it. [chain] is invoked inside
  /// `SecurityContextHolder.runWithContext` so every downstream filter observes
  /// the bound context.
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest].
  /// - [response]: The outgoing [ServerHttpResponse].
  /// - [chain]: The remaining filter chain to delegate to.
  ///
  /// ### Returns
  /// A [Future] that completes after the context has been saved and cleared.
  ///
  /// ### Throws
  /// Propagates load or save errors from [contextRepository] and any error from
  /// downstream filters, after cleanup has run.
  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    if (request.getAttribute(APPLIED_ATTRIBUTE) == true) {
      await chain.next(request, response);
      return;
    }

    if (SecurityContextHolder.hasContext()) {
      // An outer invocation owns the binding; do not reload, resave or clear it.
      await chain.next(request, response);
      return;
    }

    request.setAttribute(APPLIED_ATTRIBUTE, true);

    final deferred = contextRepository.loadDeferredContext(request);
    final SecurityContext context;
    try {
      context = await deferred.get();
    } catch (_) {
      // A failed load did not establish a binding; let an error dispatch retry.
      request.removeAttribute(APPLIED_ATTRIBUTE);
      rethrow;
    }

    await SecurityContextHolder.runWithContext(() async {
      try {
        await chain.next(request, response);
      } finally {
        try {
          // Save the context still bound to the zone: downstream filters may
          // have cleared and re-authenticated it. Saving the current instance
          // (rather than the one loaded before the chain) keeps those updates.
          await contextRepository.saveContext(
            SecurityContextHolder.obtainContext(),
            request,
            response,
          );
        } finally {
          // Detach the bound context without mutating the instance just saved.
          SecurityContextHolder.clearContext();
        }
      }
    }, context);
  }
}
