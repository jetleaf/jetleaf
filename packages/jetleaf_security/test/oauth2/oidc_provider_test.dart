import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:test/test.dart';

/// End-to-end provider tests using a local HMAC JWKS. No network is used.
void main() {
  const secret = 'oauth2-provider-test-secret-at-least-32-bytes!';
  const kid = 'test-key';
  const clientId = 'client-123';

  final jwks = StaticJwkSetSource({
    kid: Jwk.fromJson({
      'kty': 'oct',
      'kid': kid,
      'use': 'sig',
      'alg': 'HS256',
      'k': JwtBase64Url.encode(JwtSecretKey.fromString(secret).bytes),
    }),
  });

  final encoder = DartJwtEncoder(
    signingKey: JwtSecretKey.fromString(secret),
    algorithm: JwsAlgorithms.HS256,
  );

  final expiresAt =
      DateTime.now().toUtc().add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000;

  String sign(Map<String, Object?> claims) => encoder.encode(
        JwtClaimsSet({...claims, 'exp': claims['exp'] ?? expiresAt}),
        keyId: kid,
      );

  String hashed(String value) => sha256.convert(utf8.encode(value)).toString();

  group('GoogleOAuth2Provider', () {
    GoogleOAuth2Provider provider() => GoogleOAuth2Provider(
          clientId: clientId,
          jwkSetSource: jwks,
          allowedAlgorithms: JwsAlgorithms.HMAC,
        );

    Map<String, Object?> claims([Map<String, Object?> extra = const {}]) => {
          'sub': 'alice',
          'iss': GoogleOAuth2Provider.ISSUER,
          'aud': clientId,
          ...extra,
        };

    test('a token nonce is rejected when the caller expects none', () async {
      final idToken = sign(claims({'nonce': 'server-nonce'}));

      await expectLater(
        provider().authenticateIdToken(idToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a missing token nonce is rejected when one is expected', () async {
      final idToken = sign(claims());

      await expectLater(
        provider().authenticateIdToken(idToken, expectedNonce: 'expected'),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a mismatched nonce is rejected', () async {
      final idToken = sign(claims({'nonce': 'other'}));

      await expectLater(
        provider().authenticateIdToken(idToken, expectedNonce: 'expected'),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a matching nonce authenticates', () async {
      final idToken = sign(claims({'nonce': 'expected'}));

      final authentication =
          await provider().authenticateIdToken(idToken, expectedNonce: 'expected');

      expect(authentication.obtainName(), 'alice');
      expect(authentication.isAuthenticated(), isTrue);
    });

    test('a hashed nonce is not accepted', () async {
      final idToken = sign(claims({'nonce': hashed('expected')}));

      await expectLater(
        provider().authenticateIdToken(idToken, expectedNonce: 'expected'),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a multi-audience token without azp is rejected', () async {
      final idToken = sign(claims({'aud': [clientId, 'other']}));

      await expectLater(
        provider().authenticateIdToken(idToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a multi-audience token with a foreign azp is rejected', () async {
      final idToken = sign(claims({'aud': [clientId, 'other'], 'azp': 'other'}));

      await expectLater(
        provider().authenticateIdToken(idToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a multi-audience token with a matching azp authenticates', () async {
      final idToken =
          sign(claims({'aud': [clientId, 'other'], 'azp': clientId}));

      final authentication = await provider().authenticateIdToken(idToken);

      expect(authentication.authorizedClientRegistrationId, 'google');
    });

    test('a string email_verified claim is honored', () async {
      final idToken = sign(claims({'email': 'alice@example.com', 'email_verified': 'true'}));

      final authentication = await provider().authenticateIdToken(idToken);

      expect(authentication.user.emailVerified, isTrue);
    });

    test('a wrong issuer is rejected', () async {
      final idToken = sign(claims({'iss': 'https://accounts.google.com.evil.example'}));

      await expectLater(
        provider().authenticateIdToken(idToken),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('an expired token is rejected', () async {
      final idToken = sign(claims({
        'exp': DateTime.now().toUtc().subtract(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000,
      }));

      await expectLater(
        provider().authenticateIdToken(idToken),
        throwsA(isA<AuthenticationException>()),
      );
    });
  });

  group('AppleOAuth2Provider', () {
    AppleOAuth2Provider provider() => AppleOAuth2Provider(
          clientId: clientId,
          jwkSetSource: jwks,
          allowedAlgorithms: JwsAlgorithms.HMAC,
        );

    Map<String, Object?> claims([Map<String, Object?> extra = const {}]) => {
          'sub': 'alice',
          'iss': AppleOAuth2Provider.ISSUER,
          'aud': clientId,
          ...extra,
        };

    test('the SHA-256 hashed nonce Apple echoes is accepted', () async {
      final idToken = sign(claims({'nonce': hashed('expected')}));

      final authentication =
          await provider().authenticateIdToken(idToken, expectedNonce: 'expected');

      expect(authentication.authorizedClientRegistrationId, 'apple');
    });

    test('a raw nonce is still accepted', () async {
      final idToken = sign(claims({'nonce': 'expected'}));

      final authentication =
          await provider().authenticateIdToken(idToken, expectedNonce: 'expected');

      expect(authentication.obtainName(), 'alice');
    });

    test('a nonce that matches neither form is rejected', () async {
      final idToken = sign(claims({'nonce': hashed('other')}));

      await expectLater(
        provider().authenticateIdToken(idToken, expectedNonce: 'expected'),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a multi-audience token without azp is rejected', () async {
      final idToken = sign(claims({'aud': [clientId, 'other']}));

      await expectLater(
        provider().authenticateIdToken(idToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a foreign azp is rejected even for a single audience', () async {
      final idToken = sign(claims({'azp': 'other'}));

      await expectLater(
        provider().authenticateIdToken(idToken),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('a string email_verified claim is honored', () async {
      final idToken = sign(claims({'email': 'alice@example.com', 'email_verified': 'true'}));

      final authentication = await provider().authenticateIdToken(idToken);

      expect(authentication.user.emailVerified, isTrue);
    });
  });
}
