import 'package:jetleaf_core/lang.dart' show IllegalArgumentException, IllegalStateException;
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import './typedefs.dart';
import '../../authorization/entry_point/access_denied_handler.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../filter/authentication/authentication_filter.dart';
import '../../filter/chain/authorization_filter.dart';
import '../../filter/csrf/csrf_token_repository.dart';
import '../../filter/csrf/csrf_token_request_handler.dart';
import '../../filter/http/header_writer.dart';
import '../../filter/request/rate_limiting_filter.dart';
import '../../filter/chain/security_filter.dart';
import '../../filter/chain/security_filter_chain.dart';
import '../../filter/http/security_headers_filter.dart';
import '../policies/cors_configuration.dart';
import '../policies/csrf_configuration.dart';
import '../configurers/anonymous_configurer.dart';
import '../configurers/form_login_configurer.dart';
import '../configurers/http_basic_configurer.dart';
import '../configurers/logout_configurer.dart';
import '../configurers/oauth2_login_configurer.dart';
import './object_post_processor.dart';
import '../configurers/remember_me_configurer.dart';
import '../configurers/request_cache_configurer.dart';
import './security_configurer.dart';
import './security_filter_chain_builder.dart';
import '../policies/session_creation_policy.dart';
import './shared_objects.dart';
import '../../authorization/request/request_authorization_context.dart';

/// {@template authorize_http_requests_configurer}
/// Fluent registry that maps request patterns to typed authorization managers.
///
/// Each call to [requestMatchers], [requestMatcher] or [anyRequest] returns an
/// [AuthorizedUrl] whose terminal method records one or more
/// [AuthorizationRule]s. Rules accumulate in call order and are later consumed
/// by [AuthorizationFilter], which applies first-match-wins semantics.
///
/// ### Contract and invariants
/// - Patterns are Ant-style and are compiled into [PathPatternMatcher]
///   instances at registration time.
/// - Multiple patterns registered in one call produce one rule per pattern.
/// - The accumulated rule list is unmodifiable when exposed through [obtainRules].
///
/// ### Example
/// ```dart
/// auth.requestMatchers(['/api/public/**']).permitAll();
/// auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
/// auth.anyRequest().authenticated();
/// ```
/// {@endtemplate}
class AuthorizeHttpRequestsConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  /// {@template authorize_http_requests_configurer.rules}
  /// Ordered rules accumulated by the fluent calls on this configurer.
  /// {@endtemplate}
  final List<AuthorizationRule> _rules = [];

  @override
  int obtainOrder() => SecurityConfigurerOrders.AUTHORIZE_REQUESTS;

  @override
  void configure(SecurityFilterChainBuilder object) {
    for (final rule in _rules) {
      object.addAuthorizationRule(rule);
    }
  }

  /// Registers rules for one or more Ant-style [patterns].
  ///
  /// ### Parameters
  /// - [patterns]: Path patterns to match; one rule is created per pattern.
  /// - [method]: Optional HTTP method restricting the match; null matches any
  ///   method.
  ///
  /// ### Returns
  /// An [AuthorizedUrl] used to choose the terminal authorization policy.
  ///
  /// ### Example
  /// ```dart
  /// configurer.requestMatchers(['/api/**', '/health'], method: 'GET').permitAll();
  /// ```
  AuthorizedUrl requestMatchers(List<String> patterns, {String? method}) => AuthorizedUrl(
    patterns.map((p) => PathPatternMatcher(p, method: method)).toList(),
    _rules,
    this,
  );

  /// Registers rules for a single Ant-style [pattern].
  ///
  /// ### Parameters
  /// - [pattern]: The Ant-style path pattern to match.
  /// - [method]: Optional HTTP method restricting the match.
  ///
  /// ### Returns
  /// An [AuthorizedUrl] used to choose the terminal authorization policy.
  AuthorizedUrl requestMatcher(String pattern, {String? method}) => AuthorizedUrl([PathPatternMatcher(pattern, method: method)], _rules, this);

  /// Registers a fallback rule matching any remaining request.
  ///
  /// ### Returns
  /// An [AuthorizedUrl] for the catch-all matcher.
  ///
  /// ### Example
  /// ```dart
  /// configurer.anyRequest().authenticated();
  /// ```
  AuthorizedUrl anyRequest() => AuthorizedUrl([const AnyRequestMatcher()], _rules, this);

  /// Returns the accumulated ordered [AuthorizationRule] list.
  ///
  /// ### Returns
  /// An unmodifiable view of the registered rules, in declaration order.
  List<AuthorizationRule> obtainRules() => List.unmodifiable(_rules);
}

/// {@template authorized_url}
/// Fluent terminal builder specifying the required authorization policy for
/// matched request patterns.
///
/// Every terminal method appends a rule for each stored matcher and returns the
/// owning [AuthorizeHttpRequestsConfigurer] so calls can be chained in the
/// lambda DSL without re-declaring the matcher.
///
/// ### Contract
/// - A terminal method may be called once per [AuthorizedUrl] in typical use;
///   calling it more than once appends additional rules.
/// - `hasRole` prefixes the supplied name with `ROLE_`; `hasAuthority` uses the
///   value verbatim.
/// - [access] parses its expression once, at configuration time.
///
/// ### Example
/// ```dart
/// auth.requestMatcher('/admin/**').hasAnyRole(['ADMIN', 'STAFF']);
/// auth.anyRequest().denyAll();
/// ```
/// {@endtemplate}
class AuthorizedUrl {
  /// {@template authorized_url.matchers}
  /// Matchers selected by the preceding registry call.
  /// {@endtemplate}
  final List<RequestMatcher> _matchers;

  /// {@template authorized_url.rules}
  /// Shared list into which terminal methods append their rules.
  /// {@endtemplate}
  final List<AuthorizationRule> _rules;

  /// {@template authorized_url.configurer}
  /// Registry returned by every terminal method.
  /// {@endtemplate}
  final AuthorizeHttpRequestsConfigurer _configurer;

  /// {@macro authorized_url}
  AuthorizedUrl(this._matchers, this._rules, this._configurer);

  /// {@template authorized_url.add}
  /// Appends a rule for every stored matcher using [manager].
  ///
  /// ### Parameters
  /// - [manager]: The typed manager that will decide access.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  /// {@endtemplate}
  AuthorizeHttpRequestsConfigurer _add(AuthorizationManager<RequestAuthorizationContext> manager) {
    for (final matcher in _matchers) {
      _rules.add(AuthorizationRule(matcher: matcher, manager: manager));
    }
    return _configurer;
  }

  /// Allows all requests, including unauthenticated ones.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  AuthorizeHttpRequestsConfigurer permitAll() => _add(const PermitAllAuthorizationManager());

