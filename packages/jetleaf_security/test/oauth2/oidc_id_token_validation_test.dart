import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:test/test.dart';

void main() {
  OidcIdToken token(Map<String, Object?> claims) => OidcIdToken(
        tokenValue: 'compact',
        claims: JwtClaimsSet(claims),
      );

  String hashed(String value) => sha256.convert(utf8.encode(value)).toString();

  group('DefaultOidcIdTokenValidator nonce', () {
    const validator = DefaultOidcIdTokenValidator();

    test('a token nonce is rejected when the caller expected none', () {
      final result = validator.validate(token({'nonce': 'server-nonce'}));

      expect(result.hasErrors(), isTrue);
    });

    test('a missing token nonce is rejected when one is expected', () {
      final result = validator.validate(token({}), expectedNonce: 'expected');

      expect(result.hasErrors(), isTrue);
    });

    test('a mismatched nonce is rejected', () {
      final result = validator.validate(
        token({'nonce': 'other'}),
        expectedNonce: 'expected',
      );

      expect(result.hasErrors(), isTrue);
    });

    test('a matching nonce is accepted', () {
      final result = validator.validate(
        token({'nonce': 'expected'}),
        expectedNonce: 'expected',
      );

      expect(result.hasErrors(), isFalse);
    });

    test('a hashed nonce is rejected when hashing is not enabled', () {
      final result = validator.validate(
        token({'nonce': hashed('expected')}),
        expectedNonce: 'expected',
      );

      expect(result.hasErrors(), isTrue);
    });

    test('a hashed nonce is accepted when hashing is enabled', () {
      const apple = DefaultOidcIdTokenValidator(acceptHashedNonce: true);
      final result = apple.validate(
        token({'nonce': hashed('expected')}),
        expectedNonce: 'expected',
      );

      expect(result.hasErrors(), isFalse);
    });
  });

  group('DefaultOidcIdTokenValidator authorized party', () {
    const validator = DefaultOidcIdTokenValidator();

    test('a mismatched azp is rejected', () {
      final result = validator.validate(
        token({'azp': 'other', 'aud': 'client'}),
        expectedAuthorizedParty: 'client',
      );

      expect(result.hasErrors(), isTrue);
    });

    test('multiple audiences without azp are rejected', () {
      final result = validator.validate(
        token({'aud': ['client', 'other']}),
        expectedAuthorizedParty: 'client',
      );

      expect(result.hasErrors(), isTrue);
    });

    test('multiple audiences with a matching azp are accepted', () {
      final result = validator.validate(
        token({'aud': ['client', 'other'], 'azp': 'client'}),
        expectedAuthorizedParty: 'client',
      );

      expect(result.hasErrors(), isFalse);
    });
  });

  group('OidcIdToken.emailVerified', () {
    test('normalizes a boolean true and the string "true"', () {
      expect(token({'email_verified': true}).obtainEmailVerified(), isTrue);
      expect(token({'email_verified': 'true'}).obtainEmailVerified(), isTrue);
    });

    test('treats every other shape as unverified', () {
      expect(token({'email_verified': false}).obtainEmailVerified(), isFalse);
      expect(token({'email_verified': 'false'}).obtainEmailVerified(), isFalse);
      expect(token({'email_verified': 1}).obtainEmailVerified(), isFalse);
      expect(token({}).obtainEmailVerified(), isFalse);
    });
  });
}
