import 'package:jetleaf_core/lang.dart'
    show EqualsAndHashCode, IllegalArgumentException;

import '../providers/apple_oauth2_provider.dart';
import '../providers/github_oauth2_provider.dart';
import '../providers/google_oauth2_provider.dart';

/// {@template authorization_grant_type}
/// The OAuth2 grant a client registration is allowed to perform.
///
/// The value is the wire name used in the `grant_type` form parameter, so it
/// can be sent to a token endpoint without a lookup table.
///
/// ### See also
/// - [OAuth2ClientRegistration] — carries the configured grant.
/// {@endtemplate}
enum AuthorizationGrantType {
  /// The redirect-based authorization-code grant, optionally with PKCE.
  authorizationCode('authorization_code'),

  /// Exchange of a refresh token for a new access token.
  refreshToken('refresh_token'),

  /// Machine-to-machine grant with no user principal.
  clientCredentials('client_credentials');

  /// The RFC 6749 `grant_type` value.
  final String value;

  const AuthorizationGrantType(this.value);
}

/// {@template oauth2_client_authentication_method}
/// How a client proves its identity to the token, introspection or revocation
/// endpoint.
///
/// Confidential clients normally use HTTP Basic ([clientSecretBasic]);
/// providers that do not accept the header use form parameters
/// ([clientSecretPost]); public clients have no secret ([none]).
///
/// ### See also
/// - [OAuth2ClientRegistration] — carries the configured method.
/// {@endtemplate}
enum OAuth2ClientAuthenticationMethod {
  /// HTTP Basic with the client id as username and secret as password.
  clientSecretBasic,

  /// `client_id` and `client_secret` in the request body.
  clientSecretPost,

  /// Public client: only `client_id` is sent.
  none,
}

/// {@template oauth2_provider_configuration}
/// The endpoints and identity of one OAuth2/OIDC provider.
///
/// A registration pairs a client identity with these endpoints. Only
/// [authorizationUri] and [tokenUri] are always required; the remaining URIs
/// describe optional capabilities:
///
/// | Member | Used by |
/// | --- | --- |
/// | [jwkSetUri] | ID-token signature verification |
/// | [issuerUri] | ID-token `iss` validation |
/// | [userInfoUri] | User-profile lookup |
/// | [introspectionUri] | Opaque-token introspection (RFC 7662) |
/// | [revocationUri] | Token revocation (RFC 7009) |
/// | [endSessionUri] | RP-initiated logout |
///
/// The preset factories ([OAuth2ProviderConfiguration.google],
/// [OAuth2ProviderConfiguration.apple] and
/// [OAuth2ProviderConfiguration.github]) fill in the documented endpoints of
/// those providers.
///
/// ### See also
/// - [OAuth2ClientRegistration] — pairs this configuration with a client.
/// {@endtemplate}
final class OAuth2ProviderConfiguration with EqualsAndHashCode {
  /// Short provider name, for example `google`.
  final String name;

  /// Authorization endpoint that the user agent is redirected to.
  final Uri authorizationUri;

  /// Token endpoint used for code exchange and refresh.
  final Uri tokenUri;

  /// JWKS document used to verify ID-token signatures, when published.
  final Uri? jwkSetUri;

  /// Expected `iss` value for ID tokens, when the provider is OIDC.
  final String? issuerUri;

  /// User-info endpoint, when the provider exposes one.
  final Uri? userInfoUri;

  /// RFC 7662 introspection endpoint.
  final Uri? introspectionUri;

  /// RFC 7009 revocation endpoint.
  final Uri? revocationUri;

  /// RP-initiated logout endpoint.
  final Uri? endSessionUri;

  /// Extra query parameters always added to authorization requests.
  final Map<String, String> authorizationRequestParameters;