  /// Denies all requests.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  AuthorizeHttpRequestsConfigurer denyAll() => _add(const DenyAllAuthorizationManager());

  /// Requires an authenticated, non-anonymous principal.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  AuthorizeHttpRequestsConfigurer authenticated() => _add(AuthenticatedAuthorizationManager<RequestAuthorizationContext>.authenticated());

  /// Requires the principal to hold [role], automatically prefixed with
  /// `ROLE_`.
  ///
  /// ### Parameters
  /// - [role]: Role name without the `ROLE_` prefix.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  AuthorizeHttpRequestsConfigurer hasRole(String role) => _add(AuthorityAuthorizationManager.hasRole(role));

  /// Requires the principal to hold at least one of [roles].
  ///
  /// ### Parameters
  /// - [roles]: Role names without the `ROLE_` prefix.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  AuthorizeHttpRequestsConfigurer hasAnyRole(List<String> roles) => _add(
    AuthorizationManagers.anyOf([
      for (final role in roles) ...[
        AuthorityAuthorizationManager<RequestAuthorizationContext>.hasRole(role)
      ],
    ]),
  );

  /// Requires the principal to hold [authority].
  ///
  /// ### Parameters
  /// - [authority]: The exact authority string to require.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  AuthorizeHttpRequestsConfigurer hasAuthority(String authority) => _add(AuthorityAuthorizationManager<RequestAuthorizationContext>(authority));

  /// Requires the principal to hold at least one of [authorities].
  ///
  /// ### Parameters
  /// - [authorities]: Exact authority strings; any one suffices.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  AuthorizeHttpRequestsConfigurer hasAnyAuthority(List<String> authorities) => _add(
    AuthorizationManagers.anyOf([
      for (final authority in authorities) ...[
        AuthorityAuthorizationManager<RequestAuthorizationContext>(authority)
      ],
    ]),
  );

  /// Evaluates a custom expression, parsed once at configuration time.
  ///
  /// ### Parameters
  /// - [expression]: The authorization expression to evaluate per request.
  ///
  /// ### Returns
  /// The owning [AuthorizeHttpRequestsConfigurer].
  AuthorizeHttpRequestsConfigurer access(String expression) => _add(ExpressionAuthorizationManager<RequestAuthorizationContext>(expression));
}

/// {@template csrf_configurer}
/// Fluent configurer for CSRF settings inside `HttpSecurity.csrf`.
///
/// Values are collected on the configurer and converted into an immutable
/// [CsrfConfiguration] by [build] when the callback completes.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..csrf((c) {
///     c.disable();
///     c.ignoringRequestMatchers(['/webhooks/']);
///   });
/// ```
/// {@endtemplate}
class CsrfConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  /// {@template csrf_configurer.enabled}
  /// Whether CSRF protection should remain active.
  /// {@endtemplate}
  bool _enabled = true;

  /// {@template csrf_configurer.cookie_name}
  /// Name of the cookie carrying the CSRF token.
  /// {@endtemplate}
  String _cookieName = 'XSRF-TOKEN';

  /// {@template csrf_configurer.header_name}
  /// Name of the request header echoing the CSRF token.
  /// {@endtemplate}
  String _headerName = 'X-XSRF-TOKEN';

  /// {@template csrf_configurer.parameter_name}
  /// Form or query parameter accepted as a token fallback.
  /// {@endtemplate}
  String _parameterName = '_csrf';

  /// {@template csrf_configurer.ignoring_paths}
  /// Path prefixes exempt from CSRF validation.
  /// {@endtemplate}
  final List<String> _ignoringPaths = [];

  /// {@template csrf_configurer.ignoring_matchers}
  /// Arbitrary request matchers exempt from CSRF validation.
  /// {@endtemplate}
  final List<RequestMatcher> _ignoringMatchers = [];

  /// {@template csrf_configurer.secure}
  /// Whether the token cookie always carries `Secure`.
  /// {@endtemplate}
  bool _secure = false;

  /// {@template csrf_configurer.cookie_path}
  /// `Path` attribute of the token cookie.
  /// {@endtemplate}
  String _cookiePath = '/';

  /// {@template csrf_configurer.cookie_domain}
  /// `Domain` attribute of the token cookie, or null for host-only.
  /// {@endtemplate}
  String? _cookieDomain;

  /// {@template csrf_configurer.cookie_same_site}
  /// `SameSite` attribute of the token cookie.
  /// {@endtemplate}
  String? _cookieSameSite = 'Lax';

  /// {@template csrf_configurer.cookie_http_only}
  /// Whether the token cookie is `HttpOnly`.
  /// {@endtemplate}
  bool _cookieHttpOnly = false;

  /// {@template csrf_configurer.cookie_max_age}
  /// `Max-Age` of the token cookie; negative means a session cookie.
  /// {@endtemplate}
  Duration _cookieMaxAge = const Duration(seconds: -1);

  /// {@template csrf_configurer.token_repository}
  /// Explicit token storage, or null to derive it from the configuration.
  /// {@endtemplate}
  CsrfTokenRepository? _tokenRepository;

  /// {@template csrf_configurer.request_handler}
  /// Explicit token presentation strategy, or null for the masked default.
  /// {@endtemplate}
  CsrfTokenRequestHandler? _requestHandler;

  /// Disables CSRF protection (recommended for stateless APIs).
  ///
  /// ### Returns
  /// Nothing; the receiver is mutated in place.
  void disable() {
    _enabled = false;
  }

  /// Configures the CSRF cookie name.
  ///
  /// ### Parameters
  /// - [name]: Name of the cookie that stores the token.
  ///
  /// ### Returns
  /// Nothing; the receiver is mutated in place.
  void cookieName(String name) {
    _cookieName = name;
  }

  /// Configures the CSRF header name.
  ///
  /// ### Parameters
  /// - [name]: Name of the request header that must carry the token.
  ///
  /// ### Returns
  /// Nothing; the receiver is mutated in place.
  void headerName(String name) {
    _headerName = name;
  }

  /// Sets the form or query parameter accepted as a token fallback.
  ///
  /// ### Parameters
  /// - [name]: the parameter name; defaults to `_csrf`.
  void parameterName(String name) {
    _parameterName = name;
  }

  /// Forces the `Secure` attribute on the token cookie.
  ///
  /// ### Parameters
  /// - [secure]: `true` to always emit `Secure`; the default derives it from
  ///   the request scheme.
  void secure(bool secure) {
    _secure = secure;
  }

  /// Sets the token cookie `Path`.
  ///
  /// ### Parameters
  /// - [path]: the cookie path; defaults to `/`.
  void cookiePath(String path) {
    _cookiePath = path;
  }

  /// Sets the token cookie `Domain`.
  ///
  /// ### Parameters
  /// - [domain]: the cookie domain, or `null` for a host-only cookie.
  void cookieDomain(String? domain) {
    _cookieDomain = domain;
  }

  /// Sets the token cookie `SameSite` attribute.
  ///
  /// ### Parameters
  /// - [sameSite]: `Strict`, `Lax`, `None`, or `null` to omit it.
  void cookieSameSite(String? sameSite) {
    _cookieSameSite = sameSite;
  }

  /// Controls the token cookie `HttpOnly` attribute.
  ///
  /// ### Parameters
  /// - [httpOnly]: `true` to hide the cookie from scripts; the default is
  ///   `false` so a double-submit client can read it.
  void cookieHttpOnly(bool httpOnly) {
    _cookieHttpOnly = httpOnly;
  }

  /// Sets the token cookie `Max-Age`.
  ///
  /// ### Parameters
  /// - [maxAge]: the lifetime; a negative duration makes it a session cookie.
  void cookieMaxAge(Duration maxAge) {
    _cookieMaxAge = maxAge;
  }

  /// Exempts requests from CSRF validation.
  ///
  /// Entries may be [RequestMatcher] instances or, for backward compatibility,
  /// [String] path prefixes. A string is matched segment-aware against the
  /// request path: `/api/webhook` covers the exact path and its subtree but not
  /// `/api/webhook_secret`.
  ///
  /// ### Parameters
  /// - [matchers]: matchers and/or legacy path-prefix strings to exempt.
  ///
  /// ### Returns
  /// Nothing; the receiver is mutated in place.
  void ignoringRequestMatchers(List<Object> matchers) {
    for (final matcher in matchers) {
      if (matcher is RequestMatcher) {
        _ignoringMatchers.add(matcher);
      } else if (matcher is String) {
        _ignoringPaths.add(matcher);
      }
    }
  }

  /// Uses an explicit token repository.
  ///
  /// ### Parameters
  /// - [repository]: storage for the expected token; it replaces the
  ///   configuration-derived cookie repository.
  void tokenRepository(CsrfTokenRepository repository) {
    _tokenRepository = repository;
  }

  /// Uses an explicit token presentation strategy.
  ///
  /// ### Parameters
  /// - [handler]: resolves submitted tokens and exposes expected ones.
  void requestHandler(CsrfTokenRequestHandler handler) {
    _requestHandler = handler;
  }

  @override
  int obtainOrder() => SecurityConfigurerOrders.CSRF;

  @override
  void configure(SecurityFilterChainBuilder object) {
    object.csrf(
      build(),
      tokenRepository: _tokenRepository,
      requestHandler: _requestHandler,
    );
  }

  /// Builds the [CsrfConfiguration].
  ///
  /// ### Returns
  /// An immutable configuration snapshot of the current settings.
  CsrfConfiguration build() => CsrfConfiguration(
    enabled: _enabled,
    cookieName: _cookieName,
    headerName: _headerName,
    parameterName: _parameterName,
    ignoringRequestPaths: List.unmodifiable(_ignoringPaths),
    ignoringRequestMatchers: List.unmodifiable(_ignoringMatchers),
    secure: _secure,
    cookiePath: _cookiePath,
    cookieDomain: _cookieDomain,
    cookieSameSite: _cookieSameSite,
    cookieHttpOnly: _cookieHttpOnly,
    cookieMaxAge: _cookieMaxAge,
  );
}

