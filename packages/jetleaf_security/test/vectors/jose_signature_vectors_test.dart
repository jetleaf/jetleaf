import 'dart:convert';

import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/jwt.dart';
import 'package:test/test.dart';

import './jose_fixtures.dart';

void main() {
  group('RSA-PSS (PS256/PS384/PS512)', () {
    final key = rsaKey();
    final input = utf8.encode('the signing input');

    for (final algorithm in JwsAlgorithms.rsaPss) {
      test('$algorithm signs and verifies', () {
        final signature = JwtCrypto.signRsaPss(
          algorithm,
          n: key.n!,
          d: key.d!,
          p: key.p!,
          q: key.q!,
          data: input,
        );
        expect(
          JwtCrypto.verifyRsaPss(
            algorithm,
            n: key.n!,
            e: key.e!,
            data: input,
            signature: signature,
          ),
          isTrue,
        );
      });
    }

    test('a modified signature fails closed', () {
      final signature = JwtCrypto.signRsaPss(
        JwsAlgorithms.ps256,
        n: key.n!,
        d: key.d!,
        p: key.p!,
        q: key.q!,
        data: input,
      );
      signature[0] ^= 0x01;
      expect(
        JwtCrypto.verifyRsaPss(
          JwsAlgorithms.ps256,
          n: key.n!,
          e: key.e!,
          data: input,
          signature: signature,
        ),
        isFalse,
      );
    });

    test('a different message fails closed', () {
      final signature = JwtCrypto.signRsaPss(
        JwsAlgorithms.ps256,
        n: key.n!,
        d: key.d!,
        p: key.p!,
        q: key.q!,
        data: input,
      );
      expect(
        JwtCrypto.verifyRsaPss(
          JwsAlgorithms.ps256,
          n: key.n!,
          e: key.e!,
          data: utf8.encode('another message'),
          signature: signature,
        ),
        isFalse,
      );
    });

    test('a PKCS#1 identifier is rejected by the PSS primitive', () {
      expect(
        () => JwtCrypto.signRsaPss(
          JwsAlgorithms.rs256,
          n: key.n!,
          d: key.d!,
          p: key.p!,
          q: key.q!,
          data: input,
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('the algorithm families separate PKCS#1 from PSS', () {
      expect(JwsAlgorithms.rsa, isNot(contains(JwsAlgorithms.ps256)));
      expect(JwsAlgorithms.rsaPss, contains(JwsAlgorithms.ps256));
      expect(JwsAlgorithms.rsaAll, containsAll(JwsAlgorithms.rsa));
      expect(JwsAlgorithms.rsaAll, containsAll(JwsAlgorithms.rsaPss));
      expect(JwsAlgorithms.asymmetric, contains(JwsAlgorithms.ps512));
    });

    test('an RSA JWK can verify PS256', () {
      final jwk = Jwk.fromJson({'kty': 'RSA', 'n': rsaN, 'e': rsaE});
      expect(jwk.canVerify(JwsAlgorithms.ps256), isTrue);
      expect(jwk.canVerify(JwsAlgorithms.ps512), isTrue);
    });

    test('the encoder and decoder round-trip PS256', () async {
      final encoder = DartJwtEncoder(signingKey: key, algorithm: JwsAlgorithms.ps256);
      final token = encoder.encode(
        JwtClaimsSet({'sub': 'alice'}),
        expiresIn: const Duration(minutes: 5),
      );
      final decoder = DartJwtDecoder.withKey(
        JwtRsaKey(n: key.n, e: key.e),
      );
      final claims = await decoder.decode(token);
      expect(claims.subject, equals('alice'));
    });
  });

  group('ES256K (secp256k1)', () {
    final input = utf8.encode('the signing input');

    test('signs and verifies on secp256k1', () {
      final signature = JwtCrypto.signEc(
        JwsAlgorithms.es256k,
        d: secp256k1D,
        data: input,
      );
      expect(signature, hasLength(64));
      expect(
        JwtCrypto.verifyEc(
          JwsAlgorithms.es256k,
          x: secp256k1X,
          y: secp256k1Y,
          data: input,
          signature: signature,
        ),
        isTrue,
      );
    });

    test('a modified signature fails closed', () {
      final signature = JwtCrypto.signEc(
        JwsAlgorithms.es256k,
        d: secp256k1D,
        data: input,
      );
      signature[0] ^= 0x01;
      expect(
        JwtCrypto.verifyEc(
          JwsAlgorithms.es256k,
          x: secp256k1X,
          y: secp256k1Y,
          data: input,
          signature: signature,
        ),
        isFalse,
      );
    });

    test('the curve mapping is secp256k1', () {
      expect(JwsAlgorithms.ecCurve(JwsAlgorithms.es256k), equals('secp256k1'));
      expect(JwsAlgorithms.ec, contains(JwsAlgorithms.es256k));
    });

    test('a P-256 key cannot verify ES256K', () {
      final key = JwtEcKey(
        crv: 'P-256',
        x: BigInt.one,
        y: BigInt.one,
      );
      expect(key.canVerify(JwsAlgorithms.es256k), isFalse);
    });

    test('a secp256k1 JWK is only usable for ES256K', () {
      final jwk = Jwk.fromJson({
        'kty': 'EC',
        'crv': 'secp256k1',
        'x': JwtBase64Url.encodeInteger(secp256k1X),
        'y': JwtBase64Url.encodeInteger(secp256k1Y),
      });
      expect(jwk.canVerify(JwsAlgorithms.es256k), isTrue);
      expect(jwk.canVerify(JwsAlgorithms.es256), isFalse);
    });

    test('the encoder and decoder round-trip ES256K', () async {
      final encoder = DartJwtEncoder(
        signingKey: JwtEcKey(crv: 'secp256k1', d: secp256k1D),
        algorithm: JwsAlgorithms.es256k,
      );
      final token = encoder.encode(
        JwtClaimsSet({'sub': 'alice'}),
        expiresIn: const Duration(minutes: 5),
      );
      final decoder = DartJwtDecoder.withKey(
        JwtEcKey(crv: 'secp256k1', x: secp256k1X, y: secp256k1Y),
      );
      final claims = await decoder.decode(token);
      expect(claims.subject, equals('alice'));
    });
  });
}