  /// {@macro oauth2_provider_configuration}
  ///
  /// ### Parameters
  /// - [name] — short provider name.
  /// - [authorizationUri] and [tokenUri] — the two mandatory endpoints.
  /// - [jwkSetUri], [issuerUri], [userInfoUri], [introspectionUri],
  ///   [revocationUri], [endSessionUri] — optional capabilities.
  /// - [authorizationRequestParameters] — provider-specific authorization
  ///   parameters such as `access_type=offline`; stored unmodifiable.
  OAuth2ProviderConfiguration({
    required this.name,
    required this.authorizationUri,
    required this.tokenUri,
    this.jwkSetUri,
    this.issuerUri,
    this.userInfoUri,
    this.introspectionUri,
    this.revocationUri,
    this.endSessionUri,
    Map<String, String> authorizationRequestParameters = const {},
  }) : authorizationRequestParameters =
            Map.unmodifiable(authorizationRequestParameters);

  /// Google's OIDC endpoints.
  ///
  /// The issuer and JWKS URI come from [GoogleOAuth2Provider] so the client and
  /// resource sides of the same provider cannot drift apart.
  factory OAuth2ProviderConfiguration.google() => OAuth2ProviderConfiguration(
        name: 'google',
        authorizationUri: Uri.parse('https://accounts.google.com/o/oauth2/v2/auth'),
        tokenUri: Uri.parse('https://oauth2.googleapis.com/token'),
        jwkSetUri: GoogleOAuth2Provider.DEFAULT_JWKS_URI,
        issuerUri: GoogleOAuth2Provider.ISSUER,
        userInfoUri: Uri.parse('https://openidconnect.googleapis.com/v1/userinfo'),
        revocationUri: Uri.parse('https://oauth2.googleapis.com/revoke'),
        authorizationRequestParameters: const {'access_type': 'offline'},
      );

  /// Apple's OIDC endpoints.
  ///
  /// Apple requires `response_mode=form_post`, so that parameter is added to
  /// every authorization request.
  factory OAuth2ProviderConfiguration.apple() => OAuth2ProviderConfiguration(
        name: 'apple',
        authorizationUri: Uri.parse('https://appleid.apple.com/auth/authorize'),
        tokenUri: Uri.parse('https://appleid.apple.com/auth/token'),
        jwkSetUri: AppleOAuth2Provider.DEFAULT_JWKS_URI,
        issuerUri: AppleOAuth2Provider.ISSUER,
        revocationUri: Uri.parse('https://appleid.apple.com/auth/revoke'),
        authorizationRequestParameters: const {'response_mode': 'form_post'},
      );

  /// GitHub's OAuth2 endpoints.
  ///
  /// GitHub is not an OIDC provider: there is no issuer or JWKS URI, and the
  /// user profile comes from [GitHubOAuth2Provider.DEFAULT_USER_INFO_URI].
  factory OAuth2ProviderConfiguration.github() => OAuth2ProviderConfiguration(
        name: 'github',
        authorizationUri: Uri.parse('https://github.com/login/oauth/authorize'),
        tokenUri: Uri.parse('https://github.com/login/oauth/access_token'),
        userInfoUri: GitHubOAuth2Provider.DEFAULT_USER_INFO_URI,
      );

  /// Contributes every field to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        name,
        authorizationUri,
        tokenUri,
        jwkSetUri,
        issuerUri,
        userInfoUri,
        introspectionUri,
        revocationUri,
        endSessionUri,
        authorizationRequestParameters,
      ];
}

