import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jetleaf_security/jwt.dart';
import 'package:test/test.dart';

final class _StubClient extends http.BaseClient {
  _StubClient(this.body);

  final String body;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      request: request,
    );
  }
}

// Minimal DER encoder used to build a SubjectPublicKeyInfo for the PEM tests.
List<int> _derLength(int length) {
  if (length < 0x80) return [length];
  final bytes = <int>[];
  var value = length;
  while (value > 0) {
    bytes.insert(0, value & 0xff);
    value >>= 8;
  }
  return [0x80 | bytes.length, ...bytes];
}

List<int> _der(int tag, List<int> content) => [tag, ..._derLength(content.length), ...content];

void main() {
  group('OKP JWK', () {
    final rawKey = List<int>.generate(32, (i) => i);

    test('an Ed25519 OKP key is usable and exposes raw x bytes', () {
      final jwk = Jwk.fromJson({
        'kty': 'OKP',
        'crv': 'Ed25519',
        'x': JwtBase64Url.encode(rawKey),
      });
      expect(jwk.obtainKty(), equals('OKP'));
      expect(jwk.obtainCrv(), equals('Ed25519'));
      expect(jwk.obtainXBytes(), equals(rawKey));
      expect(jwk.isUsable(), isTrue);
    });

    test('a leading zero octet is preserved for OKP x', () {
      final bytes = [0x00, ...List<int>.filled(31, 7)];
      final jwk = Jwk.fromJson({'kty': 'OKP', 'crv': 'Ed25519', 'x': JwtBase64Url.encode(bytes)});
      expect(jwk.obtainXBytes(), equals(bytes));
      expect(jwk.isUsable(), isTrue);
    });

    test('an OKP key without crv is not usable', () {
      final jwk = Jwk.fromJson({'kty': 'OKP', 'x': JwtBase64Url.encode(rawKey)});
      expect(jwk.isUsable(), isFalse);
    });

    test('an Ed25519 PEM imports as an OKP JWK', () {
      final algorithm = _der(0x30, _der(0x06, [0x2b, 0x65, 0x70]));
      final spki = _der(0x30, [...algorithm, ..._der(0x03, [0x00, ...rawKey])]);
      final pem =
          '-----BEGIN PUBLIC KEY-----\n${base64.encode(spki)}\n-----END PUBLIC KEY-----';

      final jwk = Jwk.fromPem(pem);
      expect(jwk.obtainKty(), equals('OKP'));
      expect(jwk.obtainCrv(), equals('Ed25519'));
      expect(jwk.obtainXBytes(), equals(rawKey));
      expect(jwk.isUsable(), isTrue);
    });

    test('a remote JWKS keeps OKP keys', () async {
      final document = jsonEncode({
        'keys': [
          {
            'kty': 'OKP',
            'kid': 'ed-1',
            'crv': 'Ed25519',
            'x': JwtBase64Url.encode(rawKey),
          },
        ],
      });
      final source = RemoteJwkSetSource(
        Uri.parse('https://example.com/.well-known/jwks.json'),
        httpClient: _StubClient(document),
      );

      final keys = await source.resolveKeys('ed-1');
      expect(keys, hasLength(1));
      expect(keys.single.obtainKty(), equals('OKP'));
      expect(keys.single.obtainXBytes(), equals(rawKey));
    });
  });
}
