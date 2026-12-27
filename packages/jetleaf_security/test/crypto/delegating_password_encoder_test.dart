import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/crypto.dart';
import 'package:test/test.dart';

class _StubEncoder implements PasswordEncoder {
  @override
  String encode(String rawPassword) => 'hash($rawPassword)';

  @override
  bool matches(String rawPassword, String encodedPassword) =>
      encodedPassword == 'hash($rawPassword)';

  @override
  bool upgradeEncoding(String encodedPassword) => false;

  @override
  Future<String> encodeAsync(String rawPassword) async => encode(rawPassword);

  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) async =>
      matches(rawPassword, encodedPassword);
}

void main() {
  group('DelegatingPasswordEncoder', () {
    final encoder = DelegatingPasswordEncoder('stub', {'stub': _StubEncoder()});

    test('prefixes newly encoded hashes with the default id', () {
      expect(encoder.encode('secret'), '{stub}hash(secret)');
    });

    test('verifies a prefixed hash with the selected encoder', () {
      expect(encoder.matches('secret', '{stub}hash(secret)'), isTrue);
      expect(encoder.matches('wrong', '{stub}hash(secret)'), isFalse);
    });

    test('rejects an unknown id with a clear error', () {
      expect(
        () => encoder.matches('secret', '{unknown}hash(secret)'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects unprefixed hashes unless a fallback is configured', () {
      expect(
        () => encoder.matches('secret', 'hash(secret)'),
        throwsA(isA<IllegalArgumentException>()),
      );

      final withFallback = DelegatingPasswordEncoder(
        'stub',
        {'stub': _StubEncoder()},
        defaultPasswordEncoderForMatches: _StubEncoder(),
      );
      expect(withFallback.matches('secret', 'hash(secret)'), isTrue);

      final legacy = DelegatingPasswordEncoder(
        'stub',
        {'stub': _StubEncoder()},
        allowUnprefixedHashes: true,
      );
      expect(legacy.matches('secret', 'hash(secret)'), isTrue);
    });

    test('async matching follows the same unprefixed policy', () async {
      expect(
        () => encoder.matchesAsync('secret', 'hash(secret)'),
        throwsA(isA<IllegalArgumentException>()),
      );

      final withFallback = DelegatingPasswordEncoder(
        'stub',
        {'stub': _StubEncoder()},
        defaultPasswordEncoderForMatches: _StubEncoder(),
      );
      expect(await withFallback.matchesAsync('secret', 'hash(secret)'), isTrue);
    });

    test('requires the default id to be registered', () {
      expect(
        () => DelegatingPasswordEncoder('missing', {'stub': _StubEncoder()}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('factory registers the built-in encoders', () {
      final delegating = PasswordEncoderFactories.createDelegatingPasswordEncoder();
      expect(
        delegating.encode('secret'),
        startsWith('{argon2id}\$argon2id\$'),
      );
      expect(
        delegating.encoders.keys,
        containsAll([
          'argon2id',
          'bcrypt',
          'pbkdf2',
          'scrypt',
          'sha256',
          'md5',
          'ldap-sha',
          'noop',
        ]),
      );
    });

    test('factory verifies legacy prefixed hashes', () {
      final delegating = PasswordEncoderFactories.createDelegatingPasswordEncoder();
      for (final id in ['sha256', 'md5', 'ldap-sha', 'noop']) {
        final delegate = delegating.encoders[id]!;
        final stored = '{$id}${delegate.encode('secret')}';
        expect(delegating.matches('secret', stored), isTrue, reason: id);
      }
    });
  });
}