/// {@template oauth2_client_registration}
/// One OAuth2 client's identity, redirect target and provider endpoints.
///
/// A registration is the unit looked up by registration id during an
/// authorization flow, a token exchange or a resource-server introspection. It
/// deliberately holds no per-user state: authorized tokens for a user are kept
/// in an [OAuth2AuthorizedClientRepository] instead.
///
/// - [clientSecret] may be empty for a public client; pair that with
///   [OAuth2ClientAuthenticationMethod.none].
/// - [scopes] and the provider's request parameters are copied into
///   unmodifiable collections.
///
/// ### See also
/// - [OAuth2ClientRegistrationRepository] — lookup contract.
/// - [OAuth2AuthorizedClient] — per-user authorized state.
///
/// ### Example
/// ```dart
/// final registration = OAuth2ClientRegistration.google(
///   clientId: 'my-client.apps.googleusercontent.com',
///   clientSecret: 'secret',
///   redirectUri: Uri.parse('https://app.example.com/login/oauth2/code/google'),
/// );
/// ```
/// {@endtemplate}
final class OAuth2ClientRegistration with EqualsAndHashCode {
  /// Application-defined identifier used to look this registration up, for
  /// example `google`.
  final String registrationId;

  /// Client identifier issued by the provider.
  final String clientId;

  /// Client secret; empty for a public client.
  final String clientSecret;

  /// Redirect URI registered with the provider and sent in the authorization
  /// request.
  final Uri redirectUri;

  /// Grant this registration performs.
  final AuthorizationGrantType authorizationGrantType;

  /// Scopes requested in the authorization request.
  final Set<String> scopes;

  /// Provider endpoints and identity.
  final OAuth2ProviderConfiguration provider;

  /// How the client authenticates at the token endpoint.
  final OAuth2ClientAuthenticationMethod clientAuthenticationMethod;

  /// {@macro oauth2_client_registration}
  ///
  /// ### Parameters
  /// - [registrationId] — lookup key.
  /// - [clientId] and [clientSecret] — client credentials; the secret may be
  ///   empty for a public client.
  /// - [redirectUri] — registered callback URI.
  /// - [provider] — endpoints for the provider.
  /// - [authorizationGrantType] — grant to perform; defaults to
  ///   [AuthorizationGrantType.authorizationCode].
  /// - [scopes] — requested scopes; stored unmodifiable.
  /// - [clientAuthenticationMethod] — token-endpoint authentication; defaults
  ///   to [OAuth2ClientAuthenticationMethod.clientSecretBasic].
  OAuth2ClientRegistration({
    required this.registrationId,
    required this.clientId,
    required this.clientSecret,
    required this.redirectUri,
    required this.provider,
    this.authorizationGrantType = AuthorizationGrantType.authorizationCode,
    Set<String> scopes = const {},
    this.clientAuthenticationMethod =
        OAuth2ClientAuthenticationMethod.clientSecretBasic,
  }) : scopes = Set.unmodifiable(scopes);

  /// A Google registration with OIDC scopes.
  ///
  /// ### Parameters
  /// - [clientId] and [clientSecret] — Google client credentials.
  /// - [redirectUri] — the registered callback.
  /// - [scopes] — requested scopes; defaults to `openid`, `email` and
  ///   `profile`.
  /// - [registrationId] — lookup key; defaults to `google`.
  factory OAuth2ClientRegistration.google({
    required String clientId,
    required String clientSecret,
    required Uri redirectUri,
    Set<String>? scopes,
    String registrationId = 'google',
  }) =>
      OAuth2ClientRegistration(
        registrationId: registrationId,
        clientId: clientId,
        clientSecret: clientSecret,
        redirectUri: redirectUri,
        provider: OAuth2ProviderConfiguration.google(),
        scopes: scopes ?? const {'openid', 'email', 'profile'},
      );

  /// An Apple registration with OIDC scopes.
  ///
  /// Apple only accepts the `name` and `email` scopes, and its client secret is
  /// a signed JWT rather than a static string; [clientSecret] is sent as given.
  factory OAuth2ClientRegistration.apple({
    required String clientId,
    required String clientSecret,
    required Uri redirectUri,
    Set<String> scopes = const {'name', 'email'},
    String registrationId = 'apple',
  }) =>
      OAuth2ClientRegistration(
        registrationId: registrationId,
        clientId: clientId,
        clientSecret: clientSecret,
        redirectUri: redirectUri,
        provider: OAuth2ProviderConfiguration.apple(),
        scopes: scopes,
        clientAuthenticationMethod:
            OAuth2ClientAuthenticationMethod.clientSecretPost,
      );

