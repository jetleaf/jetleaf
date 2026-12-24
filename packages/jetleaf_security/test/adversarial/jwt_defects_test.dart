import 'dart:convert';

import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:test/test.dart';

/// Adversarial tests for the JWT hardening wave, the seeded defects.
void main() {
  const secret = 'adversarial-test-secret-key-at-least-32-bytes!';

  String segment(Object value) =>
      JwtBase64Url.encode(utf8.encode(jsonEncode(value)));

  String sign(Map<String, Object?> header, Map<String, Object?> payload) {
    final signingInput = '${segment(header)}.${segment(payload)}';
    final signature = JwtCrypto.signHmac(
      JwsAlgorithms.HS256,
      utf8.encode(secret),
      utf8.encode(signingInput),
    );
    return '$signingInput.${JwtBase64Url.encode(signature)}';
  }

  group('JWT defects', () {
    test('configured audience is emitted on issued access tokens', () async {
      final provider = JwtTokenProvider.hmac(
        secret: secret,
        audience: 'jetleaf-api',
      );

      final token = provider.generateAccessToken(subject: 'alice');
      final claims = await provider.verifyToken(token);

      expect(claims.obtainAudience(), contains('jetleaf-api'));
    });

    test('a refresh token cannot be used as an authentication credential',
        () async {
      final provider = JwtTokenProvider.hmac(secret: secret);
      final refreshToken = provider.generateRefreshToken(subject: 'alice');

      expect(
        () => provider.authenticate(
          JwtAuthenticationToken.unauthenticated(refreshToken),
        ),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('token_type_missing_is_rejected', () async {
      final provider = JwtTokenProvider.hmac(secret: secret);
      final token = provider.encoder.encode(
        JwtClaimsSet({'sub': 'alice'}),
        expiresIn: const Duration(minutes: 1),
      );

      expect(
        () => provider.authenticate(JwtAuthenticationToken.unauthenticated(token)),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('an id_token is not accepted as an access token', () async {
      final provider = JwtTokenProvider.hmac(secret: secret);
      final token = provider.encoder.encode(
        JwtClaimsSet({'sub': 'alice', 'type': 'id_token'}),
        expiresIn: const Duration(minutes: 1),
      );

      expect(
        () => provider.authenticate(JwtAuthenticationToken.unauthenticated(token)),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('additional claims cannot override reserved claims', () async {
      final provider = JwtTokenProvider.hmac(secret: secret);
      final token = provider.generateAccessToken(
        subject: 'alice',
        additionalClaims: {'type': 'refresh', 'sub': 'mallory'},
      );
      final claims = await provider.verifyToken(token);

      expect(claims.obtainSubject(), equals('alice'));
      expect(claims.getClaim<String>('type'), equals(JwtTokenProvider.ACCESS_TOKEN_TYPE));
    });

    test('a token with a future iat is rejected', () {
      final validator = JwtValidator();
      final futureIat = DateTime.now().toUtc().add(const Duration(hours: 1));
      final claims = JwtClaimsSet({
        'sub': 'alice',
        'exp': DateTime.now().toUtc().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
        'iat': futureIat.millisecondsSinceEpoch ~/ 1000,
      });

      final result = validator.validate(claims);
      expect(result.hasErrors(), isTrue);
      expect(
        result.errors.map((error) => error.description),
        contains(contains('iat')),
      );
    });

    test('a token without exp is rejected when expiration is required', () {
      final claims = JwtClaimsSet({'sub': 'alice'});
      final result = JwtValidator().validate(claims);

      expect(result.hasErrors(), isTrue);
      expect(
        result.errors.map((error) => error.description),
        contains(contains('exp')),
      );
    });

    test('multiple_audiences_supported', () {
      final claims = JwtClaimsSet({
        'aud': ['orders-api', 'billing-api'],
      });

      expect(
        JwtAudienceValidator(['billing-api']).validate(claims).hasErrors(),
        isFalse,
      );
      expect(
        JwtAudienceValidator(['billing-api'], requireAudience: true)
            .validate(claims)
            .hasErrors(),
        isFalse,
      );
    });

    test('wrong audience is rejected', () {
      final claims = JwtClaimsSet({'aud': 'other-api'});

      expect(
        JwtAudienceValidator(['orders-api']).validate(claims).hasErrors(),
        isTrue,
      );
    });

    test('requireAudience rejects a token without aud', () {
      final claims = JwtClaimsSet({'sub': 'alice'});

      expect(
        JwtAudienceValidator(const [], requireAudience: true)
            .validate(claims)
            .hasErrors(),
        isTrue,
      );
    });

    test('requireIssuer rejects a token without iss', () {
      final claims = JwtClaimsSet({'sub': 'alice'});

      expect(
        JwtIssuerValidator(const [], requireIssuer: true)
            .validate(claims)
            .hasErrors(),
        isTrue,
      );
    });

    test('clock_skew_boundaries', () {
      final now = DateTime.utc(2030, 1, 1);
      const skew = Duration(seconds: 30);
      final validator = JwtTimestampValidator(clockSkew: skew, requireExpiration: false);

      DateTime atBoundary(Duration offset) => now.subtract(skew).add(offset);
      JwtClaimsSet withExp(DateTime exp) => JwtClaimsSet({
            'exp': exp.millisecondsSinceEpoch ~/ 1000,
          });

      // exp + skew == now: still valid, the comparison is strict.
      expect(validator.validate(withExp(atBoundary(Duration.zero)), now: now).hasErrors(), isFalse);
      // exp + skew is one second before now: expired.
      expect(
        validator.validate(withExp(atBoundary(const Duration(seconds: -1))), now: now).hasErrors(),
        isTrue,
      );

      // nbf - skew == now: already valid.
      final nbf = now.add(skew);
      expect(
        validator.validate(
          JwtClaimsSet({'nbf': nbf.millisecondsSinceEpoch ~/ 1000}),
          now: now,
        ).hasErrors(),
        isFalse,
      );
      expect(
        validator.validate(
          JwtClaimsSet({'nbf': nbf.add(const Duration(seconds: 1)).millisecondsSinceEpoch ~/ 1000}),
          now: now,
        ).hasErrors(),
        isTrue,
      );
    });

    test('rs256_to_hs256_confusion_rejected', () async {
      final encoder = DartJwtEncoder(
        signingKey: JwtSecretKey.fromString(secret),
        algorithm: JwsAlgorithms.HS256,
      );
      final token = encoder.encode(JwtClaimsSet({'sub': 'alice'}));

      // An RSA decoder must never accept an HMAC header, even if a caller
      // explicitly allows the HMAC decision to reach the key.
      final decoder = DartJwtDecoder.withKey(
        JwtRsaKey(n: BigInt.one, e: BigInt.from(65537)),
      );
      await expectLater(decoder.decode(token), throwsA(isA<AuthenticationException>()));
    });

    test('tampered_payload_rejected', () async {
      final provider = JwtTokenProvider.hmac(secret: secret);
      final token = provider.generateAccessToken(subject: 'alice');
      final parts = token.split('.');
      final payload = jsonDecode(utf8.decode(JwtBase64Url.decode(parts[1]))) as Map<String, dynamic>
        ..['sub'] = 'mallory';
      final tampered = '${parts[0]}.${segment(payload)}.${parts[2]}';

      await expectLater(
        provider.verifyToken(tampered),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('crit header naming an unknown parameter is rejected', () async {
      final token = sign(
        {'alg': 'HS256', 'typ': 'JWT', 'crit': ['exp']},
        {'sub': 'alice', 'exp': DateTime.now().toUtc().add(const Duration(minutes: 1)).millisecondsSinceEpoch ~/ 1000},
      );
      final decoder = DartJwtDecoder.withKey(JwtSecretKey.fromString(secret));

      await expectLater(decoder.decode(token), throwsA(isA<AuthenticationException>()));
    });

    test('unencoded payload (b64: false) is rejected', () async {
      final token = sign(
        {'alg': 'HS256', 'b64': false, 'crit': ['b64']},
        {'sub': 'alice'},
      );
      final decoder = DartJwtDecoder.withKey(JwtSecretKey.fromString(secret));

      await expectLater(decoder.decode(token), throwsA(isA<AuthenticationException>()));
    });

    test('an unexpected typ header is rejected', () async {
      final token = sign(
        {'alg': 'HS256', 'typ': 'not-a-jwt'},
        {'sub': 'alice'},
      );
      final decoder = DartJwtDecoder.withKey(JwtSecretKey.fromString(secret));

      await expectLater(decoder.decode(token), throwsA(isA<AuthenticationException>()));
    });

    test('an EC key with an HMAC header is rejected without throwing a core error',
        () async {
      final encoder = DartJwtEncoder(
        signingKey: JwtSecretKey.fromString(secret),
        algorithm: JwsAlgorithms.HS256,
      );
      final token = encoder.encode(JwtClaimsSet({'sub': 'alice'}));
      final decoder = DartJwtDecoder.withKey(
        JwtEcKey(crv: 'P-256', x: BigInt.one, y: BigInt.one),
        allowedAlgorithms: {JwsAlgorithms.HS256},
      );

      await expectLater(decoder.decode(token), throwsA(isA<AuthenticationException>()));
    });

    test('an off-curve EC point fails verification instead of throwing', () {
      final signature = List<int>.filled(64, 0);
      expect(
        JwtCrypto.verifyEc(
          JwsAlgorithms.ES256,
          x: BigInt.one,
          y: BigInt.one,
          data: const [1, 2, 3],
          signature: signature,
        ),
        isFalse,
      );
    });

    test('validation errors do not disclose configured issuers or audiences', () {
      final validator = JwtValidator(
        expectedIssuer: 'https://secret-issuer.example',
        expectedAudience: 'secret-audience',
      );
      final result = validator.validate(
        JwtClaimsSet({'iss': 'https://attacker.example', 'aud': 'attacker-audience'}),
      );

      expect(result.hasErrors(), isTrue);
      for (final error in result.errors) {
        expect(error.description, isNot(contains('secret-issuer')));
        expect(error.description, isNot(contains('secret-audience')));
      }
    });
  });
}
