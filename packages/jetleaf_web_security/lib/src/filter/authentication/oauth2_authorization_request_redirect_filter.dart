import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_security/oauth2.dart';

import '../chain/security_filter.dart';
import './oauth2_authorization_request_repository.dart';
import './oauth2_authorization_state_store.dart';
import './oauth2_filter_orders.dart';

/// {@template oauth2_authorization_request_redirect_filter}
/// Starts an OAuth2/OIDC login by redirecting to the provider.
///
/// The filter owns the authorization-request endpoint, by default
/// `/oauth2/authorization/{registrationId}`. For a matching request it looks the
/// registration up, builds the authorization request with
/// [OAuth2AuthorizationRequestBuilder] - a fresh `state`, an optional PKCE
/// challenge and an OIDC nonce - stores the pending request, and redirects the
/// user agent to the provider's authorization URI.
///
/// The pending request is stored through [authorizationRequestRepository] and
/// the PKCE verifier and nonce through [authorizationStateStore] (session-backed
/// by default). The callback filter consumes both exactly once.
///
/// ### Behavior
/// - Only `GET` requests are handled; any other method continues down the chain.
/// - The registration id is the first path segment after
///   [authorizationRequestBaseUri]. A request for the base URI itself uses
///   [defaultRegistrationId] or the `registration_id` query parameter.
/// - Scopes set through [scopes] replace the registration's scopes for this
///   request; `null` keeps the registration's own.
/// - A nonce is requested when the registration is OIDC: it carries an issuer,
///   or its scopes include `openid`.
/// - A missing or unknown registration writes a `400 Bad Request` and stops the
///   chain; it is a configuration error, not a failed login.
///
/// ### See also
/// - [OAuth2LoginAuthenticationFilter] - the callback half.
/// - [OAuth2AuthorizationRequestRepository] - pending-request storage.
/// {@endtemplate}
class OAuth2AuthorizationRequestRedirectFilter extends SecurityFilter {
  /// Default endpoint that starts an authorization request.
  static const String DEFAULT_AUTHORIZATION_REQUEST_BASE_URI =
      '/oauth2/authorization';

  /// Registrations looked up by id.
  final OAuth2ClientRegistrationRepository clientRegistrationRepository;

  /// Storage for the pending authorization request.
  final OAuth2AuthorizationRequestRepository authorizationRequestRepository;

  /// Shared state store, or `null` to use a session-backed one per request.
  final OAuth2AuthorizationStateStore? authorizationStateStore;

  /// Path prefix of the authorization-request endpoint.
  final String authorizationRequestBaseUri;

  /// Scopes overriding the registration's own, or `null` to keep them.
  final Set<String>? scopes;

  /// Whether authorization requests carry a PKCE challenge.
  final bool usePkce;

  /// Extra authorization parameters merged below the reserved ones.
  final Map<String, String> additionalParameters;

  /// Source of PKCE verifier and challenge pairs.
  final PkceGenerator pkceGenerator;

  /// Lifetime written into each stored state, or `null` for no limit.
  final Duration? stateTimeToLive;

  /// Registration used when the request targets the bare base URI.
  final String? defaultRegistrationId;

  @override
  int get order => OAuth2FilterOrders.AUTHORIZATION_REQUEST;

  /// {@macro oauth2_authorization_request_redirect_filter}
  ///
  /// ### Parameters
  /// - [clientRegistrationRepository] - required registration lookup.
  /// - [authorizationRequestRepository] - required pending-request storage.
  /// - [authorizationStateStore] - optional shared state store; a
  ///   [HttpSessionOAuth2AuthorizationStateStore] over the current request is
  ///   used when omitted.
  /// - [authorizationRequestBaseUri] - endpoint prefix; defaults to
  ///   [DEFAULT_AUTHORIZATION_REQUEST_BASE_URI].
  /// - [scopes] - scope override, or `null` for the registration's scopes.
  /// - [usePkce] - whether to send a PKCE challenge; defaults to `true`.
  /// - [additionalParameters] - extra authorization parameters.
  /// - [pkceGenerator] - PKCE source; defaults to [DefaultPkceGenerator].
  /// - [stateTimeToLive] - state lifetime; defaults to the builder's five
  ///   minutes.
  /// - [defaultRegistrationId] - registration for the bare base URI.
  OAuth2AuthorizationRequestRedirectFilter({
    required this.clientRegistrationRepository,
    required this.authorizationRequestRepository,
    this.authorizationStateStore,
    this.authorizationRequestBaseUri = DEFAULT_AUTHORIZATION_REQUEST_BASE_URI,
    this.scopes,
    this.usePkce = true,
    this.additionalParameters = const {},
    PkceGenerator? pkceGenerator,
    this.stateTimeToLive = const Duration(minutes: 5),
    this.defaultRegistrationId,
  }) : pkceGenerator = pkceGenerator ?? DefaultPkceGenerator();

