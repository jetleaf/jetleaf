import 'dart:convert';

import 'package:jetleaf_security/src/oauth2/client/oauth2_client_registration.dart';

/// A registration pointing at local example endpoints.
///
/// Tests never touch the network: every client receives a fake HTTP client,
/// and these URIs are only used as request targets and identity values.
OAuth2ClientRegistration testRegistration({
  String registrationId = 'test',
  String clientId = 'client-123',
  String clientSecret = 'client-secret',
  Uri? redirectUri,
  Set<String> scopes = const {'openid', 'profile'},
  OAuth2ClientAuthenticationMethod clientAuthenticationMethod =
      OAuth2ClientAuthenticationMethod.clientSecretBasic,
  OAuth2ProviderConfiguration? provider,
}) =>
    OAuth2ClientRegistration(
      registrationId: registrationId,
      clientId: clientId,
      clientSecret: clientSecret,
      redirectUri: redirectUri ?? Uri.parse('https://app.example.com/callback'),
      provider: provider ??
          OAuth2ProviderConfiguration(
            name: 'test',
            authorizationUri: Uri.parse('https://issuer.example.com/authorize'),
            tokenUri: Uri.parse('https://issuer.example.com/token'),
            issuerUri: 'https://issuer.example.com',
            jwkSetUri: Uri.parse('https://issuer.example.com/jwks'),
            introspectionUri: Uri.parse('https://issuer.example.com/introspect'),
            revocationUri: Uri.parse('https://issuer.example.com/revoke'),
          ),
      scopes: scopes,
      clientAuthenticationMethod: clientAuthenticationMethod,
    );

/// Builds an unsigned compact JWS carrying [claims] in its payload.
///
/// Used to exercise client-side ID-token claim validation without a key.
String unsignedIdToken(Map<String, Object?> claims) {
  String segment(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final header = segment({'alg': 'none', 'typ': 'JWT'});
  final payload = segment(claims);
  return '$header.$payload.signature';
}

/// Seconds since the epoch, [offset] from now.
int epochSeconds(Duration offset) =>
    DateTime.now().toUtc().add(offset).millisecondsSinceEpoch ~/ 1000;
