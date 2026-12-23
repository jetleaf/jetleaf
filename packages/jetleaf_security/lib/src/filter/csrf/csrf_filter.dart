import 'dart:convert';

import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfToken, CsrfTokenRepository;

import '../../authorization/entry_point/access_denied_handler.dart';
import '../../config/policies/csrf_configuration.dart';
import '../../core/shared/exceptions.dart';
import '../../crypto/core/password_encoder.dart' show constantTimeEquals;
import './csrf_token.dart';
import './csrf_token_repository.dart';
import './csrf_token_request_handler.dart';
import '../chain/filter_orders.dart';
import '../chain/security_filter.dart';
import '../chain/security_filter_chain.dart' show RequestMatcher;

export './csrf_token.dart';
export './csrf_token_repository.dart';
export './csrf_token_request_handler.dart';
export './csrf_token_signer.dart';

/// {@template jetleaf_security_csrf_filter}
/// Protects state-changing HTTP methods (`POST`, `PUT`, `PATCH`, `DELETE`)
/// against Cross-Site Request Forgery.
///
/// The filter loads the expected token from a [CsrfTokenRepository], and on
/// safe methods issues one when none exists and exposes it to the request. On
/// unsafe methods it resolves the submitted value through a
/// [CsrfTokenRequestHandler] and compares it with the expected token in
/// constant time. Both collaborators are replaceable, so an application can
/// choose cookie double submit or session binding, and masked or plain tokens.
///
/// The default repository is [CookieCsrfTokenRepository] (stateless double
/// submit, the historical behavior) and the default handler is
/// [XorCsrfTokenRequestHandler], which masks the token exposed to views to
/// mitigate BREACH. The cookie itself keeps the raw value so JavaScript clients
/// can echo it.
///
/// ### Contract and invariants
/// - `GET`, `HEAD`, `OPTIONS` and `TRACE` are always safe and never rejected.
/// - Requests matched by [CsrfConfiguration.effectiveIgnoringMatchers] bypass
///   validation entirely.
/// - When protection is disabled the filter is a pure pass-through.
/// - Token values are compared with `constantTimeEquals` to avoid leaking
///   information through timing.
/// - A request is processed at most once: the filter marks it with
///   [CSRF_FILTER_ATTRIBUTE], and a request that already carries a token under
///   [CsrfToken.DEFAULT_ATTRIBUTE_NAME] from another CSRF implementation is
///   left to that implementation.
/// - It occupies the `SecurityFilterOrders.csrf` slot, ahead of authentication
///   and authorization.
///
/// ### Denial model
/// A failed validation is rendered immediately through [accessDeniedHandler]
/// with an [InvalidCsrfTokenException]. The filter runs before
/// `ExceptionTranslationFilter` in the chain order, so throwing would escape
/// translation rather than reach it; the handler is therefore the correct
/// extension point. Configure the same handler on both components to keep the
/// response shape consistent.
///
/// ### Example
/// ```dart
/// final filter = CsrfFilter(
///   configuration: const CsrfConfiguration(),
///   accessDeniedHandler: const JsonAccessDeniedHandler(),
///   tokenRepository: SessionCsrfTokenRepository(),
/// );
/// ```
///
/// ### See Also
/// - [CsrfTokenRepository]
/// - [CsrfTokenRequestHandler]
/// - [CsrfConfiguration]
/// {@endtemplate}
class CsrfFilter extends SecurityFilter {
  /// {@template csrf_filter.safe_methods}
  /// HTTP methods that never require a CSRF token.
  ///
  /// These methods are defined as read-only by the HTTP specification, so a
  /// cross-site request cannot mutate application state through them.
  /// {@endtemplate}
  static const Set<String> _safeMethods = {'GET', 'HEAD', 'OPTIONS', 'TRACE'};

  /// {@template csrf_filter.marker}
  /// Request attribute marking that a CSRF filter already processed the
  /// request.
  ///
  /// It prevents two instances of [CsrfFilter] - for example one from the
  /// security chain and one registered as a web filter - from validating the
  /// same request twice with different token models.
  /// {@endtemplate}
  static const String CSRF_FILTER_ATTRIBUTE = 'jetleaf.security.csrf.filter';

  /// CSRF configuration.
  final CsrfConfiguration configuration;

  /// Handler that renders the denial response. The filter runs before
  /// exception translation, so it handles its own denial.
  final AccessDeniedHandler accessDeniedHandler;

  /// Storage for the expected token.
  final CsrfTokenRepository tokenRepository;