  /// Returns the registration id addressed by [path], `''` for the bare base
  /// URI, or `null` when the path is not an authorization request.
  String? _matchRegistrationId(String path) {
    final base = authorizationRequestBaseUri.endsWith('/')
      ? authorizationRequestBaseUri.substring(
          0,
          authorizationRequestBaseUri.length - 1,
        )
      : authorizationRequestBaseUri;
    if (path == base) return '';
    if (!path.startsWith('$base/')) return null;
    final remainder = path.substring(base.length + 1);
    return remainder.isEmpty || remainder.contains('/') ? null : remainder;
  }

  /// Returns [registration] with [scopes] applied when they were configured.
  OAuth2ClientRegistration _withScopes(OAuth2ClientRegistration registration) {
    final override = scopes;
    if (override == null) return registration;
    return OAuth2ClientRegistration(
      registrationId: registration.registrationId,
      clientId: registration.clientId,
      clientSecret: registration.clientSecret,
      redirectUri: registration.redirectUri,
      provider: registration.provider,
      authorizationGrantType: registration.authorizationGrantType,
      scopes: override,
      clientAuthenticationMethod: registration.clientAuthenticationMethod,
    );
  }

  /// Whether [registration] is an OpenID Connect client that can use a nonce.
  static bool _isOidc(OAuth2ClientRegistration registration) =>
      registration.provider.issuerUri != null ||
      registration.scopes.contains('openid');

  /// Writes a plain-text `400` describing a configuration error.
  Future<void> _badRequest(
    ServerHttpResponse response,
    String message,
  ) async {
    response.setStatus(HttpStatus.BAD_REQUEST);
    response.getHeaders().setContentType(MediaType.TEXT_PLAIN);
    final body = response.getBody();
    await body.writeString(message);
    await body.close();
  }

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    if (request.getMethod() != HttpMethod.GET) {
      await chain.next(request, response);
      return;
    }

    final addressed = _matchRegistrationId(request.getRequestURI().path);
    if (addressed == null) {
      await chain.next(request, response);
      return;
    }

    final registrationId = addressed.isNotEmpty
      ? addressed
      : defaultRegistrationId ?? request.getParameter('registration_id');
    if (registrationId == null || registrationId.isEmpty) {
      await _badRequest(
        response,
        'Missing OAuth2 registration id: request '
        '$authorizationRequestBaseUri/{registrationId}',
      );
      return;
    }

    final registration = await clientRegistrationRepository.findByRegistrationId(registrationId);
    if (registration == null) {
      await _badRequest(
        response,
        'Unknown OAuth2 registration id: $registrationId',
      );
      return;
    }

    final effective = _withScopes(registration);
    final builder = OAuth2AuthorizationRequestBuilder(
      registration: effective,
      stateStore: authorizationStateStore ?? HttpSessionOAuth2AuthorizationStateStore(request),
      pkceGenerator: pkceGenerator,
      additionalParameters: additionalParameters,
      stateTimeToLive: stateTimeToLive,
    );
    final authorizationRequest = await builder.build(
      usePkce: usePkce,
      includeNonce: _isOidc(effective),
    );

    await authorizationRequestRepository.save(authorizationRequest, request);
    final encoded = await response.encodeRedirectUrl(authorizationRequest.authorizationUri.toString());
    await response.sendRedirect(encoded);
  }
}