/// {@template cors_configurer}
/// Fluent configurer for CORS settings inside `HttpSecurity.cors`.
///
/// It accepts a complete [CorsConfiguration] rather than individual fields, so
/// callers can reuse a policy object across chains.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..cors((c) => c.configuration(const CorsConfiguration(
///         allowedOrigins: ['https://app.example.com'],
///       )));
/// ```
/// {@endtemplate}
class CorsConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  /// {@template cors_configurer.configuration}
  /// Currently selected CORS policy.
  /// {@endtemplate}
  CorsConfiguration _configuration = const CorsConfiguration();

  /// Whether CORS support is part of the chain.
  bool _enabled = false;

  @override
  int obtainOrder() => SecurityConfigurerOrders.CORS;

  @override
  void configure(SecurityFilterChainBuilder object) {
    if (_enabled) object.cors(_configuration);
  }

  /// Enables CORS for the chain, keeping the current policy.
  ///
  /// Called by `HttpSecurity.cors` before the callback runs, so the callback
  /// only needs to change the policy when the default is not wanted.
  void enable() {
    _enabled = true;
  }

  /// Replaces the [CorsConfiguration].
  ///
  /// ### Parameters
  /// - [config]: The policy to use for this chain.
  ///
  /// ### Returns
  /// Nothing; the receiver is mutated in place.
  void configuration(CorsConfiguration config) {
    _configuration = config;
  }

  /// Sets the exact allowed origins, replacing the current list.
  ///
  /// ### Parameters
  /// - [origins]: origins to allow; `*` allows every origin but cannot be
  ///   combined with credentials.
  void allowedOrigins(List<String> origins) {
    _configuration = _copy(allowedOrigins: origins);
  }

  /// Sets the shell-style allowed origin patterns.
  ///
  /// ### Parameters
  /// - [patterns]: patterns such as `https://*.example.com`; matched in
  ///   addition to the exact origins.
  void allowedOriginPatterns(List<String> patterns) {
    _configuration = _copy(allowedOriginPatterns: patterns);
  }

  /// Replaces the strategy deciding whether an origin is allowed.
  ///
  /// ### Parameters
  /// - [matcher]: the origin matcher consulted for every `Origin` header.
  void originMatcher(CorsOriginMatcher matcher) {
    _configuration = _copy(originMatcher: matcher);
  }

  /// Allows or forbids credentialed requests.
  ///
  /// ### Parameters
  /// - [allow]: `true` to support cookies and authorization headers; the
  ///   policy must then list origins explicitly.
  void allowCredentials(bool allow) {
    _configuration = _copy(allowCredentials: allow);
  }

  /// Sets the response headers exposed to browser clients.
  ///
  /// ### Parameters
  /// - [headers]: header names to expose; an empty list emits none.
  void exposedHeaders(List<String> headers) {
    _configuration = _copy(exposedHeaders: headers);
  }

  /// Sets the preflight cache duration.
  ///
  /// ### Parameters
  /// - [seconds]: `Access-Control-Max-Age` in seconds; `null` keeps the
  ///   current value.
  void maxAgeSeconds(int? seconds) {
    _configuration = _copy(maxAgeSeconds: seconds);
  }

  /// Rebuilds the immutable policy with one field replaced.
  CorsConfiguration _copy({
    List<String>? allowedOrigins,
    List<String>? allowedOriginPatterns,
    List<String>? allowedMethods,
    List<String>? allowedHeaders,
    List<String>? exposedHeaders,
    bool? allowCredentials,
    int? maxAgeSeconds,
    CorsOriginMatcher? originMatcher,
  }) => CorsConfiguration(
    allowedOrigins: allowedOrigins ?? _configuration.allowedOrigins,
    allowedOriginPatterns: allowedOriginPatterns ?? _configuration.allowedOriginPatterns,
    allowedMethods: allowedMethods ?? _configuration.allowedMethods,
    allowedHeaders: allowedHeaders ?? _configuration.allowedHeaders,
    exposedHeaders: exposedHeaders ?? _configuration.exposedHeaders,
    allowCredentials: allowCredentials ?? _configuration.allowCredentials,
    maxAgeSeconds: maxAgeSeconds ?? _configuration.maxAgeSeconds,
    originMatcher: originMatcher ?? _configuration.originMatcher,
  );

  /// Builds the [CorsConfiguration].
  ///
  /// ### Returns
  /// The currently selected configuration.
  CorsConfiguration build() => _configuration;
}

