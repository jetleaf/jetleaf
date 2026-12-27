import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_authorization_exception.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_client_registration.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_token_revocation.dart';
import 'package:test/test.dart';

import './test_support.dart';

void main() {
  group('DefaultOAuth2TokenRevocationClient', () {
    test('posts the token and hint with HTTP Basic authentication', () async {
      late http.Request captured;
      final client = DefaultOAuth2TokenRevocationClient(
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('', 200);
        }),
      );

      await client.revoke(
        registration: testRegistration(),
        token: 'access-token',
        tokenTypeHint: 'access_token',
      );

      expect(captured.method, 'POST');
      expect(captured.url,
          Uri.parse('https://issuer.example.com/revoke'));
      final body = Uri.splitQueryString(captured.body);
      expect(body['token'], 'access-token');
      expect(body['token_type_hint'], 'access_token');
      final expected = base64.encode(utf8.encode('client-123:client-secret'));
      expect(captured.headers['authorization'], 'Basic $expected');
    });

    test('omits the hint when it is not supplied', () async {
      late http.Request captured;
      final client = DefaultOAuth2TokenRevocationClient(
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('', 200);
        }),
      );

      await client.revoke(
        registration: testRegistration(),
        token: 'access-token',
      );

      expect(
        Uri.splitQueryString(captured.body).containsKey('token_type_hint'),
        isFalse,
      );
    });

    test('rejects an empty token before any request', () async {
      var called = false;
      final client = DefaultOAuth2TokenRevocationClient(
        httpClient: MockClient((request) async {
          called = true;
          return http.Response('', 200);
        }),
      );

      await expectLater(
        client.revoke(registration: testRegistration(), token: ''),
        throwsA(isA<OAuth2AuthorizationException>()),
      );
      expect(called, isFalse);
    });

    test('rejects a provider without a revocation endpoint', () async {
      final registration = OAuth2ClientRegistration(
        registrationId: 'github',
        clientId: 'c',
        clientSecret: 's',
        redirectUri: Uri.parse('https://app.example.com/callback'),
        provider: OAuth2ProviderConfiguration.github(),
      );

      await expectLater(
        DefaultOAuth2TokenRevocationClient().revoke(
          registration: registration,
          token: 'token',
        ),
        throwsA(isA<OAuth2AuthorizationException>()),
      );
    });

    test('translates a server error body', () async {
      final client = DefaultOAuth2TokenRevocationClient(
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'error': 'invalid_client',
              'error_description': 'Bad client',
            }),
            401,
          ),
        ),
      );

      await expectLater(
        client.revoke(registration: testRegistration(), token: 'token'),
        throwsA(isA<OAuth2AuthorizationException>().having(
          (error) => error.errorCode,
          'errorCode',
          'invalid_client',
        )),
      );
    });

    test('translates a non-2xx answer without a body', () async {
      final client = DefaultOAuth2TokenRevocationClient(
        httpClient: MockClient((request) async => http.Response('', 503)),
      );

      await expectLater(
        client.revoke(registration: testRegistration(), token: 'token'),
        throwsA(isA<OAuth2AuthorizationException>().having(
          (error) => error.errorCode,
          'errorCode',
          'http_error',
        )),
      );
    });
  });
}
