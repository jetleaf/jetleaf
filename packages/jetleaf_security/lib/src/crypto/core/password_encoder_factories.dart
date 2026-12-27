import '../encoder/argon2id_password_encoder.dart';
import '../encoder/bcrypt_password_encoder.dart';
import '../encoder/delegating_password_encoder.dart';
import '../encoder/ldap_sha_password_encoder.dart';
import '../encoder/md5_password_encoder.dart';
import '../encoder/noop_password_encoder.dart';
import '../encoder/pbkdf2_password_encoder.dart';
import '../encoder/scrypt_password_encoder.dart';
import '../encoder/sha256_password_encoder.dart';

// The public crypto barrel is the package's export list. These encoders are
// re-exported through this already-exported library so they are part of the
// public family surface.
export '../encoder/ldap_sha_password_encoder.dart';
export '../encoder/md5_password_encoder.dart';
export '../encoder/noop_password_encoder.dart';
export '../encoder/scrypt_password_encoder.dart';
export '../encoder/sha256_password_encoder.dart';

/// {@template password_encoder_factories}
/// Factory utility that assembles the standard [DelegatingPasswordEncoder].
///
/// The returned encoder writes Argon2id hashes and can still verify the other
/// registered hashes from existing stores, so applications can migrate
/// algorithms without a coordinated data rewrite.
///
/// - [ARGON2_ID] is the default and the recommended algorithm.
/// - [BCRYPT_ID], [PBKDF2_ID], [SCRYPT_ID], [SHA256_ID], [MD5_ID], [LDAP_SHA_ID] and
///   [NO_OP_ID] exist for verification and migration of existing stores.
/// - The legacy encoders ([SHA256_ID], [MD5_ID], [LDAP_SHA_ID], [NO_OP_ID]) are
///   unsafe for new credentials; [upgradeEncoding] on the delegating encoder
///   reports them for re-encoding.
/// - This utility has no state and is safe to call from any zone.
///
/// ### Example
/// ```dart
/// final PasswordEncoder encoder =
///     PasswordEncoderFactories.createDelegatingPasswordEncoder();
/// final hash = encoder.encode('correct horse battery staple');
/// ```
///
/// ### See also
/// - [DelegatingPasswordEncoder] — the encoder instance that is returned.
/// {@endtemplate}
abstract final class PasswordEncoderFactories {
  /// Id used for the recommended default, Argon2id.
  static const String ARGON2_ID = 'argon2id';

  /// Id used for BCrypt hashes.
  static const String BCRYPT_ID = 'bcrypt';

  /// Id used for PBKDF2 hashes.
  static const String PBKDF2_ID = 'pbkdf2';

  /// Id used for scrypt hashes.
  static const String SCRYPT_ID = 'scrypt';

  /// Id used for unsalted SHA-256 hashes.
  static const String SHA256_ID = 'sha256';

  /// Id used for unsalted MD5 hashes.
  static const String MD5_ID = 'md5';

  /// Id used for LDAP `{SHA}` hashes.
  static const String LDAP_SHA_ID = 'ldap-sha';

  /// Id used for passwords stored without hashing.
  static const String NO_OP_ID = 'noop';

  /// {@macro password_encoder_factories}
  const PasswordEncoderFactories._();

  /// Creates a delegating encoder with Argon2id as the default.
  ///
  /// ### Returns
  /// A [DelegatingPasswordEncoder] whose delegates cover every id listed on
  /// the type. Newly encoded passwords always use Argon2id.
  ///
  /// ### Example
  /// ```dart
  /// final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();
  /// assert(encoder.matches('secret', encoder.encode('secret')));
  /// ```
  static DelegatingPasswordEncoder createDelegatingPasswordEncoder() => DelegatingPasswordEncoder(ARGON2_ID, {
    ARGON2_ID: Argon2idPasswordEncoder(),
    BCRYPT_ID: BCryptPasswordEncoder(),
    PBKDF2_ID: Pbkdf2PasswordEncoder(),
    SCRYPT_ID: SCryptPasswordEncoder(),
    SHA256_ID: const Sha256PasswordEncoder(),
    MD5_ID: const Md5PasswordEncoder(),
    LDAP_SHA_ID: const LdapShaPasswordEncoder(),
    NO_OP_ID: const NoOpPasswordEncoder(),
  });
}
