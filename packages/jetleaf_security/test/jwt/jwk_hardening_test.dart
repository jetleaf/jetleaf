import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:test/test.dart';

final class _StubClient extends http.BaseClient {
  int calls = 0;
  int statusCode = 200;
  String body = '{"keys":[]}';
  Map<String, String> responseHeaders = const {};
  Duration delay = Duration.zero;
  final List<Map<String, String>> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls++;
    requests.add(Map.of(request.headers));
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      statusCode,
      headers: responseHeaders,
      request: request,
    );
  }
}

Map<String, Object?> _octKey(String kid, int fill) => {
      'kty': 'oct',
      'kid': kid,
      'k': JwtBase64Url.encode(List<int>.filled(64, fill)),
    };

// Minimal DER encoder used to build a SubjectPublicKeyInfo in the PEM test.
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
  group('JWK hardening', () {
    test('oct keys cannot verify asymmetric algorithms', () {
      final jwk = Jwk.fromJson({'kty': 'oct', 'k': 'AQID'});
      expect(jwk.canVerify(JwsAlgorithms.HS256), isTrue);
      expect(jwk.canVerify(JwsAlgorithms.RS256), isFalse);
      expect(jwk.canVerify(JwsAlgorithms.ES256), isFalse);
    });

    test('keys marked for encryption are rejected for signatures', () {
      final jwk = Jwk.fromJson({'kty': 'RSA', 'n': 'AQAB', 'e': 'AQAB', 'use': 'enc'});
      expect(jwk.canVerify(JwsAlgorithms.RS256), isFalse);
    });

    test('an alg-restricted key cannot verify another algorithm', () {
      final jwk = Jwk.fromJson({
        'kty': 'EC',
        'crv': 'P-256',
        'x': 'AQAB',
        'y': 'AQAB',
        'alg': 'ES384',
      });
      expect(jwk.canVerify(JwsAlgorithms.ES256), isFalse);
    });

    test('a key with the wrong curve is rejected', () {
      final jwk = Jwk.fromJson({
        'kty': 'EC',
        'crv': 'P-384',
        'x': 'AQAB',
        'y': 'AQAB',
      });
      expect(jwk.canVerify(JwsAlgorithms.ES256), isFalse);
      expect(jwk.canVerify(JwsAlgorithms.ES384), isTrue);
    });

    test('malformed integer members fail closed instead of throwing', () {
      final rsa = Jwk.fromJson({'kty': 'RSA', 'n': '!!!', 'e': 'AQAB'});
      expect(() => rsa.canVerify(JwsAlgorithms.RS256), returnsNormally);
      expect(rsa.canVerify(JwsAlgorithms.RS256), isFalse);

      final ec = Jwk.fromJson({'kty': 'EC', 'crv': 'P-256', 'x': 'A', 'y': 'AQAB'});
      expect(() => ec.canVerify(JwsAlgorithms.ES256), returnsNormally);
      expect(ec.canVerify(JwsAlgorithms.ES256), isFalse);

      final oct = Jwk.fromJson({'kty': 'oct', 'k': 'A'});
      expect(() => oct.canVerify(JwsAlgorithms.HS256), returnsNormally);
      expect(oct.canVerify(JwsAlgorithms.HS256), isFalse);
    });

    test('non-minimal leading-zero integers are rejected', () {
      // [0x00, 0x01, 0x00, 0x01] is not the minimal encoding of 65537.
      final jwk = Jwk.fromJson({
        'kty': 'RSA',
        'n': JwtBase64Url.encode([1, 2, 3, 4]),
        'e': JwtBase64Url.encode([0x00, 0x01, 0x00, 0x01]),
      });
      expect(jwk.obtainE(), isNull);
      expect(jwk.canVerify(JwsAlgorithms.RS256), isFalse);
    });

    test('key_ops sign-only keys cannot verify', () {
      final signOnly = Jwk.fromJson({
        'kty': 'RSA',
        'n': 'AQAB',
        'e': 'AQAB',
        'key_ops': ['sign'],
      });
      final verifier = Jwk.fromJson({
        'kty': 'RSA',
        'n': 'AQAB',
        'e': 'AQAB',
        'key_ops': ['verify'],
      });
      expect(signOnly.canVerify(JwsAlgorithms.RS256), isFalse);
      expect(verifier.canVerify(JwsAlgorithms.RS256), isTrue);
    });

    test('x5c, x5t and x5t#S256 members are exposed', () {
      final jwk = Jwk.fromJson({
        'kty': 'RSA',
        'x5c': ['MIIB', 'MIIC'],
        'x5t': 'thumbprint',
        'x5t#S256': 'sha256-thumbprint',
      });
      expect(jwk.obtainX5c(), equals(['MIIB', 'MIIC']));
      expect(jwk.obtainX5t(), equals('thumbprint'));
      expect(jwk.obtainX5tS256(), equals('sha256-thumbprint'));
    });

    test('a PEM SubjectPublicKeyInfo imports as an RSA JWK', () {
      const modulus = 0x01020304;
      final rsaPublicKey = _der(0x30, [
        ..._der(0x02, [0x01, 0x02, 0x03, 0x04]),
        ..._der(0x02, [0x01, 0x00, 0x01]),
      ]);
      final algorithm = _der(0x30, [
        ..._der(0x06, [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01]),
        0x05,
        0x00,
      ]);
      final spki = _der(0x30, [...algorithm, ..._der(0x03, [0x00, ...rsaPublicKey])]);
      final pem =
          '-----BEGIN PUBLIC KEY-----\n${base64.encode(spki)}\n-----END PUBLIC KEY-----';

      final jwk = Jwk.fromPem(pem);
      expect(jwk.obtainKty(), equals('RSA'));
      expect(jwk.obtainN(), equals(BigInt.from(modulus)));
      expect(jwk.obtainE(), equals(BigInt.from(65537)));
      expect(jwk.isUsable(), isTrue);
    });

    test('a JwkSet returns every candidate for a duplicated kid', () {
      final set = JwkSet([
        Jwk.fromJson(_octKey('dup', 1)),
        Jwk.fromJson(_octKey('dup', 2)),
        Jwk.fromJson(_octKey('other', 3)),
      ]);

      expect(set.keysForKid('dup'), hasLength(2));
      expect(set.keysForKid('other'), hasLength(1));
      expect(set.keysForKid(null), hasLength(3));
    });

    test('remote JWKS failures fail closed', () async {
      final client = _StubClient()..statusCode = 500;
      final source = RemoteJwkSetSource(
        Uri.parse('https://example.com/.well-known/jwks.json'),
        httpClient: client,
      );

      await expectLater(
        source.resolveKey('unknown'),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('an unknown kid triggers at most one refresh per cooldown', () async {
      final client = _StubClient()..body = jsonEncode({'keys': [_octKey('known', 1)]});
      final source = RemoteJwkSetSource(
        Uri.parse('https://example.com/.well-known/jwks.json'),
        httpClient: client,
        unknownKidCooldown: const Duration(minutes: 5),
      );

      await source.resolveKey('known');
      await source.resolveKey('missing-1');
      await source.resolveKey('missing-2');

      expect(client.calls, 2);
    });

    test('jwks_rotation', () async {
      final client = _StubClient()..body = jsonEncode({'keys': [_octKey('old', 1)]});
      final source = RemoteJwkSetSource(
        Uri.parse('https://example.com/.well-known/jwks.json'),
        httpClient: client,
        unknownKidCooldown: Duration.zero,
      );

      expect(await source.resolveKey('old'), isNotNull);
      client.body = jsonEncode({'keys': [_octKey('new', 2)]});
      expect(await source.resolveKey('new'), isNotNull);
    });

    test('concurrent_refresh_performs_one_fetch', () async {
      final client = _StubClient()
        ..body = jsonEncode({'keys': [_octKey('key', 1)]})
        ..delay = const Duration(milliseconds: 50);
      final source = RemoteJwkSetSource(
        Uri.parse('https://example.com/.well-known/jwks.json'),
        httpClient: client,
      );

      await Future.wait([
        source.resolveKey('key'),
        source.resolveKey('other'),
        source.resolveKey(null),
      ]);

      expect(client.calls, 1);
    });

    test('an ETag is replayed and a 304 keeps the cached keys', () async {
      final client = _StubClient()
        ..body = jsonEncode({'keys': [_octKey('key', 1)]})
        ..responseHeaders = {'etag': '"v1"', 'cache-control': 'max-age=0'};
      final source = RemoteJwkSetSource(
        Uri.parse('https://example.com/.well-known/jwks.json'),
        httpClient: client,
      );

      expect(await source.resolveKey('key'), isNotNull);
      client.statusCode = 304;
      expect(await source.resolveKey('key'), isNotNull);

      String? ifNoneMatch;
      for (final entry in client.requests.last.entries) {
        if (entry.key.toLowerCase() == 'if-none-match') {
          ifNoneMatch = entry.value;
          break;
        }
      }
      expect(ifNoneMatch, equals('"v1"'));
    });
  });
}
