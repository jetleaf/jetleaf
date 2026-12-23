import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/crypto.dart';
import 'package:test/test.dart';

void main() {
  group('Crypto hardening', () {
    test('hostile Argon2 memory parameters are rejected without derivation', () {
      final encoder = Argon2idPasswordEncoder();
      const hostile =
          r'$argon2id$v=19$m=999999999,t=3,p=1$c29tZXNhbHQ$nf65EOgLrQMR/uIPnA4rEsF5h7TKyQwu9U1bMCHGi/4';

      expect(encoder.matches('password', hostile), isFalse);
    });

    test('Argon2 configuration cannot exceed its own bounds', () {
      expect(
        () => Argon2idPasswordEncoder(
          memoryKiB: 65536,
          maxMemoryKiB: 1024,
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('hostile PBKDF2 iteration counts are rejected', () {
      final encoder = Pbkdf2PasswordEncoder(
        iterations: 1000,
        maxIterations: 1000,
      );
      const hostile = r'$pbkdf2-sha256$999999999$c29tZXNhbHQ$YWJj';

      expect(encoder.matches('password', hostile), isFalse);
    });

    test('hostile PBKDF2 hash segment length is rejected before derivation', () {
      final encoder = Pbkdf2PasswordEncoder(
        iterations: 1000,
        maxIterations: 1000,
      );
      final hostile = '\$pbkdf2-sha256\$1000\$c29tZXNhbHQ\$${'A' * 200000}';
      final stopwatch = Stopwatch()..start();

      expect(encoder.matches('password', hostile), isFalse);
      stopwatch.stop();
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('async verification uses the same Argon2 configuration as sync', () async {
      final strong = Argon2idPasswordEncoder(
        memoryKiB: 2048,
        iterations: 1,
        parallelism: 1,
      );
      final hash = strong.encode('secret');
      final bounded = Argon2idPasswordEncoder(
        memoryKiB: 256,
        iterations: 1,
        parallelism: 1,
        maxMemoryKiB: 1024,
      );

      expect(bounded.matches('secret', hash), isFalse);
      expect(await bounded.matchesAsync('secret', hash), isFalse);
    });

    test('async verification uses the same PBKDF2 configuration as sync', () async {
      final strong = Pbkdf2PasswordEncoder(iterations: 5000);
      final hash = strong.encode('secret');
      final bounded = Pbkdf2PasswordEncoder(
        iterations: 1000,
        maxIterations: 2000,
      );

      expect(bounded.matches('secret', hash), isFalse);
      expect(await bounded.matchesAsync('secret', hash), isFalse);
    });

    test('raising Argon2 hashLength keeps older shorter hashes verifiable', () {
      final old = Argon2idPasswordEncoder(
        hashLength: 16,
        memoryKiB: 256,
        iterations: 1,
        parallelism: 1,
      );
      final hash = old.encode('secret');
      final raised = Argon2idPasswordEncoder(
        hashLength: 64,
        memoryKiB: 256,
        iterations: 1,
        parallelism: 1,
      );

      expect(raised.matches('secret', hash), isTrue);
      expect(raised.upgradeEncoding(hash), isTrue);
    });

    test('async hashing agrees with synchronous hashing', () async {
      final encoder = Argon2idPasswordEncoder(
        memoryKiB: 256,
        iterations: 2,
        parallelism: 1,
      );

      final asyncHash = await encoder.encodeAsync('password');
      expect(await encoder.matchesAsync('password', asyncHash), isTrue);
      expect(await encoder.matchesAsync('wrong', asyncHash), isFalse);
      expect(encoder.matches('password', asyncHash), isTrue);
    });

    test('async bcrypt agrees with synchronous bcrypt', () async {
      final encoder = BCryptPasswordEncoder(strength: 4);
      final hash = await encoder.encodeAsync('secret');

      expect(await encoder.matchesAsync('secret', hash), isTrue);
      expect(encoder.matches('secret', hash), isTrue);
    });
  });
}