/// {@template exception_handling_configurer}
/// Fluent configurer for authentication and authorization error handling inside
/// [HttpSecurity].
///
/// Values set here are passed to `ExceptionTranslationFilter`, which converts
/// security exceptions into HTTP responses.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..exceptionHandling((exceptions) {
///     exceptions.authenticationEntryPoint(const BearerAuthenticationEntryPoint());
///     exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
///   });
/// ```
/// {@endtemplate}
class ExceptionHandlingConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  /// {@template exception_handling_configurer.entry_point}
  /// Entry point used for unauthenticated requests; null keeps the default.
  /// {@endtemplate}
  AuthenticationEntryPoint? _entryPoint;

  /// {@template exception_handling_configurer.access_denied_handler}
  /// Handler used for denied requests; null keeps the default.
  /// {@endtemplate}
  AccessDeniedHandler? _accessDeniedHandler;

  @override
  int obtainOrder() => SecurityConfigurerOrders.EXCEPTION_HANDLING;

  @override
  void configure(SecurityFilterChainBuilder object) {
    object.exceptionHandling(
      entryPoint: _entryPoint,
      accessDeniedHandler: _accessDeniedHandler,
    );
  }

  /// Sets the [AuthenticationEntryPoint].
  ///
  /// ### Parameters
  /// - [entryPoint]: The component that renders 401 responses.
  ///
  /// ### Returns
  /// Nothing; the receiver is mutated in place.
  void authenticationEntryPoint(AuthenticationEntryPoint entryPoint) {
    _entryPoint = entryPoint;
  }

  /// Sets the [AccessDeniedHandler].
  ///
  /// ### Parameters
  /// - [handler]: The component that renders 403 responses.
  ///
  /// ### Returns
  /// Nothing; the receiver is mutated in place.
  void accessDeniedHandler(AccessDeniedHandler handler) {
    _accessDeniedHandler = handler;
  }
}

/// {@template headers_configurer}
/// Fluent configurer for response security headers inside [HttpSecurity].
///
/// Headers are enabled with their defaults. Passing `null` to [configuration]
/// removes the headers filter from the chain.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..headers(const SecurityHeadersConfig(contentSecurityPolicy: "default-src 'self'"));
/// ```
/// {@endtemplate}
class HeadersConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  /// {@template headers_configurer.configuration}
  /// Header values to apply, or null to omit the headers filter.
  /// {@endtemplate}
  SecurityHeadersConfig? _configuration = const SecurityHeadersConfig();

  /// {@template headers_configurer.writers}
  /// Additional writers that replace the configuration-derived defaults when
  /// non-empty.
  /// {@endtemplate}
  final List<HeaderWriter> _writers = [];

  @override
  int obtainOrder() => SecurityConfigurerOrders.HEADERS;

  @override
  void configure(SecurityFilterChainBuilder object) {
    object.headers(_configuration, _writers.isEmpty ? null : List.unmodifiable(_writers));
  }

  /// Replaces the header configuration.
  ///
  /// ### Parameters
  /// - [config]: Header values, or `null` to disable the headers filter.
  void configuration(SecurityHeadersConfig? config) {
    _configuration = config;
  }

  /// Appends a writer.
  ///
  /// Once at least one writer is added, the writers replace the default list
  /// derived from the configuration, so include the defaults you still want
  /// (for example `SecurityHeadersFilter`'s own defaults) explicitly.
  ///
  /// ### Parameters
  /// - [writer]: the writer to append.
  void headerWriter(HeaderWriter writer) {
    _writers.add(writer);
  }

  /// Appends several writers.
  ///
  /// ### Parameters
  /// - [writers]: the writers to append, in order.
  void writers(List<HeaderWriter> writers) {
    _writers.addAll(writers);
  }
}

/// {@template rate_limit_configurer}
/// Fluent configurer for token-bucket rate limiting inside [HttpSecurity].
///
/// Rate limiting is disabled until [configuration] is called.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..rateLimit(const RateLimitConfig(capacity: 100, refillTokens: 100));
/// ```
/// {@endtemplate}
class RateLimitConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  /// {@template rate_limit_configurer.configuration}
  /// Rate limiting settings, or null when the feature is disabled.
  /// {@endtemplate}
  RateLimitConfig? _configuration;

  @override
  int obtainOrder() => SecurityConfigurerOrders.RATE_LIMIT;

  @override
  void configure(SecurityFilterChainBuilder object) {
    final configuration = _configuration;
    if (configuration != null) object.rateLimit(configuration);
  }

  /// Enables rate limiting with [config].
  ///
  /// ### Parameters
  /// - [config]: Bucket capacity, refill and key settings.
  void configuration(RateLimitConfig config) {
    _configuration = config;
  }
}

