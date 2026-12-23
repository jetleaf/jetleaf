import 'package:jetleaf_web/jetleaf_web.dart';

import '../../authorization/entry_point/access_denied_handler.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../core/identity/authentication_trust_resolver.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/security_context_holder.dart';
import '../chain/filter_orders.dart';
import '../chain/security_filter.dart';

/// {@template exception_translation_filter}
/// Catches [AuthenticationException] and [AccessDeniedException] raised by
/// downstream filters and translates them into HTTP responses through an
/// [AuthenticationEntryPoint] or an [AccessDeniedHandler].
///
/// Authentication failures are rendered as 401 responses by
/// [authenticationEntryPoint]; authorization failures are rendered as 403
/// responses by [accessDeniedHandler]. Any other exception is left untouched
/// for outer layers to handle.
///
/// ### Contract and invariants
/// - Authentication exceptions take precedence over access-denied exceptions
///   because they are caught first.
/// - It sits inside the context holder and outside authentication, anonymous
///   authentication and authorization, so their security exceptions are caught
///   while the current authentication is still bound.
/// - An [AccessDeniedException] for a missing, anonymous or remember-me
///   principal is treated as an authentication failure and commences
///   [authenticationEntryPoint], decided through [trustResolver].
/// - A response that is already committed is never rewritten: the exception is
///   rethrown instead.
/// - A successful chain run leaves the response untouched.
/// - `CsrfFilter` handles denial itself and does not rely on this filter.
///
/// ### See also
/// - [AuthenticationEntryPoint]
/// - [AccessDeniedHandler]
/// - [AuthenticationTrustResolver]
/// - `SecurityFilterChain`
/// {@endtemplate}
class ExceptionTranslationFilter extends SecurityFilter {
  /// Entry point invoked on [AuthenticationException] or on an access denial
  /// that is really an authentication failure.
  final AuthenticationEntryPoint authenticationEntryPoint;

  /// Handler invoked on [AccessDeniedException] for a trusted principal.
  final AccessDeniedHandler accessDeniedHandler;

  /// Classifier deciding whether a denied caller is anonymous or remembered.
  final AuthenticationTrustResolver trustResolver;

  /// Execution priority: inside the context holder and outside authentication
  /// and authorization, so their security exceptions can be translated while
  /// the context is still bound.
  @override
  int get order => SecurityFilterOrders.exceptionTranslation;

  /// {@macro exception_translation_filter}
  ///
  /// ### Parameters
  /// - [authenticationEntryPoint]: renders 401 responses.
  /// - [accessDeniedHandler]: renders 403 responses.
  /// - [trustResolver]: classifies the caller on an access denial.
  ExceptionTranslationFilter({
    this.authenticationEntryPoint = const BearerAuthenticationEntryPoint(),
    this.accessDeniedHandler = const JsonAccessDeniedHandler(),
    this.trustResolver = const AuthenticationTrustResolverImpl(),
  });

  /// Delegates to [chain] and translates security exceptions from downstream
  /// filters into HTTP responses.
  ///
  /// [request] and [response] are forwarded to the chain and then to the entry
  /// point or denial handler when an exception occurs. [chain] must be called
  /// with `chain.next(request, response)` inside the guarded block; without it
  /// no downstream security exception can be observed.
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest].
  /// - [response]: The outgoing [ServerHttpResponse] that may be written by a
  ///   translator.
  /// - [chain]: The remaining filter chain to delegate to.
  ///
  /// ### Returns
  /// A [Future] that completes after the chain or a translator finishes.
  ///
  /// ### Throws
  /// Catches [AuthenticationException] and [AccessDeniedException]; all other
  /// errors from the chain propagate unchanged, as does any security exception
  /// when the response is already committed.
  ///
  /// ### Example
  /// ```dart
  /// final filter = ExceptionTranslationFilter();
  /// await filter.doFilter(request, response, chain);
  /// // An AccessDeniedException from authorization becomes a 403 response.
  /// ```
  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    try {
      await chain.next(request, response);
    } on AuthenticationException catch (e) {
      if (_isCommitted(response)) rethrow;
      await authenticationEntryPoint.commence(request, response, e);
    } on AccessDeniedException catch (e) {
      if (_isCommitted(response)) rethrow;

      final authentication = SecurityContextHolder.getContext().authentication;
      final unauthenticated = authentication == null ||
          !authentication.isAuthenticated ||
          trustResolver.isAnonymous(authentication) ||
          trustResolver.isRememberMe(authentication);

      if (unauthenticated) {
        await authenticationEntryPoint.commence(
          request,
          response,
          InsufficientAuthenticationException(e.message, e),
        );
      } else {
        await accessDeniedHandler.handle(request, response, e);
      }
    }
  }

  /// Reports whether [response] has already been committed.
  ///
  /// Test doubles of [ServerHttpResponse] may not implement `isCommitted`;
  /// a `NoSuchMethodError` from such a double means "not committed", matching
  /// the convention used when reading optional request members.
  static bool _isCommitted(ServerHttpResponse response) {
    try {
      return response.isCommitted();
    } on NoSuchMethodError {
      return false;
    }
  }
}