  /// Strategy that exposes and resolves token values.
  final CsrfTokenRequestHandler requestHandler;

  /// Matchers exempt from validation, resolved once from [configuration].
  final List<RequestMatcher> _ignoringMatchers;

  @override
  int get order => SecurityFilterOrders.csrf;

  CsrfFilter._(
    this.configuration,
    this.accessDeniedHandler,
    this.tokenRepository,
    this.requestHandler,
  ) : _ignoringMatchers = configuration.effectiveIgnoringMatchers;

  /// {@template csrf_filter.factory}
  /// Creates a filter, defaulting every collaborator from [configuration].
  ///
  /// ### Parameters
  /// - [configuration]: Policy; a default enabled configuration when omitted.
  /// - [accessDeniedHandler]: Denial renderer; JSON 403 by default.
  /// - [tokenRepository]: Token storage; a [CookieCsrfTokenRepository] built
  ///   from [configuration] by default.
  /// - [requestHandler]: Token presentation; [XorCsrfTokenRequestHandler] by
  ///   default.
  ///
  /// ### Returns
  /// A configured [CsrfFilter].
  /// {@endtemplate}
  factory CsrfFilter({
    CsrfConfiguration? configuration,
    AccessDeniedHandler? accessDeniedHandler,
    CsrfTokenRepository? tokenRepository,
    CsrfTokenRequestHandler? requestHandler,
  }) {
    final config = configuration ?? const CsrfConfiguration();
    return CsrfFilter._(
      config,
      accessDeniedHandler ?? const JsonAccessDeniedHandler(),
      tokenRepository ??
          CookieCsrfTokenRepository(
            cookieName: config.cookieName,
            headerName: config.headerName,
            parameterName: config.parameterName,
            cookiePath: config.cookiePath,
            cookieDomain: config.cookieDomain,
            sameSite: config.cookieSameSite,
            httpOnly: config.cookieHttpOnly,
            secure: config.secure,
            maxAge: config.cookieMaxAge,
          ),
      requestHandler ?? XorCsrfTokenRequestHandler(),
    );
  }

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    if (!configuration.enabled) {
      await chain.next(request, response);
      return;
    }

    if (_ignoringMatchers.any((matcher) => matcher.matches(request))) {
      await chain.next(request, response);
      return;
    }

    if (request.getAttribute(CSRF_FILTER_ATTRIBUTE) != null) {
      await chain.next(request, response);
      return;
    }
    request.setAttribute(CSRF_FILTER_ATTRIBUTE, true);

    if (request.getAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME) != null) {
      await chain.next(request, response);
      return;
    }

    final method = request.getMethod().toString().toUpperCase();
    var token = await tokenRepository.loadToken(request);

    if (_safeMethods.contains(method)) {
      if (token == null) {
        token = tokenRepository.generateToken(request);
        await tokenRepository.saveToken(token, request, response);
      }
      await requestHandler.handle(request, response, token, chain);
      return;
    }

    if (token == null) {
      await _deny(request, response);
      return;
    }

    final submitted = await requestHandler.resolveCsrfTokenValue(request, token);
    if (submitted == null || !constantTimeEquals(utf8.encode(token.token), utf8.encode(submitted))) {
      await _deny(request, response);
      return;
    }

    await chain.next(request, response);
  }

  /// Issues a fresh token, replacing any stored one, and writes it to
  /// [response].
  ///
  /// Call it after a successful authentication so a token obtained before the
  /// login cannot be reused. The authentication filter runs after this filter,
  /// so the integration belongs in the authentication success path.
  ///
  /// ### Parameters
  /// - [request]: The request being processed.
  /// - [response]: The response that may carry the new token.
  ///
  /// ### Returns
  /// The newly stored token, or `null` when the repository does not issue one.
  Future<CsrfToken?> rotateToken(ServerHttpRequest request, ServerHttpResponse response) =>
      tokenRepository.rotateToken(request, response);

  /// Removes the stored token, typically on logout.
  ///
  /// ### Parameters
  /// - [request]: The request being processed.
  /// - [response]: The response that may expire a token cookie.
  Future<void> clearToken(ServerHttpRequest request, ServerHttpResponse response) =>
      tokenRepository.clearToken(request, response);

  /// Renders the denial through [accessDeniedHandler].
  Future<void> _deny(ServerHttpRequest request, ServerHttpResponse response) =>
      accessDeniedHandler.handle(request, response, InvalidCsrfTokenException());
}
