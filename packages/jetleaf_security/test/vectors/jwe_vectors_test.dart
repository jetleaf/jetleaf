import 'dart:convert';

import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:test/test.dart';

import './jose_fixtures.dart';

List<String> _segments(String token) => token.split('.');

String _replace(String token, int index, String value) {
  final parts = _segments(token);
  parts[index] = value;
  return parts.join('.');
}

void main() {
  group('RFC 3394 AES key wrap vectors', () {
    const kek128 = [
      0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07,
      0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f,
    ];
    const key128 = [
      0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77,
      0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff,
    ];
    const wrapped128 = [
      0x1f, 0xa6, 0x8b, 0x0a, 0x81, 0x12, 0xb4, 0x47,
      0xae, 0xf3, 0x4b, 0xd8, 0xfb, 0x5a, 0x7b, 0x82,
      0x9d, 0x3e, 0x86, 0x23, 0x71, 0xd2, 0xcf, 0xe5,
    ];

    test('128-bit KEK and 128-bit key', () {
      expect(JweCrypto.aesKeyWrap(kek128, key128), equals(wrapped128));
      expect(JweCrypto.aesKeyUnwrap(kek128, wrapped128), equals(key128));
    });

    test('a corrupted wrapped key is rejected', () {
      final corrupted = [...wrapped128]..[0] ^= 0x01;
      expect(
        () => JweCrypto.aesKeyUnwrap(kek128, corrupted),
        throwsA(isA<AuthenticationException>()),
      );
    });
  });

  group('RFC 7516 A.3 A128KW encrypted key', () {
    // The 256-bit CEK from the RFC example, as octets.
    const cek = [
      4, 211, 31, 197, 84, 157, 252, 254, 11, 100, 157, 250, 63, 170, 106,
      206, 107, 124, 212, 45, 111, 107, 9, 219, 200, 177, 0, 240, 143, 156,
      44, 207,
    ];
    final kek = JwtBase64Url.decode('GawgguFyGrWKav7AX4VKUg');
    final encryptedKey =
        JwtBase64Url.decode('6KB707dM9YTIgHtLvtgWQ8mKwboJW3of9locizkDTHzBC2IlrT1oOQ');

    test('unwrap recovers the RFC content encryption key', () {
      expect(JweCrypto.aesKeyUnwrap(kek, encryptedKey), equals(cek));
    });

    test('wrap reproduces the RFC encrypted key', () {
      expect(JweCrypto.aesKeyWrap(kek, cek), equals(encryptedKey));
    });
  });

  group('AES-256-GCM known answer', () {
    // GCM specification test case 16 (AES-256).
    final key = [
      0xfe, 0xff, 0xe9, 0x92, 0x86, 0x65, 0x73, 0x1c,
      0x6d, 0x6a, 0x8f, 0x94, 0x67, 0x30, 0x83, 0x08,
      0xfe, 0xff, 0xe9, 0x92, 0x86, 0x65, 0x73, 0x1c,
      0x6d, 0x6a, 0x8f, 0x94, 0x67, 0x30, 0x83, 0x08,
    ];
    final iv = [
      0xca, 0xfe, 0xba, 0xbe, 0xfa, 0xce, 0xdb, 0xad,
      0xde, 0xca, 0xf8, 0x88,
    ];
    final aad = [
      0xfe, 0xed, 0xfa, 0xce, 0xde, 0xad, 0xbe, 0xef,
      0xfe, 0xed, 0xfa, 0xce, 0xde, 0xad, 0xbe, 0xef,
      0xab, 0xad, 0xda, 0xd2,
    ];
    final plaintext = [
      0xd9, 0x31, 0x32, 0x25, 0xf8, 0x84, 0x06, 0xe5,
      0xa5, 0x59, 0x09, 0xc5, 0xaf, 0xf5, 0x26, 0x9a,
      0x86, 0xa7, 0xa9, 0x53, 0x15, 0x34, 0xf7, 0xda,
      0x2e, 0x4c, 0x30, 0x3d, 0x8a, 0x31, 0x8a, 0x72,
      0x1c, 0x3c, 0x0c, 0x95, 0x95, 0x68, 0x09, 0x53,
      0x2f, 0xcf, 0x0e, 0x24, 0x49, 0xa6, 0xb5, 0x25,
      0xb1, 0x6a, 0xed, 0xf5, 0xaa, 0x0d, 0xe6, 0x57,
      0xba, 0x63, 0x7b, 0x39,
    ];
    final expectedCiphertext = [
      0x52, 0x2d, 0xc1, 0xf0, 0x99, 0x56, 0x7d, 0x07,
      0xf4, 0x7f, 0x37, 0xa3, 0x2a, 0x84, 0x42, 0x7d,
      0x64, 0x3a, 0x8c, 0xdc, 0xbf, 0xe5, 0xc0, 0xc9,
      0x75, 0x98, 0xa2, 0xbd, 0x25, 0x55, 0xd1, 0xaa,
      0x8c, 0xb0, 0x8e, 0x48, 0x59, 0x0d, 0xbb, 0x3d,
      0xa7, 0xb0, 0x8b, 0x10, 0x56, 0x82, 0x88, 0x38,
      0xc5, 0xf6, 0x1e, 0x63, 0x93, 0xba, 0x7a, 0x0a,
      0xbc, 0xc9, 0xf6, 0x62,
    ];
    final expectedTag = [
      0x76, 0xfc, 0x6e, 0xce, 0x0f, 0x4e, 0x17, 0x68,
      0xcd, 0xdf, 0x88, 0x53, 0xbb, 0x2d, 0x55, 0x1b,
    ];

    test('matches the published ciphertext and tag', () {
      final sealed = JweCrypto.encryptGcm(
        cek: key,
        iv: iv,
        aad: aad,
        plaintext: plaintext,
      );
      expect(sealed.ciphertext, equals(expectedCiphertext));
      expect(sealed.tag, equals(expectedTag));
    });

    test('decrypts the published ciphertext', () {
      expect(
        JweCrypto.decryptGcm(
          cek: key,
          iv: iv,
          aad: aad,
          ciphertext: expectedCiphertext,
          tag: expectedTag,
        ),
        equals(plaintext),
      );
    });

    test('a modified tag is rejected', () {
      final tag = [...expectedTag]..[0] ^= 0x01;
      expect(
        () => JweCrypto.decryptGcm(
          cek: key,
          iv: iv,
          aad: aad,
          ciphertext: expectedCiphertext,
          tag: tag,
        ),
        throwsA(isA<AuthenticationException>()),
      );
    });
  });

  group('RSA-OAEP-256', () {
    test('round-trips a content key', () {
      final rsa = rsaKey();
      final message = List<int>.generate(32, (i) => i);
      final ciphertext = JweCrypto.rsaOaepEncrypt(n: rsa.n!, e: rsa.e!, message: message);
      final recovered = JweCrypto.rsaOaepDecrypt(
        n: rsa.n!,
        d: rsa.d!,
        p: rsa.p!,
        q: rsa.q!,
        ciphertext: ciphertext,
      );
      expect(recovered, equals(message));
    });

    test('a corrupted ciphertext is rejected', () {
      final rsa = rsaKey();
      final ciphertext = JweCrypto.rsaOaepEncrypt(
        n: rsa.n!,
        e: rsa.e!,
        message: List<int>.filled(32, 1),
      );
      final corrupted = [...ciphertext]..[ciphertext.length - 1] ^= 0x01;
      expect(
        () => JweCrypto.rsaOaepDecrypt(
          n: rsa.n!,
          d: rsa.d!,
          p: rsa.p!,
          q: rsa.q!,
          ciphertext: corrupted,
        ),
        throwsA(isA<AuthenticationException>()),
      );
    });
  });

  group('Compact JWE round trips', () {
    final plaintext = utf8.encode('Live long and prosper.');

    test('dir + A256GCM', () async {
      final key = JwtSecretKey(List<int>.filled(32, 7));
      final encoder = DartJweEncoder(encryptionKey: key, algorithm: JweAlgorithms.DIR);
      final token = encoder.encode(plaintext, keyId: 'shared');

      final decoder = DartJweDecoder.withKey(
        key,
        allowedKeyManagementAlgorithms: {JweAlgorithms.DIR},
      );
      expect(await decoder.decode(token), equals(plaintext));
      expect(_segments(token), hasLength(5));
      expect(_segments(token)[1], isEmpty);
    });

    test('RSA-OAEP-256 + A256GCM', () async {
      final rsa = rsaKey();
      final encoder = DartJweEncoder(
        encryptionKey: JwtRsaKey(n: rsa.n, e: rsa.e),
        algorithm: JweAlgorithms.RSA_OAEP256,
      );
      final token = encoder.encode(plaintext);

      final decoder = DartJweDecoder.withKey(
        rsa,
        allowedKeyManagementAlgorithms: {JweAlgorithms.RSA_OAEP256},
      );
      expect(await decoder.decode(token), equals(plaintext));
    });

    test('A256KW + A256GCM', () async {
      final key = JwtSecretKey(List<int>.filled(32, 9));
      final encoder = DartJweEncoder(encryptionKey: key, algorithm: JweAlgorithms.A256KW);
      final token = encoder.encode(plaintext);

      final decoder = DartJweDecoder.withKey(
        key,
        allowedKeyManagementAlgorithms: {JweAlgorithms.A256KW},
      );
      expect(await decoder.decode(token), equals(plaintext));
    });

    test('A128KW + A256GCM', () async {
      final key = JwtSecretKey(List<int>.filled(16, 3));
      final encoder = DartJweEncoder(encryptionKey: key, algorithm: JweAlgorithms.A128KW);
      final token = encoder.encode(plaintext);

      final decoder = DartJweDecoder.withKey(
        key,
        allowedKeyManagementAlgorithms: {JweAlgorithms.A128KW},
      );
      expect(await decoder.decode(token), equals(plaintext));
    });

    test('A256KW through a JwkSource', () async {
      final keyBytes = List<int>.filled(32, 9);
      final source = StaticJwkSetSource({
        'kek': Jwk.fromJson({'kty': 'oct', 'kid': 'kek', 'k': JwtBase64Url.encode(keyBytes)}),
      });
      final token = DartJweEncoder(
        encryptionKey: JwtSecretKey(keyBytes),
        algorithm: JweAlgorithms.A256KW,
      ).encode(plaintext, keyId: 'kek');

      final decoder = DartJweDecoder.withJwkSource(
        source,
        allowedKeyManagementAlgorithms: {JweAlgorithms.A256KW},
      );
      expect(await decoder.decode(token), equals(plaintext));
    });

    test('the JWS decoder still rejects a five-segment JWE', () async {
      final token = DartJweEncoder(
        encryptionKey: JwtSecretKey(List<int>.filled(32, 7)),
        algorithm: JweAlgorithms.DIR,
      ).encode(plaintext);
      final decoder = DartJwtDecoder.withKey(JwtSecretKey(List<int>.filled(32, 7)));
      await expectLater(
        decoder.decode(token),
        throwsA(isA<AuthenticationException>()),
      );
    });
  });

  group('Compact JWE rejections', () {
    final plaintext = utf8.encode('secret');
    final key = JwtSecretKey(List<int>.filled(32, 7));
    final encoder = DartJweEncoder(encryptionKey: key, algorithm: JweAlgorithms.DIR);
    final token = encoder.encode(plaintext);
    final decoder = DartJweDecoder.withKey(
      key,
      allowedKeyManagementAlgorithms: {JweAlgorithms.DIR},
    );

    Future<void> expectRejected(String candidate) => expectLater(
          decoder.decode(candidate),
          throwsA(isA<AuthenticationException>()),
        );

    test('four segments are rejected', () async {
      await expectRejected(_segments(token).take(4).join('.'));
    });

    test('six segments are rejected', () async {
      await expectRejected('$token.extra');
    });

    test('a tampered tag is rejected', () async {
      final tag = JwtBase64Url.decode(_segments(token)[4]);
      tag[0] ^= 0x01;
      await expectRejected(_replace(token, 4, JwtBase64Url.encode(tag)));
    });

    test('tampered ciphertext is rejected', () async {
      final ciphertext = JwtBase64Url.decode(_segments(token)[3]);
      ciphertext[0] ^= 0x01;
      await expectRejected(_replace(token, 3, JwtBase64Url.encode(ciphertext)));
    });

    test('a tampered initialization vector is rejected', () async {
      final iv = JwtBase64Url.decode(_segments(token)[2]);
      iv[0] ^= 0x01;
      await expectRejected(_replace(token, 2, JwtBase64Url.encode(iv)));
    });

    test('a tampered protected header is rejected', () async {
      final header = jsonDecode(utf8.decode(JwtBase64Url.decode(_segments(token)[0])))
          as Map<String, Object?>;
      header['kid'] = 'attacker';
      final encoded = JwtBase64Url.encode(utf8.encode(jsonEncode(header)));
      await expectRejected(_replace(token, 0, encoded));
    });

    test('an algorithm outside the allowlist is rejected', () async {
      final kwToken = DartJweEncoder(
        encryptionKey: JwtSecretKey(List<int>.filled(32, 9)),
        algorithm: JweAlgorithms.A256KW,
      ).encode(plaintext);
      await expectRejected(kwToken);
    });

    test('a key of the wrong type is rejected', () async {
      final rsaToken = DartJweEncoder(
        encryptionKey: JwtRsaKey(
          n: rsaKey().n,
          e: rsaKey().e,
        ),
        algorithm: JweAlgorithms.RSA_OAEP256,
      ).encode(plaintext);
      await expectRejected(rsaToken);
    });

    test('dir with a non-empty encrypted key is rejected', () async {
      await expectRejected(_replace(token, 1, 'AAAA'));
    });

    test('a wrapped algorithm with an empty encrypted key is rejected', () async {
      final kwToken = DartJweEncoder(
        encryptionKey: JwtSecretKey(List<int>.filled(32, 9)),
        algorithm: JweAlgorithms.A256KW,
      ).encode(plaintext);
      final kwDecoder = DartJweDecoder.withKey(
        JwtSecretKey(List<int>.filled(32, 9)),
        allowedKeyManagementAlgorithms: {JweAlgorithms.A256KW},
      );
      await expectLater(
        kwDecoder.decode(_replace(kwToken, 1, '')),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('an unsupported content encryption is rejected', () async {
      final header = jsonDecode(utf8.decode(JwtBase64Url.decode(_segments(token)[0])))
          as Map<String, Object?>;
      header['enc'] = 'A128CBC-HS256';
      final encoded = JwtBase64Url.encode(utf8.encode(jsonEncode(header)));
      await expectRejected(_replace(token, 0, encoded));
    });

    test('compression is rejected', () async {
      final header = jsonDecode(utf8.decode(JwtBase64Url.decode(_segments(token)[0])))
          as Map<String, Object?>;
      header['zip'] = 'DEF';
      final encoded = JwtBase64Url.encode(utf8.encode(jsonEncode(header)));
      await expectRejected(_replace(token, 0, encoded));
    });
  });

  group('JWE configuration', () {
    test('an unsupported key-management algorithm is rejected', () {
      expect(
        () => DartJweEncoder(
          encryptionKey: JwtSecretKey(List<int>.filled(32, 1)),
          algorithm: 'RSA1_5',
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('dir requires a key of the content key length', () {
      final encoder = DartJweEncoder(
        encryptionKey: JwtSecretKey(List<int>.filled(16, 1)),
        algorithm: JweAlgorithms.DIR,
      );
      expect(() => encoder.encode([1, 2, 3]), throwsA(isA<IllegalArgumentException>()));
    });

    test('RSA-OAEP-256 requires an RSA key', () {
      final encoder = DartJweEncoder(
        encryptionKey: JwtSecretKey(List<int>.filled(32, 1)),
        algorithm: JweAlgorithms.RSA_OAEP256,
      );
      expect(() => encoder.encode([1, 2, 3]), throwsA(isA<IllegalArgumentException>()));
    });
  });
}
