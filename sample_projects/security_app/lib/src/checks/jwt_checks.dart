// ignore_for_file: constant_identifier_names

import 'dart:convert';

import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';

import 'check.dart';

/// Checks JWT/JWS/JWE codecs, the token provider, JWKS lookup and validators.
class JwtChecks implements CheckGroup {
  static const String SECRET = 'a-very-long-test-secret-for-hmac-signing';
  static const String ISSUER = 'https://issuer.security-app.test';
  static const String AUDIENCE = 'security-app';

  JwtSecretKey obtainKey() => JwtSecretKey.fromString(SECRET);

  @override
  String obtainName() => 'JWT, JWS, JWE and validators';

  @override
  Future<void> run(CheckRunner runner) async {
    await _claims(runner);
    await _codecs(runner);
    await _tokenProvider(runner);
    await _jwk(runner);
    await _validators(runner);
  }

  Future<void> _claims(CheckRunner runner) async {
    await runner.check('JwtClaimsSet exposes typed accessors', () {
      final exp = DateTime.now().toUtc().add(const Duration(minutes: 5));
      final claims = JwtClaimsSet({
        'sub': 'alice',
        'iss': ISSUER,
        'aud': AUDIENCE,
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
        'roles': ['USER'],
      });
      runner.ensure(claims.obtainSubject() == 'alice', 'subject');
      runner.ensure(claims.obtainIssuer() == ISSUER, 'issuer');
      runner.ensure(claims.obtainAudience().single == AUDIENCE, 'single audience normalized to a list');
      runner.ensure(!claims.isExpired(), 'not expired');
      runner.ensure(claims.getClaim<List>('roles') != null, 'custom claim');
      runner.ensure(claims.getClaim<int>('sub') == null, 'wrong type yields null');
      runner.ensure(
        JwtClaimsSet({'sub': 'alice'}) == JwtClaimsSet({'sub': 'alice'}),
        'value equality',
      );
    });
  }

  Future<void> _codecs(CheckRunner runner) async {
    await runner.check('DartJwtEncoder and DartJwtDecoder round-trip HS256', () async {
      final encoder = DartJwtEncoder(signingKey: obtainKey(), issuer: ISSUER);
      final decoder = DartJwtDecoder.withKey(obtainKey(), allowedAlgorithms: const {JwsAlgorithms.HS256});
      final token = encoder.encode(JwtClaimsSet({'sub': 'alice'}), expiresIn: const Duration(minutes: 1));
      final claims = await decoder.decode(token);
      runner.ensure(claims.obtainSubject() == 'alice', 'subject survives');
      runner.ensure(claims.obtainIssuer() == ISSUER, 'issuer injected');
    });

    await runner.check('DartJwtDecoder rejects a tampered signature', () async {
      final encoder = DartJwtEncoder(signingKey: obtainKey());
      final decoder = DartJwtDecoder.withKey(obtainKey(), allowedAlgorithms: const {JwsAlgorithms.HS256});
      final token = encoder.encode(JwtClaimsSet({'sub': 'alice'}));
      final parts = token.split('.');
      final tampered = '${parts[0]}.${parts[1]}.${JwtBase64Url.encode(utf8.encode('forged'))}';
      try {
        await decoder.decode(tampered);
        runner.ensure(false, 'tampering must be rejected');
      } on AuthenticationException {
        // Expected.
      }
    });

    await runner.check('DartJweEncoder and DartJweDecoder round-trip DIR/A256GCM', () async {
      final key = JwtSecretKey.fromString('01234567890123456789012345678901');
      final encoder = DartJweEncoder(encryptionKey: key, algorithm: JweAlgorithms.DIR);
      final decoder = DartJweDecoder.withKey(
        key,
        allowedKeyManagementAlgorithms: const {JweAlgorithms.DIR},
      );
      final token = encoder.encode(utf8.encode('top secret payload'));
      runner.ensure(token.split('.').length == 5, 'JWE has five segments');
      final plaintext = await decoder.decode(token);
      runner.ensure(utf8.decode(plaintext) == 'top secret payload', 'plaintext survives');
    });

    await runner.check('JwtBase64Url round-trips bytes and integers', () {
      final bytes = utf8.encode('hello?');
      runner.ensure(JwtBase64Url.decode(JwtBase64Url.encode(bytes)).join(',') == bytes.join(','), 'byte round-trip');
      final value = BigInt.parse('123456789012345678901234567890');
      runner.ensure(JwtBase64Url.decodeInteger(JwtBase64Url.encodeInteger(value)) == value, 'integer round-trip');
    });
  }

