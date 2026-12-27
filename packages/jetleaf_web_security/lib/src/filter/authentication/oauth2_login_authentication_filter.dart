import 'dart:convert';

import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import '../../authentication/session_authentication_strategy.dart';
import '../chain/security_filter.dart';
import './authentication_handlers.dart';
import './oauth2_authorization_request_repository.dart';
import './oauth2_authorization_state_store.dart';
import './oauth2_authorized_client_repository.dart';
import './oauth2_filter_orders.dart';
import './oauth2_user_authorities_mapper.dart';

/// {@template oauth2_login_authentication_filter}
/// Completes an OAuth2/OIDC login on the provider callback.
///
/// The filter owns the callback endpoint, by default
/// `/login/oauth2/code/{registrationId}`. For a matching request carrying
/// `code` and `state` it:
///
/// 1. Looks up the registration named by the path.
/// 2. Removes the pending authorization request for `state` and compares the
///    echoed value in constant time. The entry is removed before anything else,
///    so a replayed callback finds nothing.
/// 3. Consumes the stored state record, which holds the PKCE verifier, the
///    redirect URI and the OIDC nonce.
/// 4. Redeems the code through [accessTokenResponseClient].
/// 5. Validates the returned ID token through [idTokenValidator] when one is
///    present.
/// 6. Maps scopes to authorities, applies [authoritiesMapper] and builds an
///    [OAuth2AuthenticationToken].
/// 7. Saves the [OAuth2AuthorizedClient], binds the authentication to the
///    context, runs [sessionAuthenticationStrategy] and calls
///    [successHandler].
///
/// Any [AuthenticationException] along the way clears the context and goes to
/// [failureHandler]; no non-Jetleaf exception is thrown from this path.
///
/// ### Behavior
/// - Requests that do not match the callback template, or that lack `code` or
///   `state`, continue down the chain.
/// - The default ID-token policy is
///   [DefaultOAuth2IdTokenValidator.forRegistration], so issuer, audience,
///   expiry, nonce and `azp` are checked.
/// - Base authorities are `SCOPE_<scope>` for every granted scope; the prefix
///   is configurable.
/// - Without an ID token the user is identified by the registration's client
///   id, because no user-info endpoint is called.
///
/// ### Notes
/// Providers that post the callback (`response_mode=form_post`) need the
/// callback path exempted from CSRF validation, which [OAuth2LoginConfigurer]
/// does by default.
///
/// ### See also
/// - [OAuth2AuthorizationRequestRedirectFilter] - the redirect half.
/// - [OAuth2AccessTokenResponseClient] - code redemption.
/// - [OAuth2IdTokenValidator] - ID-token policy.
/// {@endtemplate}
class OAuth2LoginAuthenticationFilter extends SecurityFilter {
  /// Default callback endpoint template.
  static const String DEFAULT_REDIRECT_URI_TEMPLATE = '/login/oauth2/code/{registrationId}';

  /// Placeholder replaced by the registration id in a redirect template.
  static const String REGISTRATION_ID_PLACEHOLDER = '{registrationId}';

  /// Registrations looked up by id.
  final OAuth2ClientRegistrationRepository clientRegistrationRepository;

  /// Storage for pending authorization requests.
  final OAuth2AuthorizationRequestRepository authorizationRequestRepository;

  /// Shared state store, or `null` to use a session-backed one per request.
  final OAuth2AuthorizationStateStore? authorizationStateStore;

  /// Back-channel client that redeems the authorization code.
  final OAuth2AccessTokenResponseClient accessTokenResponseClient;

  /// ID-token policy, or `null` to build the registration's default policy.
  final OAuth2IdTokenValidator? idTokenValidator;

  /// Shared authorized-client storage, or `null` for a session-backed one.
  final OAuth2AuthorizedClientRepository? authorizedClientRepository;

  /// Maps scope-derived authorities to the user's authorities.
  final OAuth2UserAuthoritiesMapper authoritiesMapper;

  /// Called after a successful login.
  final AuthenticationSuccessHandler successHandler;

  /// Called after a rejected login.
  final AuthenticationFailureHandler failureHandler;

  /// Session policy applied after a successful login.
  final SessionAuthenticationStrategy sessionAuthenticationStrategy;

  /// Path template of the callback endpoint.
  final String redirectUriTemplate;

  /// Prefix of authorities derived from granted scopes.
  final String scopeAuthorityPrefix;

  @override
  int get order => OAuth2FilterOrders.LOGIN;

