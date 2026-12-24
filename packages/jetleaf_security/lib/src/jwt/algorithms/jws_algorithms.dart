import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
/// {@template jws_algorithms}
/// The closed set of JWS algorithms this engine can sign and verify.
///
/// Algorithms are named with their JWA (RFC 7518) identifiers. The accepted
/// set is always configured explicitly by the caller — it is never derived
/// from an untrusted token header. A decoder checks the header's `alg` against
/// its own allowlist before any key is resolved, and a key must additionally
/// pass family and parameter filtering for that algorithm.
///
/// | Family | Constants | Signature mechanism | Digest / curve |
/// |--------|-----------|---------------------|----------------|
/// | HMAC | [HS256], [HS384], [HS512] | symmetric shared secret | SHA-256 / SHA-384 / SHA-512 |
/// | RSA PKCS#1 | [RS256], [RS384], [RS512] | RSASSA-PKCS1-v1_5 | SHA-256 / SHA-384 / SHA-512 |
/// | RSA-PSS | [PS256], [PS384], [PS512] | RSASSA-PSS with MGF1 | SHA-256 / SHA-384 / SHA-512 |
/// | EC | [ES256], [ES384], [ES512], [ES256K] | ECDSA with raw R‖S encoding | P-256 / P-384 / P-521 / secp256k1 |
///
/// ### Example
/// ```dart
/// // Only accept asymmetric signatures from known issuers.
/// const allowed = JwsAlgorithms.RSA;
/// JwsAlgorithms.checkAllowed('RS256', allowed); // ok
/// // JwsAlgorithms.checkAllowed('HS256', allowed); // throws IllegalArgumentException
/// ```
///
/// ### Notes
/// `OKP` keys such as Ed25519 are parsed and filtered by `Jwk`, but no `EdDSA`
/// identifier is registered here. PointyCastle 4.0.0 ships no Ed25519
/// primitive, and a hand-rolled variable-time implementation would leak the
/// signing scalar, so the algorithm is deliberately absent rather than unsafe.
/// {@endtemplate}
abstract final class JwsAlgorithms {
  /// HMAC with SHA-256 (`HS256`). Symmetric; requires an `oct` key.
  static const String HS256 = 'HS256';

  /// HMAC with SHA-384 (`HS384`). Symmetric; requires an `oct` key.
  static const String HS384 = 'HS384';

  /// HMAC with SHA-512 (`HS512`). Symmetric; requires an `oct` key.
  static const String HS512 = 'HS512';

  /// RSASSA-PKCS1-v1_5 with SHA-256 (`RS256`). Requires an `RSA` key.
  static const String RS256 = 'RS256';

  /// RSASSA-PKCS1-v1_5 with SHA-384 (`RS384`). Requires an `RSA` key.
  static const String RS384 = 'RS384';

  /// RSASSA-PKCS1-v1_5 with SHA-512 (`RS512`). Requires an `RSA` key.
  static const String RS512 = 'RS512';

  /// RSASSA-PSS with SHA-256 and MGF1-SHA-256 (`PS256`). Requires an `RSA`
  /// key and a salt as long as the digest.
  static const String PS256 = 'PS256';

  /// RSASSA-PSS with SHA-384 and MGF1-SHA-384 (`PS384`). Requires an `RSA`
  /// key and a salt as long as the digest.
  static const String PS384 = 'PS384';

  /// RSASSA-PSS with SHA-512 and MGF1-SHA-512 (`PS512`). Requires an `RSA`
  /// key and a salt as long as the digest.
  static const String PS512 = 'PS512';

  /// ECDSA with SHA-256 on the P-256 curve (`ES256`). Requires an `EC` key.
  static const String ES256 = 'ES256';

  /// ECDSA with SHA-384 on the P-384 curve (`ES384`). Requires an `EC` key.
  static const String ES384 = 'ES384';

  /// ECDSA with SHA-512 on the P-521 curve (`ES512`). Requires an `EC` key.
  static const String ES512 = 'ES512';

  /// ECDSA with SHA-256 on the secp256k1 curve (`ES256K`). Requires an `EC`
  /// key whose `crv` is `secp256k1`.
  static const String ES256K = 'ES256K';

  /// Every algorithm supported by the engine.
  ///
  /// Prefer a narrower family set when the issuer is known.
  static const Set<String> ALL = {
    HS256, HS384, HS512,
    RS256, RS384, RS512,
    PS256, PS384, PS512,
    ES256, ES384, ES512, ES256K,
  };

  /// The symmetric HMAC family: [HS256], [HS384], and [HS512].
  static const Set<String> HMAC = {HS256, HS384, HS512};

  /// The RSA PKCS#1 v1.5 family: [RS256], [RS384], and [RS512].
  static const Set<String> RSA = {RS256, RS384, RS512};