/// {@template authentication_manager_configurer}
/// Fluent configurer for the [AuthenticationManager] and its credential
/// converters inside [HttpSecurity].
///
/// When no manager is set explicitly, the chain uses an
/// [AuthenticationManager] published as a shared object, if one exists. Without
/// either, no authentication filter is installed.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..authenticationManager(manager, converters: [BearerTokenAuthenticationConverter()]);
/// ```
/// {@endtemplate}
class AuthenticationManagerConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  /// {@template authentication_manager_configurer.manager}
  /// Manager set through the DSL, or null to fall back to a shared manager.
  /// {@endtemplate}
  AuthenticationManager? _manager;

  /// {@template authentication_manager_configurer.converters}
  /// Optional converter override.
  /// {@endtemplate}
  List<AuthenticationConverter>? _converters;

  @override
  int obtainOrder() => SecurityConfigurerOrders.AUTHENTICATION_MANAGER;

  @override
  void configure(SecurityFilterChainBuilder object) {
    final manager = _manager;
    if (manager != null) {
      object.authenticationManager(manager, converters: _converters);
    }
  }

  /// Sets the manager and optional converters.
  ///
  /// ### Parameters
  /// - [manager]: The credential verifier.
  /// - [converters]: Credential extractors; null keeps the chain defaults.
  void manager(AuthenticationManager manager, {List<AuthenticationConverter>? converters}) {
    _manager = manager;
    _converters = converters;
  }
}

/// {@template oauth2_resource_server_configurer}
/// Fluent configurer for OAuth2 resource-server bearer authentication inside
/// [HttpSecurity].
///
/// A resource server accepts an `Authorization: Bearer` credential and verifies
/// it before trusting any claim. Two verification families are supported and can
/// be combined:
/// - **JWT** through a [JwtTokenProvider], an [OAuth2ResourceServer] or a
///   [JwtDecoder]; the token is self-contained and verified locally.
/// - **Opaque tokens** through an [OpaqueTokenIntrospector]; the token carries
///   no claims, so the authorization server is asked about every request.
///
/// When both families are configured the authentication filter picks the
/// opaque converter for tokens that do not look like a compact JWT and the JWT
/// converter otherwise, and both providers are registered in one
/// [ProviderManager].
///
/// ### Contract and invariants
/// - At least one verification family must be configured, otherwise the
///   configurer contributes nothing.
/// - A JWT provider is used as-is when supplied; otherwise the decoder-backed
///   [OAuth2ResourceServer] is built.
/// - The scope authority prefix applies to both the JWT and the opaque provider.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..oauth2ResourceServer((rs) {
///     rs.jwkSetUri(
///       Uri.parse('https://issuer.example.com/jwks'),
///       issuer: 'https://issuer.example.com',
///     );
///     rs.opaqueToken(introspector);
///   });
/// ```
///
/// ### See also
/// - [OAuth2ResourceServer]
/// - [OpaqueTokenAuthenticationProvider]
/// - [JwtTokenProvider]
/// {@endtemplate}
class OAuth2ResourceServerConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  JwtTokenProvider? _jwtTokenProvider;
  OAuth2ResourceServer? _resourceServer;
  OpaqueTokenIntrospector? _introspector;
  String _scopeAuthorityPrefix = 'SCOPE_';

  @override
  int obtainOrder() => SecurityConfigurerOrders.OAUTH2_RESOURCE_SERVER;

  @override
  void configure(SecurityFilterChainBuilder object) {
    final hasJwt = _jwtTokenProvider != null || _resourceServer != null;
    final introspector = _introspector;
    if (!hasJwt && introspector == null) return;

    final providers = <AuthenticationProvider>[
      ?_jwtTokenProvider,
      ?_resourceServer,
      if (introspector != null)
        OpaqueTokenAuthenticationProvider(
          introspector: introspector,
          scopeAuthorityPrefix: _scopeAuthorityPrefix,
        ),
    ];

    final converters = <AuthenticationConverter>[
      if (introspector != null) const OpaqueTokenAuthenticationConverter(),
      if (hasJwt) const BearerTokenAuthenticationConverter(),
    ];

    object.authenticationManager(
      ProviderManager(providers),
      converters: converters,
    );
  }

  /// Verifies bearer JWTs with [provider].
  ///
  /// ### Parameters
  /// - [provider]: an encoder/decoder-backed JWT service.
  void jwtTokenProvider(JwtTokenProvider provider) {
    _jwtTokenProvider = provider;
  }

  /// Verifies bearer JWTs through a resource server.
  ///
  /// ### Parameters
  /// - [server]: a resource server, usually built with
  ///   [OAuth2ResourceServer.withJwkSetUri].
  void resourceServer(OAuth2ResourceServer server) {
    _resourceServer = server;
  }

  /// Verifies bearer JWTs with [decoder] against its configured claim policy.
  ///
  /// ### Parameters
  /// - [decoder]: the decoder performing signature and claim validation.
  void jwtDecoder(JwtDecoder decoder) {
    _resourceServer = OAuth2ResourceServer(jwtDecoder: decoder);
  }

  /// Verifies bearer JWTs against a remote JWKS endpoint.
  ///
  /// ### Parameters
  /// - [jwksUri]: the authorization server's JWKS document URL.
  /// - [issuer]: exact issuer to require, or `null`.
  /// - [audience]: required audience, or `null`.
  void jwkSetUri(Uri jwksUri, {String? issuer, String? audience}) {
    _resourceServer = OAuth2ResourceServer.withJwkSetUri(
      jwksUri,
      expectedIssuer: issuer,
      expectedAudience: audience,
    );
  }

  /// Verifies opaque bearer tokens through [introspector].
  ///
  /// ### Parameters
  /// - [introspector]: asks the authorization server about each token.
  void opaqueToken(OpaqueTokenIntrospector introspector) {
    _introspector = introspector;
  }

  /// Sets the prefix applied to scope-derived authorities for both families.
  ///
  /// ### Parameters
  /// - [prefix]: the prefix; defaults to `SCOPE_`.
  void scopeAuthorityPrefix(String prefix) {
    _scopeAuthorityPrefix = prefix;
  }
}

/// Pending maximum-session values set through
/// [SessionManagementConfigurerDsl.maximumSessions].
///
/// `SessionManagementConfigurer` lives in the policy library, which this library
/// must not modify, so the value is parked here and applied by
/// [HttpSecurity.sessionManagement] right after the callback returns.
final Expando<int> _maximumSessionsOverrides = Expando<int>('maximumSessions');

/// Adds session-concurrency settings to [SessionManagementConfigurer].
///
/// The DSL callback receives the configurer, not the chain builder, so these
/// settings are collected on the configurer and applied by
/// [HttpSecurity.sessionManagement] when the callback returns.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..sessionManagement((session) {
///     session.maximumSessions(1);
///   });
/// ```
extension SessionManagementConfigurerDsl on SessionManagementConfigurer {
  /// Caps the number of concurrent sessions per principal.
  ///
  /// A value less than or equal to zero means unlimited. When the cap is
  /// reached, the oldest session is expired and terminated on its next request.
  ///
  /// ### Parameters
  /// - [maximumSessions]: the per-principal cap.
  void maximumSessions(int maximumSessions) {
    _maximumSessionsOverrides[this] = maximumSessions;
  }
}