  /// {@macro oauth2_login_authentication_filter}
  ///
  /// ### Parameters
  /// - [clientRegistrationRepository] - required registration lookup.
  /// - [authorizationRequestRepository] - required pending-request storage.
  /// - [accessTokenResponseClient] - required code redemption client; the
  ///   default in the DSL is [DefaultOAuth2AccessTokenResponseClient].
  /// - [authorizationStateStore] - optional shared state store.
  /// - [idTokenValidator] - optional ID-token policy.
  /// - [authorizedClientRepository] - optional shared authorized-client
  ///   storage.
  /// - [authoritiesMapper] - authority mapper; defaults to the identity
  ///   mapper [SimpleOAuth2UserAuthoritiesMapper].
  /// - [successHandler] - success callback; defaults to
  ///   [SavedRequestAwareAuthenticationSuccessHandler].
  /// - [failureHandler] - failure callback; defaults to
  ///   [SimpleUrlAuthenticationFailureHandler] targeting `/login?error`.
  /// - [sessionAuthenticationStrategy] - session policy; defaults to
  ///   [NullAuthenticatedSessionStrategy].
  /// - [redirectUriTemplate] - callback template; defaults to
  ///   [DEFAULT_REDIRECT_URI_TEMPLATE].
  /// - [scopeAuthorityPrefix] - scope authority prefix; defaults to `SCOPE_`.
  OAuth2LoginAuthenticationFilter({
    required this.clientRegistrationRepository,
    required this.authorizationRequestRepository,
    required this.accessTokenResponseClient,
    this.authorizationStateStore,
    this.idTokenValidator,
    this.authorizedClientRepository,
    OAuth2UserAuthoritiesMapper? authoritiesMapper,
    AuthenticationSuccessHandler? successHandler,
    AuthenticationFailureHandler? failureHandler,
    SessionAuthenticationStrategy? sessionAuthenticationStrategy,
    this.redirectUriTemplate = DEFAULT_REDIRECT_URI_TEMPLATE,
    this.scopeAuthorityPrefix = 'SCOPE_',
  })  : authoritiesMapper = authoritiesMapper ?? SimpleOAuth2UserAuthoritiesMapper(),
        successHandler = successHandler ?? SavedRequestAwareAuthenticationSuccessHandler(),
        failureHandler = failureHandler ?? SimpleUrlAuthenticationFailureHandler('/login?error'),
        sessionAuthenticationStrategy = sessionAuthenticationStrategy ?? const NullAuthenticatedSessionStrategy();

  /// Returns the registration id addressed by [path], or `null` when the path
  /// does not match [redirectUriTemplate].
  String? _matchRegistrationId(String path) {
    final index = redirectUriTemplate.indexOf(REGISTRATION_ID_PLACEHOLDER);
    if (index < 0) return path == redirectUriTemplate ? '' : null;

    final prefix = redirectUriTemplate.substring(0, index);
    final suffix = redirectUriTemplate.substring(index + REGISTRATION_ID_PLACEHOLDER.length);
    if (!path.startsWith(prefix) || !path.endsWith(suffix)) return null;

    final id = path.substring(prefix.length, path.length - suffix.length);
    return id.isEmpty || id.contains('/') ? null : id;
  }

  /// Reads [name] from the request parameters, falling back to the raw query.
  static String? _parameter(ServerHttpRequest request, String name) =>
      request.getParameter(name) ?? request.getRequestURI().queryParameters[name];