  /// The RSA-PSS family: [PS256], [PS384], and [PS512].
  static const Set<String> RSA_PSS = {PS256, PS384, PS512};

  /// Every RSA identifier, PKCS#1 v1.5 and PSS.
  ///
  /// An RSA JWK can be used with both signature schemes, so key-based
  /// allowlists use this union rather than [RSA].
  static const Set<String> RSA_ALL = {
    RS256, RS384, RS512,
    PS256, PS384, PS512,
  };

  /// The elliptic-curve family: [ES256], [ES384], [ES512], and [ES256K].
  static const Set<String> EC = {ES256, ES384, ES512, ES256K};

  /// The asymmetric families, [RSA_ALL], [RSA_PSS], and [EC].
  ///
  /// A decoder backed by a public JWKS has no shared secret, so this is the
  /// safe default: it excludes every HMAC identifier and therefore cannot be
  /// tricked into treating a public key as an HMAC secret.
  static const Set<String> ASYMMETRIC = {
    RS256, RS384, RS512,
    PS256, PS384, PS512,
    ES256, ES384, ES512, ES256K,
  };

  /// {@macro jws_algorithms}
  const JwsAlgorithms._();

  /// Returns the algorithm family compatible with a JWK key type.
  ///
  /// ### Parameters
  /// - [kty] — a JWK key type: `oct`, `RSA`, or `EC`.
  ///
  /// ### Returns
  /// [HMAC] for `oct`, [RSA_ALL] for `RSA`, [EC] for `EC`, and an empty set for
  /// an unknown key type. An empty result means no algorithm may be used with
  /// that key, which keeps callers fail-closed.
  static Set<String> forKeyType(String kty) => switch (kty) {
    'oct' => HMAC,
    'RSA' => RSA_ALL,
    'EC' => EC,
    _ => const {},
  };

  /// {@template jws_algorithms.check_allowed}
  /// Enforces that [algorithm] appears in the caller-supplied [allowed] set.
  ///
  /// This is the first gate in signature verification. Never pass a set built
  /// from the token header: the untrusted `alg` value may only be checked
  /// against an allowlist the application controls.
  ///
  /// ### Parameters
  /// - [algorithm] — the JWA identifier taken from the token header.
  /// - [allowed] — the explicit allowlist of identifiers this verifier accepts.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not in [allowed].
  ///
  /// ### Example
  /// ```dart
  /// JwsAlgorithms.checkAllowed(algorithmFromHeader, JwsAlgorithms.RSA);
  /// ```
  /// {@endtemplate}
  static void checkAllowed(String algorithm, Set<String> allowed) {
    if (!allowed.contains(algorithm)) {
      throw IllegalArgumentException('algorithm: Algorithm is not in the decoder allowlist (got $algorithm)');
    }
  }

  /// {@template jws_algorithms.rsa_digest_identifier}
  /// Returns the PKCS#1 v1.5 digest-info prefix required by [algorithm].
  ///
  /// The returned hexadecimal string is the DER `DigestInfo` identifier that
  /// prefixes the hash inside an RSASSA-PKCS1-v1_5 signature. It is part of the
  /// verification input, so a mismatch rejects the signature.
  ///
  /// ### Parameters
  /// - [algorithm] — one of [RS256], [RS384], or [RS512].
  ///
  /// ### Returns
  /// The lowercase hex digest identifier for SHA-256, SHA-384, or SHA-512.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not an RSA PKCS#1 v1.5
  /// algorithm.
  /// {@endtemplate}
  static String rsaDigestIdentifier(String algorithm) => switch (algorithm) {
    RS256 => '0609608648016503040201',
    RS384 => '0609608648016503040202',
    RS512 => '0609608648016503040203',
    _ => throw IllegalArgumentException('algorithm: Not an RSA PKCS#1 v1.5 algorithm (got $algorithm)'),
  };

  /// {@template jws_algorithms.ec_curve}
  /// Returns the JWK curve name required by [algorithm].
  ///
  /// Key filtering uses this value to reject an EC key whose `crv` does not
  /// match the signature algorithm, preventing cross-curve key confusion.
  ///
  /// ### Parameters
  /// - [algorithm] — one of [ES256], [ES384], [ES512], or [ES256K].
  ///
  /// ### Returns
  /// `P-256`, `P-384`, `P-521`, or `secp256k1` respectively.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not an EC algorithm.
  ///
  /// ### Example
  /// ```dart
  /// JwsAlgorithms.ecCurve(JwsAlgorithms.ES256); // P-256
  /// ```
  /// {@endtemplate}
  static String ecCurve(String algorithm) => switch (algorithm) {
    ES256 => 'P-256',
    ES384 => 'P-384',
    ES512 => 'P-521',
    ES256K => 'secp256k1',
    _ => throw IllegalArgumentException('algorithm: Not an EC algorithm (got $algorithm)'),
  };
}