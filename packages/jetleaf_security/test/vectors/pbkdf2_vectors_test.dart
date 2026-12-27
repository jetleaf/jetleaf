import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:test/test.dart';

/// Cross-checks the package's PBKDF2 implementation against an independent
/// derivation built from `package:crypto`'s HMAC-SHA256.
Uint8List _independentPbkdf2(
  String password,
  Uint8List salt, {
  required int iterations,
  required int length,
}) {
  final output = BytesBuilder(copy: false);
  var block = 1;
  while (output.length < length) {
    final hmac = Hmac(sha256, utf8.encode(password));
    var u = hmac.convert([...salt, ..._int32BE(block)]).bytes;
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    output.add(t);
    block++;
  }
  return output.takeBytes().sublist(0, length);
}

List<int> _int32BE(int value) => [
      (value >> 24) & 0xff,
      (value >> 16) & 0xff,
      (value >> 8) & 0xff,
      value & 0xff,
    ];

Uint8List _hex(String value) {
  final bytes = Uint8List(value.length ~/ 2);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(value.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return bytes;
}

String _b64(Uint8List bytes) => base64.encode(bytes).replaceAll('=', '');

String _modular(int iterations, Uint8List salt, Uint8List hash) =>
    '\$pbkdf2-sha256\$$iterations\$${_b64(salt)}\$${_b64(hash)}';

void main() {
  group('PBKDF2 cross-check', () {
    test('matches an independent HMAC-SHA256 derivation', () {
      final encoder = Pbkdf2PasswordEncoder(
        iterations: 1000,
        hashLength: 32,
        saltLength: 16,
      );
      const password = 'password';

      final encoded = encoder.encode(password);
      final parts = encoded.split(r'$');
      final iterations = int.parse(parts[2]);
      final salt = base64.decode(parts[3].padRight(
          parts[3].length + (4 - parts[3].length % 4) % 4, '='));
      final expected = _independentPbkdf2(
        password,
        salt,
        iterations: iterations,
        length: 32,
      );

      expect(encoder.matches(password, encoded), isTrue);
      expect(
        base64.decode(parts[4].padRight(
            parts[4].length + (4 - parts[4].length % 4) % 4, '=')),
        equals(expected),
      );
    });
  });

  group('PBKDF2 NIST vectors (HMAC-SHA256)', () {
    test('c=1, dkLen=32', () {
      final encoder = Pbkdf2PasswordEncoder(iterations: 1, maxIterations: 1);
      final stored = _modular(
        1,
        Uint8List.fromList(utf8.encode('salt')),
        _hex('120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b'),
      );

      expect(encoder.matches('password', stored), isTrue);
      expect(encoder.matches('wrong', stored), isFalse);
    });

    test('c=2, dkLen=32', () {
      final encoder = Pbkdf2PasswordEncoder(iterations: 2);
      final stored = _modular(
        2,
        Uint8List.fromList(utf8.encode('salt')),
        _hex('ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43'),
      );

      expect(encoder.matches('password', stored), isTrue);
    });

    test('c=4096, dkLen=32', () {
      final encoder = Pbkdf2PasswordEncoder(iterations: 4096);
      final stored = _modular(
        4096,
        Uint8List.fromList(utf8.encode('salt')),
        _hex('c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a'),
      );

      expect(encoder.matches('password', stored), isTrue);
    });

    test('c=4096, dkLen=40', () {
      final encoder = Pbkdf2PasswordEncoder(iterations: 4096);
      final stored = _modular(
        4096,
        Uint8List.fromList(utf8.encode('saltSALTsaltSALTsaltSALTsaltSALTsalt')),
        _hex('348c89dbcbd32b2f32d814b8116e84cf2b17347ebc1800181c4e2a1fb8dd53e1c635518c7dac47e9'),
      );

      expect(encoder.matches('passwordPASSWORDpassword', stored), isTrue);
    });
  });
}