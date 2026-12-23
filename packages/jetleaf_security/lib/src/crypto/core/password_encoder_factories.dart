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
/// - [argon2Id] is the default and the recommended algorithm.
/// - [bcryptId], [pbkdf2Id], [scryptId], [sha256Id], [md5Id], [ldapShaId] and
///   [noOpId] exist for verification and migration of existing stores.
/// - The legacy encoders ([sha256Id], [md5Id], [ldapShaId], [noOpId]) are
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
  static const String argon2Id = 'argon2id';

  /// Id used for BCrypt hashes.
  static const String bcryptId = 'bcrypt';

  /// Id used for PBKDF2 hashes.
  static const String pbkdf2Id = 'pbkdf2';

  /// Id used for scrypt hashes.
  static const String scryptId = 'scrypt';

  /// Id used for unsalted SHA-256 hashes.
  static const String sha256Id = 'sha256';

  /// Id used for unsalted MD5 hashes.
  static const String md5Id = 'md5';

  /// Id used for LDAP `{SHA}` hashes.
  static const String ldapShaId = 'ldap-sha';

  /// Id used for passwords stored without hashing.
  static const String noOpId = 'noop';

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
  static DelegatingPasswordEncoder createDelegatingPasswordEncoder() => DelegatingPasswordEncoder(argon2Id, {
    argon2Id: Argon2idPasswordEncoder(),
    bcryptId: BCryptPasswordEncoder(),
    pbkdf2Id: Pbkdf2PasswordEncoder(),
    scryptId: SCryptPasswordEncoder(),
    sha256Id: const Sha256PasswordEncoder(),
    md5Id: const Md5PasswordEncoder(),
    ldapShaId: const LdapShaPasswordEncoder(),
    noOpId: const NoOpPasswordEncoder(),
  });
}
