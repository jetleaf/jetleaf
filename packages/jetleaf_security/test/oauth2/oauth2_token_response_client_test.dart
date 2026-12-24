import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_access_token_response_client.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_authorization_exception.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_client_registration.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_id_token_validator.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_token_response.dart';
import 'package:test/test.dart';

import './test_support.dart';

void main() {
  final issuedAt = DateTime.utc(2026, 1, 1, 12);

  group('OAuth2TokenResponse.fromJson', () {
    test('parses every documented member', () {
      final response = OAuth2TokenResponse.fromJson(
        {
          'access_token': 'access',
          'token_type': 'Bearer',
          'expires_in': 3600,
          'refresh_token': 'refresh',
          'scope': 'read write',
          'id_token': 'id',
        },
        issuedAt: issuedAt,
      );

      expect(response.accessToken, 'access');
      expect(response.tokenType, 'Bearer');
      expect(response.expiresIn, const Duration(hours: 1));
      expect(response.obtainExpiresAt(), issuedAt.add(const Duration(hours: 1)));
      expect(response.refreshToken, 'refresh');
      expect(response.scopes, {'read', 'write'});
      expect(response.idToken, 'id');
    });

    test('defaults token_type and accepts a scope list', () {
      final response = OAuth2TokenResponse.fromJson(
        {
          'access_token': 'access',
          'scope': ['read', 'write'],
        },
        issuedAt: issuedAt,
      );

      expect(response.tokenType, 'Bearer');
      expect(response.scopes, {'read', 'write'});
    });

    test('accepts a numeric string expires_in', () {
      final response = OAuth2TokenResponse.fromJson(
        {'access_token': 'access', 'expires_in': '60'},
        issuedAt: issuedAt,
      );

      expect(response.expiresIn, const Duration(minutes: 1));
    });

    test('rejects a missing access token', () {
      expect(
        () => OAuth2TokenResponse.fromJson(const {}),
        throwsA(isA<OAuth2AuthorizationException>()
            .having((error) => error.errorCode, 'errorCode', 'invalid_response')),
      );
    });

    test('rejects an invalid expires_in', () {
      expect(
        () => OAuth2TokenResponse.fromJson(
          {'access_token': 'access', 'expires_in': -1},
        ),
        throwsA(isA<OAuth2AuthorizationException>()),
      );
    });

    test('rejects a non-string scope list entry', () {
      expect(
        () => OAuth2TokenResponse.fromJson(
          {'access_token': 'access', 'scope': ['read', 1]},
        ),
        throwsA(isA<OAuth2AuthorizationException>()),
      );
    });

    test('surfaces the server error before the access token', () {
      expect(
        () => OAuth2TokenResponse.fromJson({
          'error': 'invalid_grant',
          'error_description': 'Code expired',
          'error_uri': 'https://issuer.example.com/errors',
        }),
        throwsA(isA<OAuth2AuthorizationException>()
            .having((error) => error.errorCode, 'errorCode', 'invalid_grant')
            .having((error) => error.errorDescription, 'description',
                'Code expired')),
      );
    });

    test('converts to access and refresh tokens', () {
      final response = OAuth2TokenResponse.fromJson(
        {
          'access_token': 'access',
          'expires_in': 60,
          'refresh_token': 'refresh',
          'scope': 'read',
        },
        issuedAt: issuedAt,
      );

      expect(response.toAccessToken().tokenValue, 'access');
      expect(response.toAccessToken().scopes, {'read'});
      expect(response.toRefreshToken()?.tokenValue, 'refresh');
    });

    test('equality excludes credential values', () {
      final first = OAuth2TokenResponse.fromJson(
        {'access_token': 'a'},
        issuedAt: issuedAt,
      );
      final second = OAuth2TokenResponse.fromJson(
        {'access_token': 'b'},
        issuedAt: issuedAt,
      );

      expect(first, second);
    });
  });

  group('DefaultOAuth2AccessTokenResponseClient', () {
    late http.Request captured;
    late OAuth2ClientRegistration registration;

    setUp(() {
      registration = testRegistration();
    });

    OAuth2AccessTokenResponseClient client(
      http.Response response, {
      OAuth2IdTokenValidator? idTokenValidator,
    }) =>
        DefaultOAuth2AccessTokenResponseClient(
          httpClient: MockClient((request) async {
            captured = request;
            return response;
          }),
          idTokenValidator: idTokenValidator,
        );

    http.Response jsonResponse(Map<String, Object?> body, {int status = 200}) =>
        http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json'},
        );

    test('exchanges a code with the reserved form fields', () async {
      final response = jsonResponse({'access_token': 'access'});

      await client(response).exchangeAuthorizationCode(
        registration: registration,
        code: 'the-code',
        codeVerifier: 'the-verifier',
      );

      expect(captured.method, 'POST');
      expect(captured.url, registration.provider.tokenUri);
      final body = Uri.splitQueryString(captured.body);
      expect(body['grant_type'], 'authorization_code');
      expect(body['code'], 'the-code');
      expect(body['code_verifier'], 'the-verifier');
      expect(body['redirect_uri'], registration.redirectUri.toString());
      expect(captured.headers['accept'], 'application/json');
    });

    test('uses HTTP Basic for client_secret_basic', () async {
      await client(jsonResponse({'access_token': 'access'}))
          .exchangeAuthorizationCode(
        registration: registration,
        code: 'code',
      );

      final expected = base64.encode(utf8.encode('client-123:client-secret'));
      expect(captured.headers['authorization'], 'Basic $expected');
      expect(Uri.splitQueryString(captured.body).containsKey('client_secret'),
          isFalse);
    });

    test('sends body credentials for client_secret_post', () async {
      final postRegistration = testRegistration(
        clientAuthenticationMethod:
            OAuth2ClientAuthenticationMethod.clientSecretPost,
      );

      await client(jsonResponse({'access_token': 'access'}))
          .exchangeAuthorizationCode(
        registration: postRegistration,
        code: 'code',
      );

      final body = Uri.splitQueryString(captured.body);
      expect(body['client_id'], 'client-123');
      expect(body['client_secret'], 'client-secret');
      expect(captured.headers.containsKey('authorization'), isFalse);
    });

    test('sends only the client id for a public client', () async {
      final publicRegistration = testRegistration(
        clientSecret: '',
        clientAuthenticationMethod: OAuth2ClientAuthenticationMethod.none,
      );

      await client(jsonResponse({'access_token': 'access'}))
          .exchangeAuthorizationCode(
        registration: publicRegistration,
        code: 'code',
      );

      final body = Uri.splitQueryString(captured.body);
      expect(body['client_id'], 'client-123');
      expect(body.containsKey('client_secret'), isFalse);
    });

    test('parses a form-encoded token response', () async {
      final response = http.Response(
        'access_token=access&token_type=bearer&scope=read+write',
        200,
        headers: {'content-type': 'application/x-www-form-urlencoded'},
      );

      final token = await client(response).exchangeAuthorizationCode(
        registration: registration,
        code: 'code',
      );

      expect(token.accessToken, 'access');
      expect(token.scopes, {'read', 'write'});
    });

    test('translates a server error response', () async {
      final response = jsonResponse(
        {'error': 'invalid_grant', 'error_description': 'Code expired'},
        status: 400,
      );

      await expectLater(
        client(response)
            .exchangeAuthorizationCode(registration: registration, code: 'c'),
        throwsA(isA<OAuth2AuthorizationException>().having(
          (error) => error.errorCode,
          'errorCode',
          'invalid_grant',
        )),
      );
    });

    test('translates a non-2xx answer without an error body', () async {
      final response = http.Response('', 500);

      await expectLater(
        client(response)
            .exchangeAuthorizationCode(registration: registration, code: 'c'),
        throwsA(isA<OAuth2AuthorizationException>().having(
          (error) => error.errorCode,
          'errorCode',
          'http_error',
        )),
      );
    });

    test('translates an unreadable success body', () async {
      final response = http.Response('not a token response', 200);

      await expectLater(
        client(response)
            .exchangeAuthorizationCode(registration: registration, code: 'c'),
        throwsA(isA<OAuth2AuthorizationException>().having(
          (error) => error.errorCode,
          'errorCode',
          'invalid_response',
        )),
      );
    });

    test('rejects an empty code before any request', () async {
      var called = false;
      final responseClient = DefaultOAuth2AccessTokenResponseClient(
        httpClient: MockClient((request) async {
          called = true;
          return jsonResponse({'access_token': 'access'});
        }),
      );

      await expectLater(
        responseClient.exchangeAuthorizationCode(
          registration: registration,
          code: '',
        ),
        throwsA(isA<OAuth2AuthorizationException>()),
      );
      expect(called, isFalse);
    });

    test('refreshes and keeps the old refresh token when not rotated',
        () async {
      final token = await client(jsonResponse({'access_token': 'new'}))
          .refreshAccessToken(
        registration: registration,
        refreshToken: 'old-refresh',
      );

      final body = Uri.splitQueryString(captured.body);
      expect(body['grant_type'], 'refresh_token');
      expect(body['refresh_token'], 'old-refresh');
      expect(token.accessToken, 'new');
      expect(token.refreshToken, 'old-refresh');
    });

    test('refresh sends a narrowed scope and keeps a rotated token', () async {
      final token = await client(
        jsonResponse({'access_token': 'new', 'refresh_token': 'rotated'}),
      ).refreshAccessToken(
        registration: registration,
        refreshToken: 'old-refresh',
        scopes: const {'read'},
      );

      final body = Uri.splitQueryString(captured.body);
      expect(body['scope'], 'read');
      expect(token.refreshToken, 'rotated');
    });

    test('rejects an empty refresh token before any request', () async {
      await expectLater(
        client(jsonResponse({'access_token': 'new'})).refreshAccessToken(
          registration: registration,
          refreshToken: '',
        ),
        throwsA(isA<OAuth2AuthorizationException>()),
      );
    });

    test('validates a returned ID token', () async {
      final idToken = unsignedIdToken({
        'iss': 'https://issuer.example.com',
        'aud': 'client-123',
        'sub': 'alice',
        'nonce': 'expected-nonce',
        'exp': epochSeconds(const Duration(minutes: 5)),
      });
      final validator = DefaultOAuth2IdTokenValidator.forRegistration(
        registration,
      );

      final token = await client(
        jsonResponse({'access_token': 'access', 'id_token': idToken}),
        idTokenValidator: validator,
      ).exchangeAuthorizationCode(
        registration: registration,
        code: 'code',
        expectedNonce: 'expected-nonce',
      );

      expect(token.idToken, idToken);
    });

    test('rejects an ID token with the wrong nonce', () async {
      final idToken = unsignedIdToken({
        'iss': 'https://issuer.example.com',
        'aud': 'client-123',
        'exp': epochSeconds(const Duration(minutes: 5)),
        'nonce': 'other-nonce',
      });
      final validator = DefaultOAuth2IdTokenValidator.forRegistration(
        registration,
      );

      await expectLater(
        client(
          jsonResponse({'access_token': 'access', 'id_token': idToken}),
          idTokenValidator: validator,
        ).exchangeAuthorizationCode(
          registration: registration,
          code: 'code',
          expectedNonce: 'expected-nonce',
        ),
        throwsA(isA<OAuth2AuthorizationException>().having(
          (error) => error.errorCode,
          'errorCode',
          'invalid_token',
        )),
      );
    });
  });
}
