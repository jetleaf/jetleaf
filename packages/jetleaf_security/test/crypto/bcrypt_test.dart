import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/crypto.dart';
import 'package:test/test.dart';

void main() {
  group('BCryptPasswordEncoder', () {
    test('encodes and verifies passwords with \$2b\$ prefix', () {
      final encoder = BCryptPasswordEncoder(strength: 6);
      final hash = encoder.encode('correct-horse-battery-staple');

      expect(hash, startsWith(r'$2b$06$'));
      expect(hash.length, equals(60));
      expect(encoder.matches('correct-horse-battery-staple', hash), isTrue);
      expect(encoder.matches('incorrect-horse', hash), isFalse);
    });

    test('verifies known standard BCrypt test vector', () {
      final encoder = BCryptPasswordEncoder();
      const vector = r'$2y$06$cT521dKwtyTtyWgkzH5AtOAWk74yCWN/1NBOWFFOfLNue92b4fQi6';
      expect(encoder.matches('a', vector), isTrue);
      expect(encoder.matches('b', vector), isFalse);
    });

    test('detects lower cost factor via upgradeEncoding', () {
      final low = BCryptPasswordEncoder(strength: 5);
      final high = BCryptPasswordEncoder(strength: 10);

      final hash = low.encode('secret');
      expect(high.upgradeEncoding(hash), isTrue);
      expect(low.upgradeEncoding(hash), isFalse);
    });

    test('bcrypt_strength_31_rejected', () {
      final encoder = BCryptPasswordEncoder(strength: 4);
      // 60 characters with a syntactically valid prefix and cost 31.
      const hostile =
          r'$2b$31$abcdefghijklmnopqrstuvABCDEFGHIJKLMNOPQRSTUVWXYZabcde';

      expect(hostile.length, 60);
      expect(encoder.matches('password', hostile), isFalse);
      expect(encoder.matchesAsync('password', hostile), completion(isFalse));
    });

    test('maxStrength is configurable', () {
      final hash = BCryptPasswordEncoder(strength: 5).encode('secret');

      expect(BCryptPasswordEncoder(strength: 4, maxStrength: 4).matches('secret', hash), isFalse);
      expect(BCryptPasswordEncoder(strength: 4, maxStrength: 5).matches('secret', hash), isTrue);
    });

    test('maxStrength below strength is rejected', () {
      expect(
        () => BCryptPasswordEncoder(strength: 8, maxStrength: 7),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('an invalid salt is a mismatch, not a crash', () {
      final encoder = BCryptPasswordEncoder(strength: 4);
      final invalidSalt = '\$2b\$04\$${'!' * 22}${'A' * 31}';

      expect(invalidSalt.length, 60);
      expect(encoder.matches('password', invalidSalt), isFalse);
    });
  });
}