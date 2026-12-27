import 'dart:convert';

import 'package:http/http.dart' as http;

import './oauth2_authorization_exception.dart';
import './oauth2_client_registration.dart';
import './oauth2_id_token_validator.dart';
import './oauth2_token_response.dart';

/// {@template oauth2_access_token_response_client}
/// Contract for the back-channel calls that turn an authorization code or a
/// refresh token into an [OAuth2TokenResponse].
///
/// Implementations own transport and client authentication. The default,
/// [DefaultOAuth2AccessTokenResponseClient], uses an injectable [http.Client],
/// so applications can replace it with a proxy-aware, retrying or
/// mTLS-capable transport without touching the authorization engine.
///
/// ### Contract and invariants
/// - A protocol error is reported as [OAuth2AuthorizationException] carrying
///   the server's error code; a malformed reply uses `invalid_response`.
/// - Success means the response passed shape validation, not that the token
///   was accepted by the resource server.
///
/// ### See also
/// - [OAuth2TokenResponse] — the parsed result.
/// {@endtemplate}
abstract interface class OAuth2AccessTokenResponseClient {
  /// {@template oauth2_access_token_response_client.exchange_authorization_code}
  /// Redeems [code] at the token endpoint.
  ///
  /// ### Parameters
  /// - [registration] — client identity and token endpoint.
  /// - [code] — the authorization code from the callback.
  /// - [codeVerifier] — the PKCE verifier stored with the state.
  /// - [redirectUri] — overrides the registration's redirect URI when the
  ///   authorization request used a different one.
  /// - [expectedNonce] and [expectedAuthorizedParty] — forwarded to the ID
  ///   token validator; the party defaults to the registration's client id.
  /// - [additionalParameters] — extra form fields, never overriding the
  ///   reserved ones.
  ///
  /// ### Returns
  /// The validated token response.
  ///
  /// ### Throws
  /// [OAuth2AuthorizationException] for an empty code, a protocol error, a
  /// malformed reply, a failed ID-token check or a transport failure.
  /// {@endtemplate}
  Future<OAuth2TokenResponse> exchangeAuthorizationCode({
    required OAuth2ClientRegistration registration,
    required String code,
    String? codeVerifier,
    Uri? redirectUri,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters,
  });

  /// {@template oauth2_access_token_response_client.refresh_access_token}
  /// Exchanges [refreshToken] for a new access token.
  ///
  /// When the server does not rotate the refresh token, the returned response
  /// keeps [refreshToken] so the caller can persist it unchanged.
  ///
  /// ### Parameters
  /// - [registration] — client identity and token endpoint.
  /// - [refreshToken] — the stored refresh token.
  /// - [scopes] — optional narrowed scope set.
  /// - [expectedNonce] and [expectedAuthorizedParty] — forwarded to the ID
  ///   token validator; the party defaults to the registration's client id.
  /// - [additionalParameters] — extra form fields, never overriding the
  ///   reserved ones.
  ///
  /// ### Returns
  /// The validated token response.
  ///
  /// ### Throws
  /// [OAuth2AuthorizationException] for an empty token, a protocol error, a
  /// malformed reply, a failed ID-token check or a transport failure.
  /// {@endtemplate}
  Future<OAuth2TokenResponse> refreshAccessToken({
    required OAuth2ClientRegistration registration,
    required String refreshToken,
    Set<String>? scopes,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters,
  });
}

