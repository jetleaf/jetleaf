import 'package:jetleaf_core/lang.dart' show IllegalArgumentException, Ordered;

import '../authentication/anonymous_authentication_filter.dart';
import '../authentication/authentication_filter.dart';
import '../authentication/basic_authentication_filter.dart';
import '../http/cors_filter.dart';
import './authorization_filter.dart';
import '../csrf/csrf_filter.dart';
import '../authentication/default_login_page_generating_filter.dart';
import '../request/exception_translation_filter.dart';
import '../authentication/logout_filter.dart';
import '../request/rate_limiting_filter.dart';
import '../authentication/remember_me_authentication_filter.dart';
import '../request/request_cache_aware_filter.dart';
import '../request/security_context_holder_filter.dart';
import '../http/security_headers_filter.dart';
import './security_request_firewall.dart';
import '../authentication/username_password_authentication_filter.dart';

/// {@template security_filter_orders}
/// The single canonical order table for filters inside a `SecurityFilterChain`.
///
/// Lower values run earlier. Filters are sorted by these values when a chain is
/// built, so the ordering is independent of the order in which components were
/// configured. The constants leave gaps so custom filters can be inserted with
/// `addFilterBefore` and `addFilterAfter` without colliding with built-in ones.
///
/// ### Contract and invariants
/// - Every built-in filter reads its position from this table rather than
///   declaring an independent literal where possible.
/// - A filter that produces data needed by later filters must have a lower
///   value than its consumers (for example context before authentication).
/// - A filter that translates exceptions must run before the filters that
///   raise them.
/// - Keep this in sync with the design ledger (010).
///
/// ### Two order domains
/// Values in this table order filters *inside* a `SecurityFilterChain`. They
/// are not comparable with the orders of web filters discovered by
/// `FilterManager`, such as `FilterChainProxy` itself. [CHAIN_PROXY] is the one
/// external value and is declared relative to `jetleaf_web`'s CORS and CSRF
/// filters rather than to the internal slots.
///
/// ### Example
/// ```dart
/// const position = SecurityFilterOrders.AUTHENTICATION; // -50
/// final filter = MyFilter(order: position - 1);
/// ```
/// {@endtemplate}
abstract final class SecurityFilterOrders {
  /// {@macro security_filter_orders}
  const SecurityFilterOrders._();

  /// {@template security_filter_orders.request_firewall}
  /// Request-target validation runs before every other filter: an ambiguous
  /// path must be rejected before a matcher, authenticator or authorization
  /// rule can interpret it differently from the router.
  /// {@endtemplate}
  static const int REQUEST_FIREWALL = -110;

  /// Position of `FilterChainProxy` among the web filters discovered by
  /// `FilterManager`.
  ///
  /// This is an *external* order, not an internal chain slot: it never appears
  /// in [BY_TYPE] and is not comparable with the constants below. `jetleaf_web`'s
  /// CORS filter occupies `Ordered.HIGHEST_PRECEDENCE` and its CSRF filter
  /// `Ordered.HIGHEST_PRECEDENCE + 1`, so the proxy is declared immediately
  /// after both. Using the same numeric value as an internal slot (previously
  /// `-50`, the authentication slot) mixed the two domains and made the
  /// relationship accidental.
  static const int CHAIN_PROXY = Ordered.HIGHEST_PRECEDENCE + 2;

  /// Cross-origin handling runs first: a rejected preflight must never be
  /// gated by authentication, and CORS headers must decorate all later
  /// responses.
  static const int CORS = -100;

  /// Rate limiting follows CORS so legitimate preflight traffic is not charged
  /// against a quota, but precedes all credentials work so abusive traffic is
  /// shed before expensive processing.
  static const int RATE_LIMITING = -95;

  /// Security headers are written early so they are present on every response,
  /// including errors produced by filters further down the chain.
  static const int HEADERS = -80;

  /// CSRF validation precedes authentication and authorization so a forged
  /// state-changing request is rejected before credentials are examined.
  static const int CSRF = -70;

