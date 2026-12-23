import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;

/// {@template jwe_algorithms}
/// The closed sets of JWE key-management and content-encryption algorithms
/// this engine can process.
///
/// A compact JWE carries two independent identifiers in its protected header:
/// `alg` (how the content encryption key is produced or wrapped) and `enc`
/// (how the plaintext is encrypted). Both are untrusted header values, so a
/// decoder checks each against its own caller-supplied allowlist before any key
/// is resolved or any cryptography runs.
///
/// | Kind | Constants | Mechanism |
/// |------|-----------|-----------|
/// | Key management | [rsaOaep256] | RSAES-OAEP with SHA-256 and MGF1-SHA-256 |
/// | Key management | [dir] | the shared key is the content encryption key |
/// | Key management | [a128kw], [a256kw] | AES key wrap (RFC 3394) |
/// | Content encryption | [a128gcm], [a192gcm], [a256gcm] | AES-GCM with a 128-bit tag |
///
/// ### Example
/// ```dart
/// JweAlgorithms.checkAllowedKeyManagement('dir', JweAlgorithms.keyManagement);
/// JweAlgorithms.checkAllowedEncryption('A256GCM', JweAlgorithms.encryption);
/// ```
/// {@endtemplate}
abstract final class JweAlgorithms {
  /// RSAES-OAEP with SHA-256 and MGF1-SHA-256 (`RSA-OAEP-256`). Requires an
  /// `RSA` key.
  static const String rsaOaep256 = 'RSA-OAEP-256';

  /// Direct key agreement (`dir`): the shared key is used as the content
  /// encryption key. Requires an `oct` key of exactly the content cipher's key
  /// length and produces an empty encrypted-key segment.
  static const String dir = 'dir';

  /// AES-128 key wrap (`A128KW`). Requires a 16-byte `oct` key.
  static const String a128kw = 'A128KW';

  /// AES-256 key wrap (`A256KW`). Requires a 32-byte `oct` key.
  static const String a256kw = 'A256KW';

  /// AES-128-GCM content encryption (`A128GCM`). 16-byte content encryption key.
  static const String a128gcm = 'A128GCM';

  /// AES-192-GCM content encryption (`A192GCM`). 24-byte content encryption key.
  static const String a192gcm = 'A192GCM';

  /// AES-256-GCM content encryption (`A256GCM`). 32-byte content encryption key.
  static const String a256gcm = 'A256GCM';

  /// The symmetric key-management family: [dir], [a128kw], and [a256kw].
  static const Set<String> symmetricKeyManagement = {dir, a128kw, a256kw};

  /// Every supported key-management identifier.
  static const Set<String> keyManagement = {rsaOaep256, dir, a128kw, a256kw};

  /// Every supported content-encryption identifier.
  static const Set<String> encryption = {a128gcm, a192gcm, a256gcm};

  /// {@macro jwe_algorithms}
  const JweAlgorithms._();

  /// Returns the content encryption key length in bytes for [enc].
  ///
  /// ### Parameters
  /// - [enc] — a content-encryption identifier.
  ///
  /// ### Returns
  /// 16 for [a128gcm], 24 for [a192gcm], and 32 for [a256gcm].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [enc] is not a supported identifier.
  static int contentKeyLength(String enc) => switch (enc) {
    a128gcm => 16,
    a192gcm => 24,
    a256gcm => 32,
    _ => throw IllegalArgumentException('enc: Unsupported JWE content encryption (got $enc)'),
  };

  /// Returns the required key-wrap key length in bytes for [alg].
  ///
  /// ### Parameters
  /// - [alg] — [a128kw] or [a256kw].
  ///
  /// ### Returns
  /// 16 for [a128kw] and 32 for [a256kw].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [alg] is not a key-wrap identifier.
  static int keyWrapKeyLength(String alg) => switch (alg) {
    a128kw => 16,
    a256kw => 32,
    _ => throw IllegalArgumentException('alg: Not an AES key-wrap algorithm (got $alg)'),
  };

  /// {@template jwe_algorithms.check_allowed_key_management}
  /// Enforces that [algorithm] appears in [allowed].
  ///
  /// ### Parameters
  /// - [algorithm] — the `alg` value from the protected header.
  /// - [allowed] — the explicit set this decoder accepts.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not in [allowed].
  /// {@endtemplate}
  static void checkAllowedKeyManagement(String algorithm, Set<String> allowed) {
    if (!allowed.contains(algorithm)) {
      throw IllegalArgumentException('alg: Algorithm is not in the decoder allowlist (got $algorithm)');
    }
  }

  /// {@template jwe_algorithms.check_allowed_encryption}
  /// Enforces that [algorithm] appears in [allowed].
  ///
  /// ### Parameters
  /// - [algorithm] — the `enc` value from the protected header.
  /// - [allowed] — the explicit set this decoder accepts.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not in [allowed].
  /// {@endtemplate}
  static void checkAllowedEncryption(String algorithm, Set<String> allowed) {
    if (!allowed.contains(algorithm)) {
      throw IllegalArgumentException('enc: Algorithm is not in the decoder allowlist (got $algorithm)');
    }
  }
}
