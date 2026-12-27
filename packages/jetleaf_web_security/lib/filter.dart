/// 🛡️ **Jetleaf Security Filters & Filter Chains**
///
/// This library exposes the filter pipeline that enforces web security in
/// Jetleaf. A [FilterChainProxy] selects a [SecurityFilterChain] for each
/// request, and that chain runs its ordered [SecurityFilter]s before handing
/// control to the application. Filters cover cross-origin handling, rate
/// limiting, response headers, CSRF, exception translation, context binding,
/// authentication, anonymous principals and final authorization.
///
/// ---
///
/// ## 📦 Exports Categorization
///
/// ### 🔗 Core contracts & chain assembly
/// - [SecurityFilter] — base type adding an execution order to the web filter contract.
/// - [SecurityFilterChain] — ordered collection of filters guarded by a matcher.
/// - [FilterChainProxy] — web filter that selects and runs the first matching chain.
/// - [SecurityFilterOrders] — canonical order constants for built-in filters.
///
/// ### 🎯 Request matching
/// - [RequestMatcher] — strategy deciding whether a chain governs a request.
/// - [AnyRequestMatcher] — matcher accepting every request.
/// - [PathPatternMatcher] — Ant-style path and optional method matcher.
///
/// ### 🔐 Authentication filters
/// - [AuthenticationFilter] — extracts credentials and authenticates them.
/// - [AuthenticationConverter] — strategy turning a request into a token.
/// - [BearerTokenAuthenticationConverter] — reads `Authorization: Bearer`.
/// - [BasicAuthenticationConverter] — reads `Authorization: Basic`.
/// - [AnonymousAuthenticationFilter] — installs a synthetic principal when none exists.
///
/// ### 🧱 Protection filters
/// - [CorsFilter] — applies cross-origin policy and answers preflight requests.
/// - [RateLimitingFilter] — token-bucket quota enforcement with standard headers.
/// - [RateLimitConfig] — capacity, refill and client-key settings.
/// - [CsrfFilter] — double-submit cookie/header CSRF validation.
/// - [SecurityHeadersFilter] — writes a composed set of response headers.
/// - [SecurityHeadersConfig] — values for the default security headers.
/// - [HeaderWriter] — strategy for writing one header or header group.
/// - [StaticHeaderWriter] — writer for a fixed header value.
/// - [ContentSecurityPolicyHeaderWriter] — CSP writer that injects a per-response nonce.
///
/// ### 🍪 Login, logout and session state
/// - [UsernamePasswordAuthenticationFilter] — processes a posted login form.
/// - [DefaultLoginPageGeneratingFilter] — renders a generated login page.
/// - [LogoutFilter] — terminates a logout request and clears identity state.
/// - [RememberMeAuthenticationFilter] — restores an identity from a cookie.
/// - [RequestCacheAwareFilter] and [RequestCache] — replay an interrupted request.
/// - [BasicAuthenticationFilter] — dedicated `Authorization: Basic` handling.
/// - [AuthenticationSuccessHandler], [AuthenticationFailureHandler] and their
///   URL-based defaults — what happens after a login attempt.
///
/// ### 🧾 CSRF model
/// - [CsrfToken], [CsrfTokenRepository], [CsrfTokenRequestHandler],
///   [CsrfTokenSigner] and the cookie/session repositories.
///
/// ### ⚠️ Name collision with `jetleaf_web`
/// `jetleaf_web` also exports `CsrfToken` and `CsrfTokenRepository` (its own
/// web-layer model). When you import both libraries, hide the web copies so the
/// security types in this barrel win:
///
/// ```dart
/// import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfToken, CsrfTokenRepository;
/// import 'package:jetleaf_web_security/filter.dart';
/// ```
///
/// ### 🧭 Context, errors & decisions
/// - [SecurityContextHolderFilter] — loads, binds, saves and clears the context.
/// - [ExceptionTranslationFilter] — converts security exceptions into 401/403 responses.
/// - [AuthorizationFilter] — final URL-level access gate.
/// - [AuthorizationRule] — matcher plus typed authorization manager pair.
///
/// ---
///
/// ## 🎯 Usage Example
///
/// ```dart
/// import 'package:jetleaf_web_security/filter.dart';
///
/// final chain = SecurityFilterChain(
///   requestMatcher: PathPatternMatcher('/api/**'),
///   filters: [
///     CorsFilter(const CorsConfiguration(allowedOrigins: ['https://app.example.com'])),
///     SecurityContextHolderFilter(),
///     AuthenticationFilter(authenticationManager: manager),
///     AuthorizationFilter(rules: rules),
///   ],
/// );
///
/// final proxy = FilterChainProxy([chain]);
/// ```
library;

export './src/filter/authentication/anonymous_authentication_filter.dart';
export './src/filter/authentication/authentication_filter.dart';
export './src/filter/authentication/authentication_filter_orders.dart';
export './src/filter/authentication/authentication_handlers.dart';
export './src/filter/chain/authorization_filter.dart';
export './src/filter/authentication/basic_authentication_filter.dart';
export './src/filter/http/cors_filter.dart';
export './src/filter/http/csp_header_writer.dart';
export './src/filter/csrf/csrf_filter.dart';
export './src/filter/csrf/csrf_token.dart';
export './src/filter/csrf/csrf_token_repository.dart';
export './src/filter/csrf/csrf_token_request_handler.dart';
export './src/filter/csrf/csrf_token_signer.dart';
export './src/filter/authentication/default_login_page_generating_filter.dart';
export './src/filter/request/exception_translation_filter.dart';
export './src/filter/chain/filter_chain_proxy.dart';
export './src/filter/chain/filter_orders.dart';
export './src/filter/http/header_writer.dart';
export './src/filter/authentication/logout_filter.dart';
export './src/filter/authentication/oauth2_authorization_request_redirect_filter.dart';
export './src/filter/authentication/oauth2_authorization_request_repository.dart';
export './src/filter/authentication/oauth2_authorization_state_store.dart';
export './src/filter/authentication/oauth2_authorized_client_repository.dart';
export './src/filter/authentication/oauth2_filter_orders.dart';
export './src/filter/authentication/oauth2_login_authentication_filter.dart';
export './src/filter/authentication/oauth2_user_authorities_mapper.dart';
export './src/filter/request/rate_limiting_filter.dart';
export './src/filter/authentication/remember_me_authentication_filter.dart';
export './src/filter/request/request_cache.dart';
export './src/filter/request/request_cache_aware_filter.dart';
export './src/filter/authentication/username_password_authentication_filter.dart';
export './src/filter/request/security_context_holder_filter.dart';
export './src/filter/request/security_exception_resolver.dart';
export './src/filter/request/session_management_filter.dart';
export './src/filter/chain/security_filter.dart';
export './src/filter/chain/security_request_firewall.dart';
export './src/filter/chain/security_filter_chain.dart';
export './src/filter/http/security_headers_filter.dart';
export './src/filter/chain/typedefs.dart';