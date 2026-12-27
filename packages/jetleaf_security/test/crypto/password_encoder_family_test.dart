import 'dart:convert';
import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/crypto.dart';
import 'package:test/test.dart';

Uint8List _hex(String value) {
  final bytes = Uint8List(value.length ~/ 2);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(value.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return bytes;
}

String _b64(Uint8List bytes) => base64.encode(bytes).replaceAll('=', '');

void main() {
  group('NoOpPasswordEncoder', () {
    test('stores verbatim and compares in constant time', () {
      const encoder = NoOpPasswordEncoder();
      expect(encoder.encode('secret'), 'secret');
      expect(encoder.matches('secret', 'secret'), isTrue);
      expect(encoder.matches('wrong', 'secret'), isFalse);
    });
  });

  group('Legacy digest encoders', () {
    test('SHA-256 produces the published hex digest', () {
      const encoder = Sha256PasswordEncoder();
      const digest = '5e884898da28047151d0e56f8dc6292773603d0d6aabbdd62a11ef721d1542d8';

      expect(encoder.encode('password'), digest);
      expect(encoder.matches('password', digest), isTrue);
      expect(encoder.matches('wrong', digest), isFalse);
    });

    test('MD5 produces the published hex digest', () {
      const encoder = Md5PasswordEncoder();
      const digest = '5f4dcc3b5aa765d61d8327deb882cf99';

      expect(encoder.encode('password'), digest);
      expect(encoder.matches('password', digest), isTrue);
      expect(encoder.matches('wrong', digest), isFalse);
    });

    test('LDAP SHA produces the RFC 2307 {SHA} value', () {
      const encoder = LdapShaPasswordEncoder();
      const digest = '{SHA}W6ph5Mm5Pz8GgiULbPgzG37mj9g=';

      expect(encoder.encode('password'), digest);
      expect(encoder.matches('password', digest), isTrue);
      expect(encoder.matches('password', digest.substring(5)), isTrue);
      expect(encoder.matches('wrong', digest), isFalse);
    });

    test('LDAP SHA rejects malformed base64 as a mismatch', () {
      const encoder = LdapShaPasswordEncoder();
      expect(encoder.matches('password', '{SHA}not-base64!'), isFalse);
    });
  });

  group('SCryptPasswordEncoder', () {
    test('matches the RFC 7914 known-answer vector', () {
      // scrypt(P="pleaseletmein", S="SodiumChloride", N=16384, r=8, p=1,
      // dkLen=64), RFC 7914 section 12.
      const expected =
          '7023bdcb3afd7348461c06cd81fd38ebfda8fbba904f8e3ea9b543f6545da1f2'
          'd5432955613f0fcf62d49705242a9af9e61e85dc0d651e40dfcf017b45575887';
      final salt = Uint8List.fromList(utf8.encode('SodiumChloride'));
      final stored =
          '\$scrypt\$ln=14,r=8,p=1\$${_b64(salt)}\$${_b64(_hex(expected))}';
      final encoder = SCryptPasswordEncoder(
        cost: 16384,
        blockSize: 8,
        parallelism: 1,
        hashLength: 64,
      );

      expect(encoder.matches('pleaseletmein', stored), isTrue);
      expect(encoder.matches('wrong', stored), isFalse);
    });

    test('encodes in PHC form and verifies matching passwords', () {
      final encoder = SCryptPasswordEncoder(cost: 1024, blockSize: 8, parallelism: 1);
      final hash = encoder.encode('S3cureP@ssword!');

      expect(hash, startsWith(r'$scrypt$ln=10,r=8,p=1$'));
      expect(encoder.matches('S3cureP@ssword!', hash), isTrue);
      expect(encoder.matches('WrongPassword', hash), isFalse);
    });

    test('async variants agree with the synchronous ones', () async {
      final encoder = SCryptPasswordEncoder(cost: 512, blockSize: 8, parallelism: 1);
      final hash = await encoder.encodeAsync('secret');

      expect(await encoder.matchesAsync('secret', hash), isTrue);
      expect(await encoder.matchesAsync('wrong', hash), isFalse);
    });

    test('rejects a hostile stored cost without deriving', () {
      final encoder = SCryptPasswordEncoder(cost: 1024, blockSize: 8, parallelism: 1);
      const hostile = r'$scrypt$ln=30,r=32,p=1$c29tZXNhbHQ$AAAAAAAAAAAAAAAAAAAAAA';
      final stopwatch = Stopwatch()..start();

      expect(encoder.matches('password', hostile), isFalse);
      stopwatch.stop();
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('requires a power-of-two cost', () {
      expect(() => SCryptPasswordEncoder(cost: 1000), throwsA(isA<IllegalArgumentException>()));
    });
  });

  group('Pbkdf2PasswordEncoder formats and pepper', () {
    test('default format stays self-describing', () {
      final encoder = Pbkdf2PasswordEncoder(iterations: 1000);
      expect(encoder.encode('secret'), startsWith(r'$pbkdf2-sha256$1000$'));
    });

    test('verifies both the modular and the hexadecimal format', () {
      final modular = Pbkdf2PasswordEncoder(iterations: 1000);
      final hex = Pbkdf2PasswordEncoder(
        iterations: 1000,
        format: Pbkdf2HashFormat.springHex,
      );
      final verifier = Pbkdf2PasswordEncoder(iterations: 1000);
      final hexHash = hex.encode('secret');

      expect(hexHash, matches(RegExp(r'^[0-9a-f]+$')));
      expect(verifier.matches('secret', modular.encode('secret')), isTrue);
      expect(verifier.matches('secret', hexHash), isTrue);
      expect(verifier.matches('wrong', hexHash), isFalse);
    });

    test('pepper must match to verify', () {
      final peppered = Pbkdf2PasswordEncoder(iterations: 1000, secret: 'pepper');
      final hash = peppered.encode('secret');

      expect(peppered.matches('secret', hash), isTrue);
      expect(Pbkdf2PasswordEncoder(iterations: 1000).matches('secret', hash), isFalse);
      expect(
        Pbkdf2PasswordEncoder(iterations: 1000, secret: 'other').matches('secret', hash),
        isFalse,
      );
    });

    test('async verification carries the format and pepper', () async {
      final encoder = Pbkdf2PasswordEncoder(
        iterations: 1000,
        format: Pbkdf2HashFormat.springHex,
        secret: 'pepper',
      );
      final hash = encoder.encode('secret');

      expect(await encoder.matchesAsync('secret', hash), isTrue);
      expect(await encoder.matchesAsync('wrong', hash), isFalse);
    });
  });
}