  /// A GitHub registration.
  ///
  /// GitHub's token endpoint expects the client credentials in the body, so
  /// the authentication method is
  /// [OAuth2ClientAuthenticationMethod.clientSecretPost].
  factory OAuth2ClientRegistration.github({
    required String clientId,
    required String clientSecret,
    required Uri redirectUri,
    Set<String> scopes = const {'read:user'},
    String registrationId = 'github',
  }) =>
      OAuth2ClientRegistration(
        registrationId: registrationId,
        clientId: clientId,
        clientSecret: clientSecret,
        redirectUri: redirectUri,
        provider: OAuth2ProviderConfiguration.github(),
        scopes: scopes,
        clientAuthenticationMethod:
            OAuth2ClientAuthenticationMethod.clientSecretPost,
      );

  /// Contributes every field to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        registrationId,
        clientId,
        clientSecret,
        redirectUri,
        authorizationGrantType,
        scopes,
        provider,
        clientAuthenticationMethod,
      ];
}

/// {@template oauth2_client_registration_repository}
/// Lookup contract for [OAuth2ClientRegistration]s by registration id.
///
/// The repository is read-mostly: registrations usually come from configuration
/// at startup. Implement it to load registrations from a database, secrets
/// manager or tenant configuration instead of the in-memory default.
///
/// ### Contract and invariants
/// - Return `null` for an unknown id; never throw for a simple miss.
/// - Return the same registration for the same id within one flow.
///
/// ### See also
/// - [InMemoryOAuth2ClientRegistrationRepository] — the default.
/// {@endtemplate}
abstract interface class OAuth2ClientRegistrationRepository {
  /// {@template oauth2_client_registration_repository.find_by_registration_id}
  /// Finds the registration with [registrationId].
  ///
  /// ### Parameters
  /// - [registrationId] — the application-defined key.
  ///
  /// ### Returns
  /// The registration, or `null` when none is configured.
  /// {@endtemplate}
  Future<OAuth2ClientRegistration?> findByRegistrationId(String registrationId);
}

/// {@template in_memory_oauth2_client_registration_repository}
/// [OAuth2ClientRegistrationRepository] backed by an unmodifiable map.
///
/// Suitable for tests and single-tenant applications that configure their
/// registrations at startup. Duplicate registration ids are rejected rather
/// than silently overwriting an earlier registration.
///
/// ### See also
/// - [OAuth2ClientRegistrationRepository] — the contract.
/// {@endtemplate}
final class InMemoryOAuth2ClientRegistrationRepository
    implements OAuth2ClientRegistrationRepository {
  final Map<String, OAuth2ClientRegistration> _registrations;

  /// {@macro in_memory_oauth2_client_registration_repository}
  ///
  /// ### Parameters
  /// - [registrations] — every registration to expose.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when two registrations share a registration
  /// id. This is a constructor guard on developer configuration, not an OAuth2
  /// failure.
  InMemoryOAuth2ClientRegistrationRepository(
    Iterable<OAuth2ClientRegistration> registrations,
  ) : _registrations = _index(registrations);

  /// Indexes [registrations], rejecting duplicate ids.
  static Map<String, OAuth2ClientRegistration> _index(
    Iterable<OAuth2ClientRegistration> registrations,
  ) {
    final indexed = <String, OAuth2ClientRegistration>{};
    for (final registration in registrations) {
      if (indexed.containsKey(registration.registrationId)) {
        throw IllegalArgumentException(
          'Duplicate OAuth2 registration id: ${registration.registrationId}',
        );
      }
      indexed[registration.registrationId] = registration;
    }
    return Map.unmodifiable(indexed);
  }

  @override
  Future<OAuth2ClientRegistration?> findByRegistrationId(
    String registrationId,
  ) async =>
      _registrations[registrationId];
}
