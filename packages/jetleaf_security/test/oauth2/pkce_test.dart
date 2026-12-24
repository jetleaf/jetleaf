import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/src/oauth2/client/pkce.dart';
import 'package:test/test.dart';

void main() {
  group('DefaultPkceGenerator', () {
    test('derives the S256 challenge from the verifier', () {
      final code = DefaultPkceGenerator(random: Random(7)).generate();

      final expected = base64Url
          .encode(sha256.convert(ascii.encode(code.codeVerifier)).bytes)
          .replaceAll('=', '');

      expect(code.codeChallenge, expected);
      expect(code.codeChallengeMethod, PkceCode.S256);
    });

    test('produces a verifier of at least 43 characters', () {
      final code = DefaultPkceGenerator(random: Random(1)).generate();

      expect(code.codeVerifier.length, greaterThanOrEqualTo(43));
      expect(code.codeVerifier.length, lessThanOrEqualTo(128));
      expect(code.codeVerifier, matches(RegExp(r'^[A-Za-z0-9\-._~]+$')));
    });

    test('larger entropy stays within the 128-character maximum', () {
      final code =
          DefaultPkceGenerator(entropyBytes: 96, random: Random(1)).generate();

      expect(code.codeVerifier.length, lessThanOrEqualTo(128));
    });

    test('rejects entropy below the RFC minimum', () {
      expect(
        () => DefaultPkceGenerator(entropyBytes: 16),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects entropy above the RFC maximum', () {
      expect(
        () => DefaultPkceGenerator(entropyBytes: 128),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('successive secure generations differ', () {
      final generator = DefaultPkceGenerator();

      expect(
        generator.generate().codeVerifier,
        isNot(generator.generate().codeVerifier),
      );
    });

    test('equality excludes the verifier credential', () {
      const first = PkceCode(codeVerifier: 'a', codeChallenge: 'challenge');
      const second = PkceCode(codeVerifier: 'b', codeChallenge: 'challenge');

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });
  });
}