  Future<void> _tokenProvider(CheckRunner runner) async {
    final provider = JwtTokenProvider.hmac(
      secret: SECRET,
      issuer: ISSUER,
      audience: AUDIENCE,
    );

    await runner.check('JwtTokenProvider issues and verifies access tokens', () async {
      final token = provider.generateAccessToken(subject: 'alice', roles: ['USER', 'ADMIN']);
      final claims = await provider.verifyToken(token);
      runner.ensure(claims.obtainSubject() == 'alice', 'subject');
      runner.ensure(claims.getClaim<String>('type') == JwtTokenProvider.ACCESS_TOKEN_TYPE, 'access type');
      final authorities = provider.extractAuthorities(claims).map((a) => a.obtainAuthority()).toSet();
      runner.ensure(authorities.containsAll({'USER', 'ADMIN'}), 'roles extracted');
    });

    await runner.check('JwtTokenProvider authenticates a bearer access token', () async {
      final token = provider.generateAccessToken(subject: 'alice', roles: ['USER']);
      final authentication = await provider.authenticate(JwtAuthenticationToken.unauthenticated(token));
      runner.ensure(authentication != null && authentication.isAuthenticated(), 'returns a trusted token');
      runner.ensure(authentication!.obtainName() == 'alice', 'principal is the subject');
    });

    await runner.check('JwtTokenProvider issues refresh tokens', () async {
      final refresh = provider.generateRefreshToken(subject: 'alice');
      final claims = await provider.verifyToken(refresh);
      runner.ensure(claims.getClaim<String>('type') == JwtTokenProvider.REFRESH_TOKEN_TYPE, 'refresh type');
    });

    await runner.check('JwtTokenProvider refuses a refresh token as authentication', () async {
      final refresh = provider.generateRefreshToken(subject: 'alice');
      try {
        await provider.authenticate(JwtAuthenticationToken.unauthenticated(refresh));
        runner.ensure(false, 'refresh must not authenticate');
      } on BadCredentialsException {
        // Expected.
      }
    });

    await runner.check('JwtTokenProvider rejects a wrong token', () async {
      try {
        await provider.verifyToken('not.a.token');
        runner.ensure(false, 'malformed token must be rejected');
      } on AuthenticationException {
        // Expected.
      }
    });
  }

  Future<void> _jwk(CheckRunner runner) async {
    final secret = utf8.encode(SECRET);
    final jwk = Jwk.fromJson({
      'kty': 'oct',
      'kid': 'k1',
      'alg': 'HS256',
      'k': JwtBase64Url.encode(secret),
    });

    await runner.check('Jwk parses an oct key', () {
      runner.ensure(jwk.obtainKty() == 'oct', 'key type');
      runner.ensure(jwk.obtainKid() == 'k1', 'key id');
      runner.ensure(jwk.canVerify(JwsAlgorithms.HS256), 'can verify HS256');
      runner.ensure(!jwk.canVerify(JwsAlgorithms.RS256), 'cannot verify RS256');
      runner.ensure(jwk.isUsable(), 'usable');
    });

    await runner.check('StaticJwkSetSource resolves by kid', () async {
      final source = StaticJwkSetSource({'k1': jwk});
      runner.ensure((await source.resolveKey('k1')) == jwk, 'known kid');
      runner.ensure((await source.resolveKey('missing')) == null, 'unknown kid');
      runner.ensure((await source.resolveKeys(null)).length == 1, 'all keys');
    });

    await runner.check('DartJwtDecoder verifies a JWKS-signed token', () async {
      final encoder = DartJwtEncoder(signingKey: JwtSecretKey.fromString(SECRET));
      final decoder = DartJwtDecoder.withJwkSet(
        StaticJwkSetSource({'k1': jwk}),
        allowedAlgorithms: const {JwsAlgorithms.HS256},
      );
      final token = encoder.encode(JwtClaimsSet({'sub': 'alice'}), expiresIn: const Duration(minutes: 1), keyId: 'k1');
      final claims = await decoder.decode(token);
      runner.ensure(claims.obtainSubject() == 'alice', 'verified through the JWK source');
    });
  }

