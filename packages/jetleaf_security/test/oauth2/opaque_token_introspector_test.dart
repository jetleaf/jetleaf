import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/src/core/shared/exceptions.dart';
import 'package:jetleaf_security/src/jwt/token/jwt_authentication_token.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_authorization_exception.dart';
import 'package:jetleaf_security/src/oauth2/client/oauth2_client_registration.dart';
import 'package:jetleaf_security/src/oauth2/client/opaque_token_introspector.dart';
import 'package:test/test.dart';

final class _FakeIntrospector implements OpaqueTokenIntrospector {
  final OAuth2TokenIntrospection result;
  String? seenToken;

  _FakeIntrospector(this.result);

  @override
  Future<OAuth2TokenIntrospection> introspect(String token) async {
    seenToken = token;
    return result;
  }
}

void main() {
  group('OAuth2TokenIntrospection', () {
    test('parses scopes, audience and time claims', () {
      final introspection = OAuth2TokenIntrospection.fromJson({
        'active': true,
        'scope': 'read write',
        'client_id': 'client-123',
        'username': 'alice',
        'token_type': 'Bearer',
        'sub': 'user-1',
        'aud': ['orders-api', 'billing-api'],
        'iss': 'https://issuer.example.com',
        'jti': 'token-1',
        'exp': 1893456000,
        'iat': 1893452400,
        'nbf': 1893452400,
      });

      expect(introspection.active, isTrue);
      expect(introspection.scopes, {'read', 'write'});
      expect(introspection.clientId, 'client-123');
      expect(introspection.username, 'alice');
      expect(introspection.subject, 'user-1');
      expect(introspection.audience, ['orders-api', 'billing-api']);
      expect(introspection.issuer, 'https://issuer.example.com');
      expect(introspection.tokenId, 'token-1');
      expect(introspection.expiresAt, isNotNull);
      expect(introspection.issuedAt, isNotNull);
      expect(introspection.notBefore, isNotNull);
    });

    test('an omitted active member is inactive', () {
      expect(
        OAuth2TokenIntrospection.fromJson(const {'scope': 'read'}).active,
        isFalse,
      );
    });

    test('maps scopes and roles to authorities', () {
      final introspection = OAuth2TokenIntrospection.fromJson({
        'active': true,
        'scope': 'read write',
        'roles': ['ROLE_ADMIN'],
      });

      final authorities = introspection
          .authorities()
          .map((authority) => authority.obtainAuthority())
          .toSet();

      expect(authorities, {'SCOPE_read', 'SCOPE_write', 'ROLE_ADMIN'});
    });

    test('honours a custom scope prefix', () {
      final introspection = OAuth2TokenIntrospection.fromJson({
        'active': true,
        'scope': 'read',
      });

      expect(
        introspection
            .authorities(scopeAuthorityPrefix: 'PERM_')
            .single
            .obtainAuthority(),
        'PERM_read',
      );
    });

    test('detects expiry with clock skew', () {
      final introspection = OAuth2TokenIntrospection(
        active: true,
        expiresAt: DateTime.utc(2026, 1, 1, 12),
      );

      expect(introspection.isExpired(now: DateTime.utc(2026, 1, 1, 13)),
          isTrue);
      expect(
        introspection.isExpired(
          now: DateTime.utc(2026, 1, 1, 12, 0, 10),
          clockSkew: const Duration(seconds: 30),
        ),
        isFalse,
      );
      expect(
        OAuth2TokenIntrospection(active: true)
            .isExpired(now: DateTime.utc(2100)),
        isFalse,
      );
    });
  });

  group('DefaultOpaqueTokenIntrospector', () {
    final introspectionUri = Uri.parse('https://issuer.example.com/introspect');

    test('posts the token with HTTP Basic authentication', () async {
      late http.Request captured;
      final introspector = DefaultOpaqueTokenIntrospector(
        introspectionUri: introspectionUri,
        clientId: 'client-123',
        clientSecret: 'secret',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode({'active': true}), 200);
        }),
      );

      final result = await introspector.introspect('opaque');

      expect(result.active, isTrue);
      expect(captured.method, 'POST');
      expect(captured.url, introspectionUri);
      expect(Uri.splitQueryString(captured.body)['token'], 'opaque');
      final expected = base64.encode(utf8.encode('client-123:secret'));
      expect(captured.headers['authorization'], 'Basic $expected');
    });

    test('sends client_id in the body when there is no secret', () async {
      late http.Request captured;
      final introspector = DefaultOpaqueTokenIntrospector(
        introspectionUri: introspectionUri,
        clientId: 'public-client',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode({'active': true}), 200);
        }),
      );

      await introspector.introspect('opaque');

      expect(Uri.splitQueryString(captured.body)['client_id'], 'public-client');
      expect(captured.headers.containsKey('authorization'), isFalse);
    });

    test('rejects an empty token before any request', () async {
      var called = false;
      final introspector = DefaultOpaqueTokenIntrospector(
        introspectionUri: introspectionUri,
        clientId: 'client',
        httpClient: MockClient((request) async {
          called = true;
          return http.Response('{}', 200);
        }),
      );

      await expectLater(
        introspector.introspect(''),
        throwsA(isA<BadCredentialsException>()),
      );
      expect(called, isFalse);
    });

    test('translates a non-2xx answer', () async {
      final introspector = DefaultOpaqueTokenIntrospector(
        introspectionUri: introspectionUri,
        clientId: 'client',
        httpClient: MockClient((request) async => http.Response('', 401)),
      );

      await expectLater(
        introspector.introspect('opaque'),
        throwsA(isA<OAuth2AuthorizationException>()),
      );
    });

    test('translates an unreadable body', () async {
      final introspector = DefaultOpaqueTokenIntrospector(
        introspectionUri: introspectionUri,
        clientId: 'client',
        httpClient:
            MockClient((request) async => http.Response('not json', 200)),
      );

      await expectLater(
        introspector.introspect('opaque'),
        throwsA(isA<OAuth2AuthorizationException>()),
      );
    });

    test('fromRegistration requires an introspection endpoint', () {
      final registration = OAuth2ClientRegistration(
        registrationId: 'github',
        clientId: 'c',
        clientSecret: 's',
        redirectUri: Uri.parse('https://app.example.com/callback'),
        provider: OAuth2ProviderConfiguration.github(),
      );

      expect(
        () => DefaultOpaqueTokenIntrospector.fromRegistration(registration),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('OpaqueTokenAuthenticationProvider', () {
    test('authenticates an active token', () async {
      final introspector = _FakeIntrospector(
        OAuth2TokenIntrospection.fromJson({
          'active': true,
          'scope': 'read',
          'sub': 'alice',
        }),
      );
      final provider = OpaqueTokenAuthenticationProvider(
        introspector: introspector,
      );

      final result = await provider.authenticate(
        OpaqueTokenAuthenticationToken.unauthenticated('opaque'),
      );

      expect(introspector.seenToken, 'opaque');
      expect(result, isA<OpaqueTokenAuthenticationToken>());
      final authenticated = result! as OpaqueTokenAuthenticationToken;
      expect(authenticated.isAuthenticated(), isTrue);
      expect(authenticated.obtainName(), 'alice');
      expect(
        authenticated.authorities.map((authority) => authority.obtainAuthority()),
        contains('SCOPE_read'),
      );
    });

    test('rejects an inactive token', () async {
      final provider = OpaqueTokenAuthenticationProvider(
        introspector: _FakeIntrospector(OAuth2TokenIntrospection()),
      );

      await expectLater(
        provider.authenticate(
          OpaqueTokenAuthenticationToken.unauthenticated('opaque'),
        ),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('rejects an expired token', () async {
      final provider = OpaqueTokenAuthenticationProvider(
        introspector: _FakeIntrospector(
          OAuth2TokenIntrospection(
            active: true,
            expiresAt: DateTime.utc(2000),
          ),
        ),
      );

      await expectLater(
        provider.authenticate(
          OpaqueTokenAuthenticationToken.unauthenticated('opaque'),
        ),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('rejects an empty token', () async {
      final provider = OpaqueTokenAuthenticationProvider(
        introspector: _FakeIntrospector(OAuth2TokenIntrospection(active: true)),
      );

      await expectLater(
        provider.authenticate(
          OpaqueTokenAuthenticationToken.unauthenticated(''),
        ),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('supports only opaque tokens', () {
      final provider = OpaqueTokenAuthenticationProvider(
        introspector: _FakeIntrospector(OAuth2TokenIntrospection()),
      );

      expect(
        provider.supports(
          OpaqueTokenAuthenticationToken.unauthenticated('opaque'),
        ),
        isTrue,
      );
      expect(
        provider.supports(JwtAuthenticationToken.unauthenticated('jwt')),
        isFalse,
      );
    });

    test('declines an unsupported authentication', () async {
      final provider = OpaqueTokenAuthenticationProvider(
        introspector: _FakeIntrospector(OAuth2TokenIntrospection()),
      );

      expect(
        await provider.authenticate(
          JwtAuthenticationToken.unauthenticated('jwt'),
        ),
        isNull,
      );
    });

    test('equality excludes the raw token', () {
      final first =
          OpaqueTokenAuthenticationToken.unauthenticated('one');
      final second =
          OpaqueTokenAuthenticationToken.unauthenticated('two');

      expect(first, second);
    });
  });
}