/// {@template http_security}
/// Fluent lambda DSL for configuring web security and constructing a
/// [SecurityFilterChain].
///
/// Each configuration method updates an internal
/// [SecurityFilterChainBuilder] and returns the receiver, so calls can be
/// chained. [build] materializes the ordered chain once configuration is
/// complete.
///
/// ### Contract and invariants
/// - [csrf] and [cors] replace their configurer for each callback, preserving
///   the "fresh configurer" semantics of the DSL. The same applies to
///   [formLogin], [httpBasic], [logout], [rememberMe], [requestCache],
///   [anonymous] and [oauth2Login].
/// - [sessionManagement], [authenticationManager], [authorizeHttpRequests] and
///   [exceptionHandling] mutate the configurer already registered, so repeated
///   calls accumulate (rules, non-null handlers) or keep the last value
///   (session policy, manager).
/// - Optional features such as [cors], [rateLimit] and [headers] are enabled
///   only when their configuration method is called.
/// - Calling [securityMatcher] scopes the resulting chain; otherwise it
///   matches every request.
/// - Custom filters can be appended or positioned relative to built-in types
///   with [addFilter], [addFilterBefore] and [addFilterAfter].
/// - Additional configurers are added with [addConfigurer] and can replace a
///   built-in one with [replaceConfigurer].
/// - [build] runs every configurer's init phase, then configures a fresh chain
///   builder so repeated builds do not duplicate filters or rules.
///
/// ### Example
/// ```dart
/// final chain = HttpSecurity()
///   ..csrf((c) => c.disable())
///   ..cors((c) => c.configuration(CorsConfiguration(
///         allowedOrigins: ['https://app.example.com'],
///       )))
///   ..sessionManagement((s) => s.sessionCreationPolicy(SessionCreationPolicy.stateless))
///   ..authorizeHttpRequests((auth) {
///     auth.requestMatchers(['/api/auth/**', '/health']).permitAll();
///     auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
///     auth.anyRequest().authenticated();
///   });
/// ```
/// {@endtemplate}
class HttpSecurity implements SecurityBuilder<SecurityFilterChain> {
  /// {@template http_security.builder}
  /// Builder accumulating the direct DSL settings for this chain.
  /// {@endtemplate}
  final SecurityFilterChainBuilder _builder;

  /// {@template http_security.shared_objects}
  /// Collaborators published to every configurer.
  /// {@endtemplate}
  final SharedObjects _sharedObjects;

  /// {@template http_security.configurers}
  /// Registered configurers, run in ascending order.
  /// {@endtemplate}
  final List<SecurityConfigurer<SecurityFilterChainBuilder>> _configurers = [];

  /// Paths exempted from CSRF by form login or logout.
  ///
  /// Kept on the DSL itself so a later [csrf] call, which replaces the
  /// configurer, does not lose them.
  final List<String> _csrfExemptPaths = [];

  /// {@template http_security.object_post_processor}
  /// Interception point applied to every object the chain builder constructs.
  /// {@endtemplate}
  ObjectPostProcessor<Object> _objectPostProcessor;

  /// {@macro http_security}
  ///
  /// Registers the built-in configurers and installs the no-op object
  /// post-processor. Both are replaceable.
  ///
  /// ### Parameters
  /// - [sharedObjects]: Initial collaborators; a fresh bag when omitted.
  /// - [objectPostProcessor]: Interception point; a no-op default when omitted.
  HttpSecurity({
    SharedObjects? sharedObjects,
    ObjectPostProcessor<Object>? objectPostProcessor,
  })  : _builder = SecurityFilterChainBuilder(),
        _sharedObjects = sharedObjects ?? SharedObjects(),
        _objectPostProcessor = objectPostProcessor ?? const ObjectPostProcessorImpl<Object>() {
    _registerDefaults();
  }

  /// Collaborators visible to every configurer during the build.
  SharedObjects obtainSharedObjects() => _sharedObjects;

  /// Registered configurers in registration order.
  List<SecurityConfigurer<SecurityFilterChainBuilder>> obtainConfigurers() => List.unmodifiable(_configurers);

  /// The post-processor applied to constructed security objects.
  ObjectPostProcessor<Object> obtainObjectPostProcessor() => _objectPostProcessor;