  /// Exception translation sits inside the context holder and outside
  /// authentication, anonymous authentication and authorization, whose security
  /// exceptions it converts into 401 and 403 responses.
  ///
  /// It must run after [SECURITY_CONTEXT_HOLDER] so the current authentication is
  /// still bound when a denial is translated, and before [AUTHENTICATION] so
  /// failures raised while authenticating are caught. It runs after CSRF because
  /// that filter renders its own denial.
  static const int EXCEPTION_TRANSLATION = -55;

  /// The per-request security context must be loaded and bound before any
  /// filter reads or writes the current authentication.
  static const int SECURITY_CONTEXT_HOLDER = -60;

  /// Authentication consumes the established context and must therefore run
  /// after it, but before anonymous authentication and authorization so a real
  /// principal takes precedence.
  static const int AUTHENTICATION = -50;

  /// Replays a request saved before an authentication challenge.
  ///
  /// It runs before the login filters so a success handler can read the
  /// restored request in the same pass. It is expressed relative to
  /// [AUTHENTICATION] so the login family stays grouped around one anchor.
  static const int REQUEST_CACHE_AWARE = AUTHENTICATION - 9;

  /// Terminates a matching logout request and clears the identity.
  ///
  /// It runs before any filter that could re-authenticate the request, so a
  /// logout is never undone later in the chain.
  static const int LOGOUT = AUTHENTICATION - 8;

  /// Renders the generated login page for a matching `GET` request.
  static const int LOGIN_PAGE = AUTHENTICATION - 7;

  /// Processes a posted username and password.
  static const int FORM_LOGIN = AUTHENTICATION - 6;

  /// Processes an `Authorization: Basic` header.
  ///
  /// It runs before [AUTHENTICATION] so the dedicated Basic mechanism claims
  /// its credentials before the generic converter filter.
  static const int BASIC = AUTHENTICATION - 4;

  /// Restores an identity from a remember-me cookie.
  ///
  /// It runs after [AUTHENTICATION] but before [ANONYMOUS], so a remembered
  /// identity is preferred over the synthetic principal.
  static const int REMEMBER_ME = AUTHENTICATION + 4;

  /// Anonymous authentication runs only after real authentication has had a
  /// chance to populate the context, and before authorization so a principal
  /// always exists.
  static const int ANONYMOUS = -40;

  /// Reserved slot for session-policy handling: after a principal is
  /// established and before the final authorization decision.
  static const int SESSION_MANAGEMENT = -30;

  /// Authorization is the final gate. It runs once identity and context are
  /// fully established, and sits at zero so custom filters can be placed on
  /// either side with small offsets.
  static const int AUTHORIZATION = 0;

  /// Lookup table used by `addFilterBefore` / `addFilterAfter`.
  ///
  /// Each built-in filter type maps to the constant above that defines its
  /// position. Unknown types are rejected with an [IllegalArgumentException] by the
  /// builder rather than silently receiving an arbitrary order.
  static const Map<Type, int> BY_TYPE = {
    SecurityRequestFirewall: REQUEST_FIREWALL,
    CorsFilter: CORS,
    RateLimitingFilter: RATE_LIMITING,
    SecurityHeadersFilter: HEADERS,
    CsrfFilter: CSRF,
    ExceptionTranslationFilter: EXCEPTION_TRANSLATION,
    SecurityContextHolderFilter: SECURITY_CONTEXT_HOLDER,
    RequestCacheAwareFilter: REQUEST_CACHE_AWARE,
    LogoutFilter: LOGOUT,
    DefaultLoginPageGeneratingFilter: LOGIN_PAGE,
    UsernamePasswordAuthenticationFilter: FORM_LOGIN,
    BasicAuthenticationFilter: BASIC,
    AuthenticationFilter: AUTHENTICATION,
    RememberMeAuthenticationFilter: REMEMBER_ME,
    AnonymousAuthenticationFilter: ANONYMOUS,
    AuthorizationFilter: AUTHORIZATION,
  };
}