import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/crypto.dart';

import 'check.dart';

/// Checks every password encoder and the id-routing delegating encoder.
class PasswordEncoderChecks implements CheckGroup {
  static const String rawPassword = 'correct horse battery staple';

  @override
  String obtainName() => 'Password encoders';

  @override
  Future<void> run(CheckRunner runner) async {
    final encoders = <String, PasswordEncoder>{
      PasswordEncoderFactories.ARGON2_ID: Argon2idPasswordEncoder(memoryKiB: 256, iterations: 1, parallelism: 1),
      PasswordEncoderFactories.BCRYPT_ID: BCryptPasswordEncoder(strength: 4),
      PasswordEncoderFactories.PBKDF2_ID: Pbkdf2PasswordEncoder(iterations: 10),
      PasswordEncoderFactories.SCRYPT_ID: SCryptPasswordEncoder(cost: 4, blockSize: 1),
      PasswordEncoderFactories.SHA256_ID: const Sha256PasswordEncoder(),
      PasswordEncoderFactories.MD5_ID: const Md5PasswordEncoder(),
      PasswordEncoderFactories.LDAP_SHA_ID: const LdapShaPasswordEncoder(),
      PasswordEncoderFactories.NO_OP_ID: const NoOpPasswordEncoder(),
    };

    for (final entry in encoders.entries) {
      await runner.check('${entry.key}: encode, matches and rejects a wrong password', () {
        final encoder = entry.value;
        final hash = encoder.encode(rawPassword);
        runner.ensure(encoder.matches(rawPassword, hash), 'the produced hash verifies');
        runner.ensure(!encoder.matches('wrong password', hash), 'a wrong password is rejected');
      });
    }

    await runner.check('Argon2id: PHC format and upgradeEncoding', () {
      final encoder = Argon2idPasswordEncoder(memoryKiB: 256, iterations: 1, parallelism: 1);
      final hash = encoder.encode(rawPassword);
      runner.ensure(hash.startsWith('\$argon2id\$v=19\$'), 'PHC prefix');
      runner.ensure(!encoder.upgradeEncoding(hash), 'fresh hash needs no upgrade');
      final weaker = Argon2idPasswordEncoder(memoryKiB: 512, iterations: 2, parallelism: 1);
      runner.ensure(weaker.upgradeEncoding(hash), 'a stronger encoder flags the hash');
    });

    await runner.check('BCrypt: upgradeEncoding and a too-costly hash is rejected', () {
      final encoder = BCryptPasswordEncoder(strength: 4, maxStrength: 10);
      final hash = encoder.encode(rawPassword);
      runner.ensure(hash.startsWith('\$2b\$04\$'), 'modular crypt format with cost');
      runner.ensure(!encoder.upgradeEncoding(hash), 'same cost needs no upgrade');
      runner.ensure(BCryptPasswordEncoder(strength: 6).upgradeEncoding(hash), 'higher cost flags it');

      final hostile = '\$2b\$31\$${'a' * 53}';
      runner.ensure(hostile.length == 60, 'looks like a full hash');
      runner.ensure(!encoder.matches(rawPassword, hostile), 'cost above maxStrength is rejected without hashing');
    });

    await runner.check('PBKDF2: modular format and iteration upgrade', () {
      final encoder = Pbkdf2PasswordEncoder(iterations: 10);
      final hash = encoder.encode(rawPassword);
      runner.ensure(hash.startsWith('\$pbkdf2-sha256\$10\$'), 'modular format carries iterations');
      runner.ensure(!encoder.upgradeEncoding(hash), 'same iterations need no upgrade');
      runner.ensure(Pbkdf2PasswordEncoder(iterations: 20).upgradeEncoding(hash), 'more iterations flags it');
    });

    await runner.check('SCrypt: PHC-style format', () {
      final encoder = SCryptPasswordEncoder(cost: 4, blockSize: 1);
      final hash = encoder.encode(rawPassword);
      runner.ensure(hash.startsWith('\$scrypt\$ln=2,r=1,p=1\$'), 'parameters travel with the hash');
      runner.ensure(SCryptPasswordEncoder.memoryCost(4, 1) == 512, 'memory cost is 128*N*r');
    });

    await runner.check('constantTimeEquals compares byte sequences', () {
      runner.ensure(constantTimeEquals([1, 2, 3], [1, 2, 3]), 'equal sequences');
      runner.ensure(!constantTimeEquals([1, 2, 3], [1, 2, 4]), 'different content');
      runner.ensure(!constantTimeEquals([1, 2], [1, 2, 3]), 'different length');
    });

    await runner.check('async parity across the encoder family', () async {
      for (final entry in encoders.entries) {
        final encoder = entry.value;
        final hash = await encoder.encodeAsync(rawPassword);
        runner.ensure(await encoder.matchesAsync(rawPassword, hash), '${entry.key}: async hash verifies');
        runner.ensure(!await encoder.matchesAsync('wrong', hash), '${entry.key}: async rejects wrong');
      }
    });

    await runner.check('PasswordEncoderFactories: every {id} routes to its encoder', () {
      final delegating = PasswordEncoderFactories.createDelegatingPasswordEncoder();
      final defaultHash = delegating.encode(rawPassword);
      runner.ensure(defaultHash.startsWith('{${PasswordEncoderFactories.ARGON2_ID}}'), 'default id is argon2id');
      runner.ensure(delegating.matches(rawPassword, defaultHash), 'default hash verifies');

      for (final entry in encoders.entries) {
        final hash = '{${entry.key}}${entry.value.encode(rawPassword)}';
        runner.ensure(delegating.matches(rawPassword, hash), '${entry.key} hash is routed');
        runner.ensure(!delegating.matches('wrong', hash), '${entry.key} rejects a wrong password');
        if (entry.key != PasswordEncoderFactories.ARGON2_ID) {
          runner.ensure(delegating.upgradeEncoding(hash), '${entry.key} is flagged for upgrade');
        }
      }
      runner.ensure(!delegating.upgradeEncoding(defaultHash), 'argon2id needs no upgrade');
    });

    await runner.expectThrows<IllegalArgumentException>(
      'DelegatingPasswordEncoder rejects an unknown id',
      () => PasswordEncoderFactories.createDelegatingPasswordEncoder().matches(rawPassword, '{unknown}hash'),
    );

    await runner.expectThrows<IllegalArgumentException>(
      'DelegatingPasswordEncoder rejects an unprefixed hash',
      () => PasswordEncoderFactories.createDelegatingPasswordEncoder().matches(rawPassword, 'unprefixed'),
    );
  }
}