/// {@template default_oauth2_access_token_response_client}
/// HTTP implementation of [OAuth2AccessTokenResponseClient].
///
/// Requests are `application/x-www-form-urlencoded` POSTs to
/// [OAuth2ProviderConfiguration.tokenUri] with `Accept: application/json`.
/// Client authentication follows
/// [OAuth2ClientRegistration.clientAuthenticationMethod]:
///
/// | Method | Wire form |
/// | --- | --- |
/// | [OAuth2ClientAuthenticationMethod.clientSecretBasic] | `Authorization: Basic` header |
/// | [OAuth2ClientAuthenticationMethod.clientSecretPost] | `client_id` and `client_secret` body fields |
/// | [OAuth2ClientAuthenticationMethod.none] | `client_id` body field only |
///
/// Responses may be JSON or form-encoded, because some providers answer the
/// token endpoint with `application/x-www-form-urlencoded` even when JSON is
/// requested. Every transport, decoding and protocol failure is translated
/// into [OAuth2AuthorizationException]; no Dart core exception escapes.
///
/// ### See also
/// - [OAuth2AccessTokenResponseClient] — the contract.
/// - [OAuth2IdTokenValidator] — optional ID-token policy applied to the reply.
/// {@endtemplate}
final class DefaultOAuth2AccessTokenResponseClient
    implements OAuth2AccessTokenResponseClient {
  final http.Client _httpClient;

  /// Optional policy applied to a returned ID token.
  final OAuth2IdTokenValidator? idTokenValidator;

  /// {@macro default_oauth2_access_token_response_client}
  ///
  /// ### Parameters
  /// - [httpClient] — transport; defaults to a new [http.Client]. Inject a
  ///   fake in tests or a configured client in production.
  /// - [idTokenValidator] — optional ID-token policy. When omitted, the ID
  ///   token is parsed but not validated; pass
  ///   [DefaultOAuth2IdTokenValidator.forRegistration] to enforce issuer,
  ///   audience, expiry, nonce and `azp`.
  DefaultOAuth2AccessTokenResponseClient({
    http.Client? httpClient,
    this.idTokenValidator,
  }) : _httpClient = httpClient ?? http.Client();

  @override
  Future<OAuth2TokenResponse> exchangeAuthorizationCode({
    required OAuth2ClientRegistration registration,
    required String code,
    String? codeVerifier,
    Uri? redirectUri,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters = const {},
  }) async {
    if (code.isEmpty) {
      throw OAuth2AuthorizationException(
        'invalid_request',
        description: 'Authorization code must not be empty',
      );
    }
    return _request(
      registration,
      <String, String>{
        ...additionalParameters,
        'grant_type': AuthorizationGrantType.authorizationCode.value,
        'code': code,
        'redirect_uri': (redirectUri ?? registration.redirectUri).toString(),
        'code_verifier': ?codeVerifier,
      },
      expectedNonce: expectedNonce,
      expectedAuthorizedParty: expectedAuthorizedParty,
    );
  }

  @override
  Future<OAuth2TokenResponse> refreshAccessToken({
    required OAuth2ClientRegistration registration,
    required String refreshToken,
    Set<String>? scopes,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters = const {},
  }) async {
    if (refreshToken.isEmpty) {
      throw OAuth2AuthorizationException(
        'invalid_request',
        description: 'Refresh token must not be empty',
      );
    }
    final response = await _request(
      registration,
      <String, String>{
        ...additionalParameters,
        'grant_type': AuthorizationGrantType.refreshToken.value,
        'refresh_token': refreshToken,
        if (scopes != null && scopes.isNotEmpty) 'scope': scopes.join(' '),
      },
      expectedNonce: expectedNonce,
      expectedAuthorizedParty: expectedAuthorizedParty,
    );

    if (response.refreshToken != null) return response;
    return OAuth2TokenResponse(
      accessToken: response.accessToken,
      tokenType: response.tokenType,
      expiresIn: response.expiresIn,
      refreshToken: refreshToken,
      scopes: response.scopes,
      idToken: response.idToken,
      issuedAt: response.issuedAt,
    );
  }

  /// Sends one token request, applying client authentication and validating
  /// the reply.
  Future<OAuth2TokenResponse> _request(
    OAuth2ClientRegistration registration,
    Map<String, String> parameters, {
    String? expectedNonce,
    String? expectedAuthorizedParty,
  }) async {
    final body = <String, String>{...parameters};
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/x-www-form-urlencoded',
    };

    switch (registration.clientAuthenticationMethod) {
      case OAuth2ClientAuthenticationMethod.clientSecretBasic:
        headers['Authorization'] = 'Basic '
            '${base64.encode(utf8.encode('${registration.clientId}:${registration.clientSecret}'))}';
      case OAuth2ClientAuthenticationMethod.clientSecretPost:
        body['client_id'] = registration.clientId;
        body['client_secret'] = registration.clientSecret;
      case OAuth2ClientAuthenticationMethod.none:
        body['client_id'] = registration.clientId;
    }

    final http.Response response;
    try {
      response = await _httpClient.post(
        registration.provider.tokenUri,
        headers: headers,
        body: body,
      );
    } on Object catch (error) {
      throw OAuth2AuthorizationException(
        'network_error',
        description: 'Token endpoint request failed',
        cause: error,
      );
    }

    final payload = _tryDecode(response.body);
    final serverError = payload?['error'];
    if (serverError is String && serverError.isNotEmpty) {
      final description = payload?['error_description'];
      final errorUri = payload?['error_uri'];
      throw OAuth2AuthorizationException(
        serverError,
        description: description is String ? description : null,
        errorUri: errorUri is String ? Uri.tryParse(errorUri) : null,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw OAuth2AuthorizationException(
        'http_error',
        description:
            'Token endpoint returned status ${response.statusCode}',
      );
    }
    if (payload == null) {
      throw OAuth2AuthorizationException(
        'invalid_response',
        description: 'Token endpoint returned an unreadable body',
      );
    }

    final tokenResponse = OAuth2TokenResponse.fromJson(payload);

    final idToken = tokenResponse.idToken;
    final validator = idTokenValidator;
    if (idToken != null && validator != null) {
      final result = await validator.validate(
        idToken,
        expectedNonce: expectedNonce,
        expectedAuthorizedParty:
            expectedAuthorizedParty ?? registration.clientId,
      );
      if (result.hasErrors()) {
        throw OAuth2AuthorizationException(
          'invalid_token',
          description: result.errors.first.description,
        );
      }
    }

    return tokenResponse;
  }

  /// Decodes a JSON or form-encoded body, returning `null` when unreadable.
  static Map<String, Object?>? _tryDecode(String body) {
    if (body.isEmpty) return null;
    if (body.trimLeft().startsWith('{')) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map) {
          return decoded.map((key, value) => MapEntry(key.toString(), value));
        }
      } on FormatException {
        return null;
      }
      return null;
    }
    try {
      return Map<String, Object?>.from(Uri.splitQueryString(body));
    } on FormatException {
      return null;
    }
  }
}