  /// Compares [a] and [b] without short-circuiting on the first difference.
  static bool _constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    var difference = aBytes.length ^ bBytes.length;
    final length = aBytes.length > bBytes.length ? aBytes.length : bBytes.length;
    for (var i = 0; i < length; i++) {
      final left = i < aBytes.length ? aBytes[i] : 0;
      final right = i < bBytes.length ? bBytes[i] : 0;
      difference |= left ^ right;
    }
    return difference == 0;
  }

  /// Decodes the payload of an ID token whose signature and policy have already
  /// been checked.
  static JwtClaimsSet _decodeClaims(String idToken) {
    final segments = idToken.split('.');
    if (segments.length != 3) {
      throw OAuth2AuthorizationException(
        'invalid_id_token',
        description: 'ID token is not a compact JWS',
      );
    }
    try {
      final decoded = jsonDecode(utf8.decode(JwtBase64Url.decode(segments[1])));
      if (decoded is! Map) {
        throw OAuth2AuthorizationException(
          'invalid_id_token',
          description: 'ID token payload is not a JSON object',
        );
      }
      return JwtClaimsSet(decoded.map((key, value) => MapEntry(key.toString(), value)));
    } on OAuth2AuthorizationException {
      rethrow;
    } on Object catch (error) {
      throw OAuth2AuthorizationException(
        'invalid_id_token',
        description: 'ID token payload is not valid JSON',
        cause: error,
      );
    }
  }

  /// Builds the principal from the ID token, falling back to the registration
  /// when the provider is not OIDC.
  static OAuth2User _buildUser(
    OAuth2ClientRegistration registration,
    OidcIdToken? idToken,
    Set<GrantedAuthority> authorities,
  ) {
    final claims = idToken?.claims.claims ?? const <String, Object?>{};
    final subject = idToken?.obtainSubject() ?? registration.clientId;
    return OAuth2User(
      id: subject,
      name: idToken?.obtainFullName() ?? idToken?.obtainEmail() ?? subject,
      email: idToken?.obtainEmail(),
      emailVerified: idToken?.obtainEmailVerified() ?? false,
      attributes: claims,
      authorities: authorities,
    );
  }

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final registrationId = _matchRegistrationId(request.getRequestURI().path);
    if (registrationId == null) {
      await chain.next(request, response);
      return;
    }

    final code = _parameter(request, 'code');
    final stateValue = _parameter(request, 'state');
    if (code == null || code.isEmpty || stateValue == null || stateValue.isEmpty) {
      final error = _parameter(request, 'error');
      if (error != null && error.isNotEmpty) {
        await failureHandler.onAuthenticationFailure(
          request,
          response,
          OAuth2AuthorizationException(
            error,
            description: _parameter(request, 'error_description'),
          ),
        );
        return;
      }
      await chain.next(request, response);
      return;
    }

    final stateStore = authorizationStateStore ?? HttpSessionOAuth2AuthorizationStateStore(request);
    final authorizedClients = authorizedClientRepository ?? HttpSessionOAuth2AuthorizedClientRepository(request);

    try {
      final registration = await clientRegistrationRepository.findByRegistrationId(registrationId);
      if (registration == null) {
        throw OAuth2AuthorizationException(
          'invalid_request',
          description: 'Unknown OAuth2 registration id: $registrationId',
        );
      }

      final authorizationRequest = await authorizationRequestRepository.remove(stateValue, request);
      if (authorizationRequest == null || !_constantTimeEquals(authorizationRequest.state, stateValue)) {
        throw OAuth2AuthorizationException(
          'invalid_state',
          description: 'Unknown or already used OAuth2 state',
        );
      }
      if (authorizationRequest.registrationId != registrationId) {
        throw OAuth2AuthorizationException(
          'invalid_state',
          description: 'OAuth2 state belongs to another registration',
        );
      }

      final authorizationState = await stateStore.consume(stateValue);
      if (authorizationState == null) {
        throw OAuth2AuthorizationException(
          'invalid_state',
          description: 'OAuth2 state is unknown or expired',
        );
      }
      if (authorizationState.registrationId != registrationId) {
        throw OAuth2AuthorizationException(
          'invalid_state',
          description: 'OAuth2 state record belongs to another registration',
        );
      }

      final tokenResponse = await accessTokenResponseClient.exchangeAuthorizationCode(
        registration: registration,
        code: code,
        codeVerifier: authorizationState.codeVerifier,
        redirectUri: authorizationState.redirectUri,
        expectedNonce: authorizationState.nonce,
        expectedAuthorizedParty: registration.clientId,
      );

      final rawIdToken = tokenResponse.idToken;
      OidcIdToken? idToken;
      if (rawIdToken != null) {
        final validator = idTokenValidator ?? DefaultOAuth2IdTokenValidator.forRegistration(registration);
        final result = await validator.validate(
          rawIdToken,
          expectedNonce: authorizationState.nonce,
          expectedAuthorizedParty: registration.clientId,
        );
        if (result.hasErrors()) {
          throw OAuth2AuthorizationException(
            'invalid_token',
            description: result.errors.first.description,
          );
        }
        idToken = OidcIdToken(
          tokenValue: rawIdToken,
          claims: _decodeClaims(rawIdToken),
        );
      }

      final authorities = authoritiesMapper.mapAuthorities(
        Set.unmodifiable({
          for (final scope in tokenResponse.scopes)
            SimpleGrantedAuthority('$scopeAuthorityPrefix$scope'),
        }),
      );
      final user = _buildUser(registration, idToken, authorities);
      final authentication = OAuth2AuthenticationToken(
        user: user,
        authorizedClientRegistrationId: registrationId,
        idToken: idToken,
        accessToken: tokenResponse.accessToken,
      );

      await authorizedClients.save(
        OAuth2AuthorizedClient(
          registration: registration,
          principalName: user.name,
          accessToken: tokenResponse.toAccessToken(),
          refreshToken: tokenResponse.toRefreshToken(),
        ),
      );

      SecurityContextHolder.obtainContext().authentication = authentication;
      await sessionAuthenticationStrategy.onAuthentication(
        authentication,
        request,
        response,
      );
      await successHandler.onAuthenticationSuccess(
        request,
        response,
        authentication,
      );
    } on AuthenticationException catch (exception) {
      SecurityContextHolder.clearContext();
      await failureHandler.onAuthenticationFailure(
        request,
        response,
        exception,
      );
    }
  }
}