  /// Registers [configurer].
  ///
  /// ### Parameters
  /// - [configurer]: The configurer to append. It runs after any configurer with
  ///   a lower order.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity addConfigurer(SecurityConfigurer<SecurityFilterChainBuilder> configurer) {
    _configurers.add(configurer);
    return this;
  }

  /// Replaces every configurer with the same runtime type as [configurer].
  ///
  /// ### Parameters
  /// - [configurer]: The replacement; its order determines when it runs.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity replaceConfigurer(SecurityConfigurer<SecurityFilterChainBuilder> configurer) {
    _configurers.removeWhere((existing) => existing.runtimeType == configurer.runtimeType);
    _configurers.add(configurer);
    return this;
  }

  /// Removes every registered configurer of type [T].
  ///
  /// Use it before [addConfigurer] when the replacement is not the same runtime
  /// type as the built-in configurer.
  ///
  /// ### Type parameters
  /// | Name | Meaning |
  /// | --- | --- |
  /// | `T` | The configurer type to remove. |
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity removeConfigurer<T extends SecurityConfigurer<SecurityFilterChainBuilder>>() {
    _configurers.removeWhere((existing) => existing is T);
    return this;
  }

  /// Publishes [object] for every configurer.
  ///
  /// A later configurer reads it with [getSharedObject] during its `init`
  /// phase, or a filter uses it through `SecurityFilterChainBuilder`.
  ///
  /// ### Parameters
  /// - [object]: The collaborator to share, keyed by its static type.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity setSharedObject<T extends Object>(T object) {
    _sharedObjects.put(object);
    return this;
  }

  /// Returns the shared object registered for [T], if any.
  T? getSharedObject<T extends Object>() => _sharedObjects.get<T>();

  /// Replaces the object post-processor for subsequent builds.
  ///
  /// ### Parameters
  /// - [postProcessor]: The interception point to install.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity updateObjectPostProcessor(ObjectPostProcessor<Object> postProcessor) {
    _objectPostProcessor = postProcessor;
    return this;
  }

  void _registerDefaults() {
    addConfigurer(CsrfConfigurer());
    addConfigurer(CorsConfigurer());
    addConfigurer(HeadersConfigurer());
    addConfigurer(RateLimitConfigurer());
    addConfigurer(RequestCacheConfigurer());
    addConfigurer(RememberMeConfigurer());
    addConfigurer(AnonymousConfigurer());
    addConfigurer(SessionManagementConfigurer());
    addConfigurer(AuthenticationManagerConfigurer());
    addConfigurer(OAuth2ResourceServerConfigurer());
    addConfigurer(OAuth2LoginConfigurer());
    addConfigurer(FormLoginConfigurer());
    addConfigurer(HttpBasicConfigurer());
    addConfigurer(LogoutConfigurer());
    addConfigurer(ExceptionHandlingConfigurer());
    addConfigurer(AuthorizeHttpRequestsConfigurer());
  }

  T? _findConfigurer<T extends SecurityConfigurer<SecurityFilterChainBuilder>>() {
    for (final configurer in _configurers) {
      if (configurer is T) return configurer;
    }
    return null;
  }

  T _configurer<T extends SecurityConfigurer<SecurityFilterChainBuilder>>() {
    final configurer = _findConfigurer<T>();
    if (configurer == null) {
      throw IllegalStateException('No $T configurer is registered');
    }
    return configurer;
  }

  void _replaceWith<T extends SecurityConfigurer<SecurityFilterChainBuilder>>(T configurer) {
    _configurers.removeWhere((existing) => existing is T);
    _configurers.add(configurer);
  }

  /// Scopes this security filter chain to requests matching [matcher].
  ///
  /// ### Parameters
  /// - [matcher]: The predicate deciding which requests this chain governs.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity securityMatcher(RequestMatcher matcher) {
    _builder.securityMatcher(matcher);
    return this;
  }

  /// Configures CORS support.
  ///
  /// ### Parameters
  /// - [configure]: Optional callback receiving a fresh [CorsConfigurer].
  ///   Omitting it enables CORS with the default policy.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  ///
  /// ### Example
  /// ```dart
  /// http.cors((c) => c.configuration(config));
  /// ```
  HttpSecurity cors([Configurer<CorsConfigurer>? configure]) {
    final configurer = CorsConfigurer()..enable();
    configure?.call(configurer);
    _replaceWith(configurer);
    return this;
  }

  /// Configures CSRF protection.
  ///
  /// ### Parameters
  /// - [configure]: Callback receiving a fresh [CsrfConfigurer].
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity csrf(Configurer<CsrfConfigurer> configure) {
    final configurer = CsrfConfigurer();
    if (_csrfExemptPaths.isNotEmpty) {
      configurer.ignoringRequestMatchers(_csrfExemptPaths);
    }
    configure(configurer);
    _replaceWith(configurer);
    return this;
  }

  /// Exempts [path] from CSRF validation on the current and every future
  /// [CsrfConfigurer].
  ///
  /// Used by [formLogin] and [logout] for their processing URLs so the
  /// exemption survives a later [csrf] call that replaces the configurer.
  void _exemptCsrfPath(String path) {
    if (!_csrfExemptPaths.contains(path)) _csrfExemptPaths.add(path);
    _findConfigurer<CsrfConfigurer>()?.ignoringRequestMatchers([path]);
  }

  /// Configures token-bucket rate limiting.
  ///
  /// ### Parameters
  /// - [config]: Capacity, refill and client-key settings.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity rateLimit(RateLimitConfig config) {
    _configurer<RateLimitConfigurer>().configuration(config);
    return this;
  }

  /// Configures security response headers (pass `null` to disable).
  ///
  /// ### Parameters
  /// - [config]: Header values, or `null` to omit the headers filter.
  /// - [writers]: Optional explicit writers; when supplied they replace the
  ///   defaults derived from [config].
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity headers(SecurityHeadersConfig? config, {List<HeaderWriter>? writers}) {
    final configurer = _configurer<HeadersConfigurer>()..configuration(config);
    if (writers != null) configurer.writers(writers);
    return this;
  }

  /// Configures session management policy.
  ///
  /// The callback receives the registered [SessionManagementConfigurer]. In
  /// addition to the session creation policy it can call
  /// `maximumSessions(...)` to cap concurrent sessions per principal; the cap is
  /// applied to the chain builder when the callback returns.
  ///
  /// ### Parameters
  /// - [configure]: Callback receiving a fresh [SessionManagementConfigurer].
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity sessionManagement(Configurer<SessionManagementConfigurer> configure) {
    final configurer = _configurer<SessionManagementConfigurer>();
    configure(configurer);
    final maximumSessions = _maximumSessionsOverrides[configurer];
    if (maximumSessions != null) _builder.maximumSessions(maximumSessions);
    return this;
  }

  /// Configures the [AuthenticationManager] and optional [converters].
  ///
  /// ### Parameters
  /// - [manager]: The component that verifies credentials.
  /// - [converters]: Optional credential extractors; defaults to bearer token
  ///   and HTTP Basic converters.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity authenticationManager(AuthenticationManager manager, {
    List<AuthenticationConverter>? converters,
  }) {
    _configurer<AuthenticationManagerConfigurer>().manager(manager, converters: converters);
    return this;
  }

  /// Configures OAuth2 resource-server bearer authentication.
  ///
  /// Replaces the current [OAuth2ResourceServerConfigurer] with a fresh one, so
  /// repeated calls do not accumulate settings. The configurer installs a
  /// [ProviderManager] with the configured JWT and/or opaque-token providers plus
  /// the matching credential converters.
  ///
  /// ### Parameters
  /// - [configure]: callback receiving the fresh configurer; it must configure
  ///   at least one verification family.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  ///
  /// ### Example
  /// ```dart
  /// http.oauth2ResourceServer((rs) => rs.opaqueToken(introspector));
  /// ```
  HttpSecurity oauth2ResourceServer(Configurer<OAuth2ResourceServerConfigurer> configure) {
    final configurer = OAuth2ResourceServerConfigurer();
    configure(configurer);
    _replaceWith(configurer);
    return this;
  }

  /// Configures OAuth2/OIDC login.
  ///
  /// Replaces the current [OAuth2LoginConfigurer] with a fresh, enabled one, so
  /// repeated calls do not accumulate settings. The callback prefix is
  /// registered as CSRF-ignored on the current [CsrfConfigurer] and remembered
  /// by the DSL, so a later [csrf] call re-applies the exemption.
  ///
  /// ### Parameters
  /// - [configure]: optional callback receiving the fresh configurer; it must
  ///   supply or share an `OAuth2ClientRegistrationRepository`.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  ///
  /// ### Example
  /// ```dart
  /// http.oauth2Login((oauth2) {
  ///   oauth2.clientRegistrationRepository(registrations);
  ///   oauth2.defaultRegistrationId('google');
  /// });
  /// ```
  HttpSecurity oauth2Login([Configurer<OAuth2LoginConfigurer>? configure]) {
    final configurer = OAuth2LoginConfigurer()..enable();
    configure?.call(configurer);
    _replaceWith(configurer);
    _exemptCsrfPath(configurer.obtainConfiguredRedirectionEndpointBaseUri());
    return this;
  }

  /// Configures form-based login.
  ///
  /// Replaces the current [FormLoginConfigurer] with a fresh one, so repeated
  /// calls do not accumulate settings. The login processing URL is registered
  /// as CSRF-ignored on the current [CsrfConfigurer] and remembered by the DSL,
  /// so a later [csrf] call re-applies the exemption instead of losing it.
  ///
  /// ### Parameters
  /// - [configure]: optional callback receiving the fresh configurer; omitting
  ///   it enables form login with defaults.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity formLogin([Configurer<FormLoginConfigurer>? configure]) {
    final configurer = FormLoginConfigurer();
    configure?.call(configurer);
    _replaceWith(configurer);
    _exemptCsrfPath(configurer.obtainConfiguredLoginProcessingUrl());
    return this;
  }

  /// Configures HTTP Basic authentication.
  ///
  /// Replaces the current [HttpBasicConfigurer] with a fresh one.
  ///
  /// ### Parameters
  /// - [configure]: optional callback receiving the fresh configurer.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity httpBasic([Configurer<HttpBasicConfigurer>? configure]) {
    final configurer = HttpBasicConfigurer();
    configure?.call(configurer);
    _replaceWith(configurer);
    return this;
  }

  /// Configures logout.
  ///
  /// Replaces the current [LogoutConfigurer] with a fresh one and registers the
  /// logout URL as CSRF-ignored on the current [CsrfConfigurer].
  ///
  /// ### Parameters
  /// - [configure]: optional callback receiving the fresh configurer.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity logout([Configurer<LogoutConfigurer>? configure]) {
    final configurer = LogoutConfigurer();
    configure?.call(configurer);
    _replaceWith(configurer);
    _exemptCsrfPath(configurer.obtainConfiguredLogoutUrl());
    return this;
  }

  /// Configures remember-me authentication.
  ///
  /// Replaces the current [RememberMeConfigurer] with a fresh, enabled one.
  ///
  /// ### Parameters
  /// - [configure]: callback that must at least supply a key and a
  ///   `UserDetailsService`, unless a custom `RememberMeServices` is given.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity rememberMe(Configurer<RememberMeConfigurer> configure) {
    final configurer = RememberMeConfigurer()..enable();
    configure(configurer);
    _replaceWith(configurer);
    return this;
  }

  /// Configures request caching.
  ///
  /// Replaces the current [RequestCacheConfigurer] with a fresh one.
  ///
  /// ### Parameters
  /// - [configure]: optional callback receiving the fresh configurer.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity requestCache([Configurer<RequestCacheConfigurer>? configure]) {
    final configurer = RequestCacheConfigurer();
    configure?.call(configurer);
    _replaceWith(configurer);
    return this;
  }

  /// Configures anonymous authentication.
  ///
  /// Replaces the current [AnonymousConfigurer] with a fresh one.
  ///
  /// ### Parameters
  /// - [configure]: optional callback receiving the fresh configurer; call
  ///   `disable()` on it to remove anonymous authentication.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity anonymous([Configurer<AnonymousConfigurer>? configure]) {
    final configurer = AnonymousConfigurer();
    configure?.call(configurer);
    _replaceWith(configurer);
    return this;
  }

  /// Configures URL-level authorization rules.
  ///
  /// Rules from repeated calls accumulate on the same configurer.
  ///
  /// ### Parameters
  /// - [configure]: Callback receiving the [AuthorizeHttpRequestsConfigurer].
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity authorizeHttpRequests(Configurer<AuthorizeHttpRequestsConfigurer> configure) {
    configure(_configurer<AuthorizeHttpRequestsConfigurer>());
    return this;
  }

  /// Configures [RoleHierarchy] for authorization checks.
  ///
  /// ### Parameters
  /// - [hierarchy]: The role implication rules applied to authority checks.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity roleHierarchy(RoleHierarchy hierarchy) {
    _builder.roleHierarchy(hierarchy);
    return this;
  }

  /// Configures authentication entry point and access denied handler.
  ///
  /// Non-null values from repeated calls accumulate; each call only replaces
  /// what it sets.
  ///
  /// ### Parameters
  /// - [configure]: Callback receiving the [ExceptionHandlingConfigurer].
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity exceptionHandling(Configurer<ExceptionHandlingConfigurer> configure) {
    configure(_configurer<ExceptionHandlingConfigurer>());
    return this;
  }

  /// Registers a custom [SecurityFilter].
  ///
  /// ### Parameters
  /// - [filter]: The filter to add; it is sorted into the chain by its order.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity addFilter(SecurityFilter filter) {
    _builder.addFilter(filter);
    return this;
  }

  /// Places [filter] immediately before the filter of type [anchor].
  ///
  /// ### Parameters
  /// - [filter]: The custom filter to insert.
  /// - [anchor]: A built-in filter type used as the positional reference.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  ///
  /// ### Throws
  /// An [IllegalArgumentException] when [anchor] is not a known built-in filter type.
  HttpSecurity addFilterBefore(SecurityFilter filter, Type anchor) {
    _builder.addFilterBefore(filter, anchor);
    return this;
  }

  /// Places [filter] immediately after the filter of type [anchor].
  ///
  /// ### Parameters
  /// - [filter]: The custom filter to insert.
  /// - [anchor]: A built-in filter type used as the positional reference.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  ///
  /// ### Throws
  /// An [IllegalArgumentException] when [anchor] is not a known built-in filter type.
  HttpSecurity addFilterAfter(SecurityFilter filter, Type anchor) {
    _builder.addFilterAfter(filter, anchor);
    return this;
  }

  /// Sets the selection order of this chain when multiple chains are registered.
  ///
  /// ### Parameters
  /// - [obtainOrder]: Lower values are considered first.
  ///
  /// ### Returns
  /// This [HttpSecurity] instance for chaining.
  HttpSecurity order(int order) {
    _builder.chainOrder(order);
    return this;
  }

  @override
  SecurityFilterChain build() {
    final ordered = [..._configurers]..sort((a, b) => a.obtainOrder().compareTo(b.obtainOrder()));

    for (final configurer in ordered) {
      configurer.init(_sharedObjects);
    }

    final builder = _builder.copyForBuild();
    for (final configurer in ordered) {
      configurer.configure(builder);
    }

    return builder.build(
      sharedObjects: _sharedObjects,
      objectPostProcessor: _objectPostProcessor,
    );
  }
}
