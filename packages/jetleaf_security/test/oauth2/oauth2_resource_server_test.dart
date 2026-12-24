import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:test/test.dart';

void main() {
  const secret = 'oauth2-resource-server-test-secret-32-bytes!';
  const kid = 'test-key';
  const issuer = 'https://issuer.example.com';
  const audience = 'orders-api';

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

  OAuth2ResourceServer server() => OAuth2ResourceServer(
        jwtDecoder: DartJwtDecoder.withJwkSet(
          jwks,
          allowedAlgorithms: JwsAlgorithms.HMAC,
          validator: JwtValidator(
            expectedIssuer: issuer,
            expectedAudience: audience,
          ),
        ),
      );

  String sign(Map<String, Object?> claims) => encoder.encode(
        JwtClaimsSet({
          'sub': 'alice',
          'iss': issuer,
          'aud': audience,
          'exp': expiresAt,
          ...claims,
        }),
        keyId: kid,
      );

  group('OAuth2ResourceServer authority extraction', () {
    final resourceServer = server();

    Set<String> authorities(Map<String, Object?> claims) => resourceServer
        .extractAuthorities(JwtClaimsSet(claims))
        .map((authority) => authority.obtainAuthority())
        .toSet();

    test('an empty scope string does not shadow scp', () {
      expect(
        authorities({'scope': '', 'scp': ['admin']}),
        contains('SCOPE_admin'),
      );
    });

    test('an empty scope list does not shadow a scp string', () {
      expect(
        authorities({'scope': <String>[], 'scp': 'read write'}),
        containsAll(['SCOPE_read', 'SCOPE_write']),
      );
    });

    test('a non-empty scope wins over scp', () {
      final result = authorities({'scope': 'read', 'scp': ['admin']});

      expect(result, contains('SCOPE_read'));
      expect(result, isNot(contains('SCOPE_admin')));
    });

    test('space-separated and list scopes both map', () {
      expect(authorities({'scope': 'read write'}), {'SCOPE_read', 'SCOPE_write'});
      expect(authorities({'scope': ['read', 'write']}), {'SCOPE_read', 'SCOPE_write'});
    });

    test('non-string list entries are ignored', () {
      expect(authorities({'scope': ['read', 1, null]}), {'SCOPE_read'});
    });

    test('roles map without the scope prefix', () {
      expect(authorities({'roles': ['ROLE_ADMIN']}), {'ROLE_ADMIN'});
    });

    test('duplicate authorities collapse', () {
      expect(authorities({'scope': 'read read'}), {'SCOPE_read'});
    });
  });

  group('OAuth2ResourceServer bearer verification', () {
    test('a valid bearer token authenticates with mapped authorities', () async {
      final authentication = await server().authenticateBearer(
        sign({'scope': 'read'}),
      );

      expect(authentication.obtainName(), 'alice');
      expect(
        authentication.authorities.map((authority) => authority.obtainAuthority()),
        contains('SCOPE_read'),
      );
    });

    test('a token from the wrong issuer is rejected', () async {
      await expectLater(
        server().authenticateBearer(sign({'iss': 'https://attacker.example'})),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('a token for the wrong audience is rejected', () async {
      await expectLater(
        server().authenticateBearer(sign({'aud': 'other-api'})),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('an expired token is rejected', () async {
      final expired =
          DateTime.now().toUtc().subtract(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000;

      await expectLater(
        server().authenticateBearer(sign({'exp': expired})),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('an empty bearer token is rejected', () async {
      await expectLater(
        server().authenticateBearer(''),
        throwsA(isA<BadCredentialsException>()),
      );
    });
  });

  group('OAuth2ResourceServer.withJwkSetUri', () {
    final resourceServer = OAuth2ResourceServer.withJwkSetUri(
      Uri.parse('https://issuer.example.com/jwks'),
    );
    final decoder = resourceServer.jwtDecoder as DartJwtDecoder;

    test('uses an explicit asymmetric allowlist', () {
      expect(decoder.allowedAlgorithms, JwsAlgorithms.ASYMMETRIC);
      expect(decoder.allowedAlgorithms.intersection(JwsAlgorithms.HMAC), isEmpty);
    });

    test('requires issuer and audience claims even when unconfigured', () {
      final validator = decoder.validator as JwtValidator;

      expect(validator.requireIssuer, isTrue);
      expect(validator.requireAudience, isTrue);
      expect(validator.requireExpiration, isTrue);
    });
  });
}
