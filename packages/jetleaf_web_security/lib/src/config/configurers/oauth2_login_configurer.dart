import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/oauth2.dart';

import '../../authentication/session_authentication_strategy.dart';
import '../../authentication/session_fixation_protection_strategy.dart';
import '../../authorization/entry_point/authentication_entry_point.dart';
import '../../filter/authentication/authentication_handlers.dart';
import '../../filter/authentication/oauth2_authorization_request_redirect_filter.dart';
import '../../filter/authentication/oauth2_authorization_request_repository.dart';
import '../../filter/authentication/oauth2_login_authentication_filter.dart';
import '../../filter/authentication/oauth2_user_authorities_mapper.dart';
import '../../filter/chain/authorization_filter.dart';
import '../../filter/chain/security_filter_chain.dart';
import '../../filter/request/request_cache.dart';
import '../core/security_configurer.dart';
import '../core/security_filter_chain_builder.dart';
import '../core/shared_objects.dart';
import '../policies/session_creation_policy.dart';

/// {@template oauth2_login_configurer}
/// Configures OAuth2/OIDC login for the chain.
///
/// The configurer wires the two halves of the authorization-code flow:
/// [OAuth2AuthorizationRequestRedirectFilter] starts a login at
/// `{authorizationRequestBaseUri}/{registrationId}`, and
/// [OAuth2LoginAuthenticationFilter] finishes it on
/// `{redirectionEndpointBaseUri}/{registrationId}`. It also installs a
/// [LoginUrlAuthenticationEntryPoint] pointing at the login page or the
/// authorization base URI, permits both endpoints, and exempts the callback
/// from CSRF so providers that post the callback keep working.
///
/// Every collaborator has a working default and can be replaced through the
/// DSL:
///
/// | Collaborator | Default |
/// | --- | --- |
/// | registrations | required; shared object if not set |
/// | authorization request repository | [HttpSessionOAuth2AuthorizationRequestRepository] |
/// | state store | `HttpSessionOAuth2AuthorizationStateStore` over the request |
/// | authorized client repository | `HttpSessionOAuth2AuthorizedClientRepository` over the request |
/// | token response client | [DefaultOAuth2AccessTokenResponseClient] |
/// | ID-token validator | [DefaultOAuth2IdTokenValidator.forRegistration] |
/// | authorities mapper | [SimpleOAuth2UserAuthoritiesMapper] |
/// | success handler | [SavedRequestAwareAuthenticationSuccessHandler] |
/// | failure handler | [SimpleUrlAuthenticationFailureHandler] for `/login?error` |
/// | session strategy | derived from the chain's [SessionCreationPolicy] |
///
/// ### Contract and invariants
/// - The configurer is inert until [HttpSecurity.oauth2Login] is called.
/// - Without a client registration repository, [configure] fails with an
///   [IllegalStateException]: the flow cannot start without a registration.
/// - Scopes set here replace the registration's scopes for the authorization
///   request only.
/// - PKCE is on by default.
///
/// ### Example
/// ```dart
/// HttpSecurity()
///   ..oauth2Login((oauth2) {
///     oauth2.clientRegistrationRepository(registrations);
///     oauth2.defaultRegistrationId('google');
///     oauth2.scopes({'openid', 'email', 'profile'});
///   });
/// ```
///
/// ### See also
/// - [OAuth2AuthorizationRequestRedirectFilter]
/// - [OAuth2LoginAuthenticationFilter]
/// {@endtemplate}
class OAuth2LoginConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  bool _enabled = false;
  OAuth2ClientRegistrationRepository? _clientRegistrationRepository;
  OAuth2AuthorizedClientRepository? _authorizedClientRepository;
  OAuth2AuthorizationRequestRepository? _authorizationRequestRepository;
  OAuth2AuthorizationStateStore? _authorizationStateStore;
  OAuth2AccessTokenResponseClient? _accessTokenResponseClient;
  OAuth2IdTokenValidator? _idTokenValidator;
  OAuth2UserAuthoritiesMapper? _authoritiesMapper;
  AuthenticationSuccessHandler? _successHandler;
  AuthenticationFailureHandler? _failureHandler;
  SessionAuthenticationStrategy? _sessionAuthenticationStrategy;
  String _authorizationRequestBaseUri = OAuth2AuthorizationRequestRedirectFilter.DEFAULT_AUTHORIZATION_REQUEST_BASE_URI;
  String _redirectionEndpointBaseUri = '/login/oauth2/code';
  Set<String>? _scopes;
  bool _usePkce = true;
  String? _loginPage;
  String? _defaultRegistrationId;
  RequestCache _requestCache = const NullRequestCache();

  @override
  int obtainOrder() => SecurityConfigurerOrders.OAUTH2_LOGIN;

  @override
  void init(SharedObjects sharedObjects) {
    _clientRegistrationRepository ??= sharedObjects.get<OAuth2ClientRegistrationRepository>();
    _authorizedClientRepository ??= sharedObjects.get<OAuth2AuthorizedClientRepository>();
    _authorizationRequestRepository ??= sharedObjects.get<OAuth2AuthorizationRequestRepository>();
    _authorizationStateStore ??= sharedObjects.get<OAuth2AuthorizationStateStore>();
    _accessTokenResponseClient ??= sharedObjects.get<OAuth2AccessTokenResponseClient>();
    _authoritiesMapper ??= sharedObjects.get<OAuth2UserAuthoritiesMapper>();
    _requestCache = sharedObjects.get<RequestCache>() ?? _requestCache;
  }

  @override
  void configure(SecurityFilterChainBuilder object) {
    if (!_enabled) return;

    final registrations = _clientRegistrationRepository;
    if (registrations == null) {
      throw IllegalStateException(
        'oauth2Login requires an OAuth2ClientRegistrationRepository: set one '
        'through the DSL or publish it as a shared object',
      );
    }

    final requestRepository = _authorizationRequestRepository ?? const HttpSessionOAuth2AuthorizationRequestRepository();
    final tokenResponseClient = _accessTokenResponseClient ?? DefaultOAuth2AccessTokenResponseClient();
    final isStateless = object.obtainSessionCreationPolicy() == SessionCreationPolicy.stateless;
    final sessionStrategy = _sessionAuthenticationStrategy ?? (isStateless
      ? const NullAuthenticatedSessionStrategy()
      : const ChangeSessionIdAuthenticationStrategy()
    );

    object.contributeFilter(
      OAuth2AuthorizationRequestRedirectFilter,
      () => OAuth2AuthorizationRequestRedirectFilter(
        clientRegistrationRepository: registrations,
        authorizationRequestRepository: requestRepository,
        authorizationStateStore: _authorizationStateStore,
        authorizationRequestBaseUri: _authorizationRequestBaseUri,
        scopes: _scopes,
        usePkce: _usePkce,
        defaultRegistrationId: _defaultRegistrationId,
      ),
    );

    object.contributeFilter(
      OAuth2LoginAuthenticationFilter,
      () => OAuth2LoginAuthenticationFilter(
        clientRegistrationRepository: registrations,
        authorizationRequestRepository: requestRepository,
        accessTokenResponseClient: tokenResponseClient,
        authorizationStateStore: _authorizationStateStore,
        idTokenValidator: _idTokenValidator,
        authorizedClientRepository: _authorizedClientRepository,
        authoritiesMapper: _authoritiesMapper ?? SimpleOAuth2UserAuthoritiesMapper(),
        successHandler: _successHandler ?? SavedRequestAwareAuthenticationSuccessHandler(requestCache: _requestCache),
        failureHandler: _failureHandler ?? SimpleUrlAuthenticationFailureHandler('/login?error'),
        sessionAuthenticationStrategy: sessionStrategy,
        redirectUriTemplate: '$_redirectionEndpointBaseUri/${OAuth2LoginAuthenticationFilter.REGISTRATION_ID_PLACEHOLDER}',
      ),
    );

    final entryPointUrl = _loginPage ??
      (_defaultRegistrationId != null
          ? '$_authorizationRequestBaseUri/$_defaultRegistrationId'
          : _authorizationRequestBaseUri);
    object.exceptionHandling(
      entryPoint: LoginUrlAuthenticationEntryPoint(
        entryPointUrl,
        requestCache: _requestCache,
      ),
    );

    for (final pattern in [
      _authorizationRequestBaseUri,
      '$_authorizationRequestBaseUri/**',
      _redirectionEndpointBaseUri,
      '$_redirectionEndpointBaseUri/**',
    ]) {
      object.addAuthorizationRule(
        AuthorizationRule(
          matcher: PathPatternMatcher(pattern),
          manager: const PermitAllAuthorizationManager(),
        ),
      );
    }
  }

  /// Enables OAuth2 login, which the DSL does before the callback runs.
  void enable() {
    _enabled = true;
  }

  /// Disables OAuth2 login for the chain.
  void disable() {
    _enabled = false;
  }

  /// Sets the registration lookup used by both filters.
  ///
  /// ### Parameters
  /// - [repository] - registrations by id; a shared
  ///   [OAuth2ClientRegistrationRepository] is used when omitted.
  void clientRegistrationRepository(
    OAuth2ClientRegistrationRepository repository,
  ) {
    _clientRegistrationRepository = repository;
  }

  /// Replaces the authorized-client storage.
  ///
  /// ### Parameters
  /// - [repository] - storage for the tokens of an authenticated user; the
  ///   filter uses a session-backed repository when omitted.
  void authorizedClientRepository(
    OAuth2AuthorizedClientRepository repository,
  ) {
    _authorizedClientRepository = repository;
  }

  /// Replaces the pending authorization-request storage.
  ///
  /// ### Parameters
  /// - [repository] - storage keyed by `state`; defaults to
  ///   [HttpSessionOAuth2AuthorizationRequestRepository].
  void authorizationRequestRepository(
    OAuth2AuthorizationRequestRepository repository,
  ) {
    _authorizationRequestRepository = repository;
  }

  /// Replaces the state store that keeps the PKCE verifier and OIDC nonce.
  ///
  /// ### Parameters
  /// - [store] - shared state store; a session-backed store over the request
  ///   is used when omitted.
  void authorizationStateStore(OAuth2AuthorizationStateStore store) {
    _authorizationStateStore = store;
  }

  /// Replaces the client that redeems the authorization code.
  ///
  /// ### Parameters
  /// - [client] - token response client; defaults to
  ///   [DefaultOAuth2AccessTokenResponseClient].
  void accessTokenResponseClient(OAuth2AccessTokenResponseClient client) {
    _accessTokenResponseClient = client;
  }

  /// Replaces the ID-token policy.
  ///
  /// ### Parameters
  /// - [validator] - policy applied to the returned ID token; defaults to
  ///   [DefaultOAuth2IdTokenValidator.forRegistration].
  void idTokenValidator(OAuth2IdTokenValidator validator) {
    _idTokenValidator = validator;
  }

  /// Replaces the authority mapper.
  ///
  /// ### Parameters
  /// - [mapper] - maps scope-derived authorities to the user's authorities.
  void userAuthoritiesMapper(OAuth2UserAuthoritiesMapper mapper) {
    _authoritiesMapper = mapper;
  }

  /// Replaces the success handler.
  ///
  /// ### Parameters
  /// - [handler] - called after the authentication is established.
  void successHandler(AuthenticationSuccessHandler handler) {
    _successHandler = handler;
  }

  /// Replaces the failure handler.
  ///
  /// ### Parameters
  /// - [handler] - called with the rejected authentication.
  void failureHandler(AuthenticationFailureHandler handler) {
    _failureHandler = handler;
  }

  /// Replaces the session policy run after a successful login.
  ///
  /// ### Parameters
  /// - [strategy] - strategy applied to the authenticated session; defaults to
  ///   the chain's policy.
  void sessionAuthenticationStrategy(SessionAuthenticationStrategy strategy) {
    _sessionAuthenticationStrategy = strategy;
  }

  /// Sets the path prefix that starts an authorization request.
  ///
  /// ### Parameters
  /// - [baseUri] - prefix; defaults to `/oauth2/authorization`.
  void authorizationRequestBaseUri(String baseUri) {
    _authorizationRequestBaseUri = baseUri;
  }

  /// Sets the path prefix that receives the provider callback.
  ///
  /// The registration id is appended as one path segment.
  ///
  /// ### Parameters
  /// - [baseUri] - prefix; defaults to `/login/oauth2/code`.
  void redirectionEndpointBaseUri(String baseUri) {
    _redirectionEndpointBaseUri = baseUri;
  }

  /// Returns the configured callback prefix.
  ///
  /// [HttpSecurity.oauth2Login] reads it to exempt the callback from CSRF
  /// validation, which providers that post the callback require.
  ///
  /// ### Returns
  /// The current [redirectionEndpointBaseUri] value.
  String obtainConfiguredRedirectionEndpointBaseUri() =>
      _redirectionEndpointBaseUri;

  /// Overrides the scopes sent in the authorization request.
  ///
  /// ### Parameters
  /// - [scopes] - scopes used instead of the registration's own.
  void scopes(Set<String> scopes) {
    _scopes = scopes;
  }

  /// Enables or disables PKCE.
  ///
  /// ### Parameters
  /// - [usePkce] - `true` (the default) adds an `S256` challenge.
  void pkce([bool usePkce = true]) {
    _usePkce = usePkce;
  }

  /// Sets the page the entry point redirects to instead of the authorization
  /// base URI.
  ///
  /// ### Parameters
  /// - [loginPage] - a page that offers the provider links.
  void loginPage(String loginPage) {
    _loginPage = loginPage;
  }

  /// Selects the registration used when the entry point hits the bare
  /// authorization base URI.
  ///
  /// ### Parameters
  /// - [registrationId] - registration id appended to the base URI.
  void defaultRegistrationId(String registrationId) {
    _defaultRegistrationId = registrationId;
  }
}
