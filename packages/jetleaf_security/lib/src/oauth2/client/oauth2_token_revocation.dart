import 'dart:convert';

import 'package:http/http.dart' as http;

import './oauth2_authorization_exception.dart';
import './oauth2_client_registration.dart';

/// {@template oauth2_token_revocation_client}
/// Contract for revoking an access or refresh token at the authorization
/// server (RFC 7009).
///
/// Revocation is best-effort by nature: a server may answer `200` for a token
/// it never issued, so success means the request was accepted, not that the
/// token existed. Implementations must still report transport and protocol
/// failures rather than pretending the token is gone.
///
/// ### See also
/// - [DefaultOAuth2TokenRevocationClient] — the HTTP implementation.
/// {@endtemplate}
abstract interface class OAuth2TokenRevocationClient {
  /// {@template oauth2_token_revocation_client.revoke}
  /// Asks the server to revoke [token].
  ///
  /// ### Parameters
  /// - [registration] — client identity and revocation endpoint.
  /// - [token] — the access or refresh token to revoke.
  /// - [tokenTypeHint] — `access_token` or `refresh_token`, to help the
  ///   server locate the token.
  ///
  /// ### Throws
  /// [OAuth2AuthorizationException] for an empty token, a missing endpoint,
  /// a non-2xx answer or a transport failure.
  /// {@endtemplate}
  Future<void> revoke({
    required OAuth2ClientRegistration registration,
    required String token,
    String? tokenTypeHint,
  });
}

/// {@template default_oauth2_token_revocation_client}
/// HTTP implementation of [OAuth2TokenRevocationClient].
///
/// Posts `token` and an optional `token_type_hint` as a form-encoded body to
/// [OAuth2ProviderConfiguration.revocationUri]. Client authentication uses the
/// registration's [OAuth2ClientRegistration.clientAuthenticationMethod]: Basic
/// header, body credentials, or `client_id` only. A `200` with any body is
/// success; every other outcome is translated to
/// [OAuth2AuthorizationException].
///
/// ### See also
/// - [OAuth2TokenRevocationClient] — the contract.
/// {@endtemplate}
final class DefaultOAuth2TokenRevocationClient
    implements OAuth2TokenRevocationClient {
  final http.Client _httpClient;

  /// {@macro default_oauth2_token_revocation_client}
  ///
  /// ### Parameters
  /// - [httpClient] — transport; defaults to a new [http.Client].
  DefaultOAuth2TokenRevocationClient({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  @override
  Future<void> revoke({
    required OAuth2ClientRegistration registration,
    required String token,
    String? tokenTypeHint,
  }) async {
    if (token.isEmpty) {
      throw OAuth2AuthorizationException(
        'invalid_request',
        description: 'Token to revoke must not be empty',
      );
    }
    final revocationUri = registration.provider.revocationUri;
    if (revocationUri == null) {
      throw OAuth2AuthorizationException(
        'unsupported_operation',
        description:
            'Provider ${registration.provider.name} has no revocation endpoint',
      );
    }

    final body = <String, String>{
      'token': token,
      'token_type_hint': ?tokenTypeHint,
    };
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
        revocationUri,
        headers: headers,
        body: body,
      );
    } on Object catch (error) {
      throw OAuth2AuthorizationException(
        'network_error',
        description: 'Token revocation request failed',
        cause: error,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) return;

    final payload = _tryDecode(response.body);
    final serverError = payload?['error'];
    final serverDescription = payload?['error_description'];
    throw OAuth2AuthorizationException(
      serverError is String && serverError.isNotEmpty
          ? serverError
          : 'http_error',
      description: serverDescription is String
          ? serverDescription
          : 'Revocation endpoint returned status ${response.statusCode}',
    );
  }

  /// Decodes a JSON body, returning `null` when it is not a JSON object.
  static Map<String, Object?>? _tryDecode(String body) {
    if (body.isEmpty) return null;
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
}