  Future<void> _validators(CheckRunner runner) async {
    await runner.check('Validator chain reports timestamp, issuer and audience errors', () {
      final chain = DelegatingOAuth2TokenValidator<JwtClaimsSet>([
        const JwtTimestampValidator(),
        JwtIssuerValidator([ISSUER]),
        JwtAudienceValidator([AUDIENCE]),
      ]);
      final expired = JwtClaimsSet({
        'exp': DateTime.now().toUtc().subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
        'iss': 'https://wrong.test',
        'aud': 'other',
      });
      final result = chain.validate(expired);
      runner.ensure(result.hasErrors(), 'errors are reported');
      runner.ensure(result.errors.length >= 3, 'every failing validator contributed');

      final valid = JwtClaimsSet({
        'exp': DateTime.now().toUtc().add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000,
        'iss': ISSUER,
        'aud': AUDIENCE,
      });
      runner.ensure(!chain.validate(valid).hasErrors(), 'a valid token has no errors');
    });

    await runner.check('JwtValidator enforces issuer and audience end to end', () async {
      final validator = JwtValidator(expectedIssuer: ISSUER, expectedAudience: AUDIENCE);
      final encoder = DartJwtEncoder(signingKey: obtainKey(), issuer: ISSUER);
      final decoder = DartJwtDecoder.withKey(obtainKey(), validator: validator, allowedAlgorithms: const {JwsAlgorithms.HS256});
      final valid = encoder.encode(JwtClaimsSet({'sub': 'alice', 'aud': AUDIENCE}), expiresIn: const Duration(minutes: 1));
      runner.ensure((await decoder.decode(valid)).obtainSubject() == 'alice', 'valid token accepted');

      final wrongAudience = encoder.encode(
        JwtClaimsSet({'sub': 'alice', 'aud': 'someone-else'}),
        expiresIn: const Duration(minutes: 1),
      );
      try {
        await decoder.decode(wrongAudience);
        runner.ensure(false, 'wrong audience must be rejected');
      } on AuthenticationException {
        // Expected.
      }
    });

    await runner.check('Algorithm confusion is rejected', () async {
      final encoder = DartJwtEncoder(signingKey: obtainKey());
      final token = encoder.encode(JwtClaimsSet({'sub': 'alice'}), expiresIn: const Duration(minutes: 1));
      final decoder = DartJwtDecoder.withKey(obtainKey(), allowedAlgorithms: const {JwsAlgorithms.HS384});
      try {
        await decoder.decode(token);
        runner.ensure(false, 'an HS256 token must not pass an HS384-only decoder');
      } on AuthenticationException {
        // Expected.
      }

      final noneHeader = JwtBase64Url.encode(utf8.encode(jsonEncode({'alg': 'none', 'typ': 'JWT'})));
      final payload = JwtBase64Url.encode(utf8.encode(jsonEncode({'sub': 'alice'})));
      final forged = '$noneHeader.$payload.${JwtBase64Url.encode(utf8.encode('sig'))}';
      try {
        await decoder.decode(forged);
        runner.ensure(false, 'an alg=none token must be rejected');
      } on AuthenticationException {
        // Expected.
      }
    });
  }
}
