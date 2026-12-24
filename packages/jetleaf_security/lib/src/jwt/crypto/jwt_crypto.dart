import 'package:jetleaf_core/utils.dart' show ParserException;
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:pointycastle/api.dart';
import 'package:pointycastle/asymmetric/api.dart';
import 'package:pointycastle/asymmetric/rsa.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/digests/sha384.dart';
import 'package:pointycastle/digests/sha512.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/curves/secp256k1.dart';
import 'package:pointycastle/ecc/curves/secp256r1.dart';
import 'package:pointycastle/ecc/curves/secp384r1.dart';
import 'package:pointycastle/ecc/curves/secp521r1.dart';
import 'package:pointycastle/macs/hmac.dart';
import 'package:pointycastle/random/fortuna_random.dart';
import 'package:pointycastle/signers/ecdsa_signer.dart';
import 'package:pointycastle/signers/pss_signer.dart';
import 'package:pointycastle/signers/rsa_signer.dart';

import '../../crypto/core/password_encoder.dart';
import '../algorithms/jws_algorithms.dart';

/// {@template _rsa_public_param}
/// Internal adapter exposing an RSA public key to the signing primitive.
///
/// The wrapper adds no parameters of its own; it exists so public and private
/// key material cannot be interchanged accidentally at call sites.
/// {@endtemplate}
final class _RsaPublicParam extends AsymmetricKeyParameter<RSAAsymmetricKey> {
  /// {@macro _rsa_public_param}
  _RsaPublicParam(super.key);
}

/// {@template _rsa_private_param}
/// Internal adapter exposing RSA private key material to the signing primitive.
///
/// Keeping this distinct from [_RsaPublicParam] makes the sign/verify intent
/// explicit and prevents a private key from being passed where a public key is
/// expected.
/// {@endtemplate}
final class _RsaPrivateParam extends AsymmetricKeyParameter<RSAAsymmetricKey> {
  /// {@macro _rsa_private_param}
  _RsaPrivateParam(super.key);
}

/// {@template jwt_crypto}
/// In-house JWS signing and verification engine.
///
/// Supports the three algorithm families in [JwsAlgorithms]: HMAC with a
/// shared secret, RSA PKCS#1 v1.5 with a digest-info prefix, and ECDSA with
/// signatures encoded as the raw concatenation R‖S required by JWS.
///
/// - **Algorithm selection:** every entry point takes an explicit JWA
///   identifier. An unsupported identifier throws [IllegalArgumentException]
///   rather than defaulting to a weaker algorithm.
/// - **Parameter validation:** callers must have already matched the key family
///   to the algorithm; the primitives themselves reject malformed lengths and
///   unusable parameters.
/// - **Fail-closed verification:** verification methods return `false` on a
///   bad signature. HMAC comparison uses [constantTimeEquals] so signature
///   bytes cannot be recovered through timing differences.
///
/// ### See also
/// - [JwsAlgorithms] — the closed algorithm allowlist and family helpers.
///
/// ### Example
/// ```dart
/// final signature = JwtCrypto.signHmac(
///   JwsAlgorithms.HS256,
///   secretBytes,
///   signingInput,
/// );
/// final ok = JwtCrypto.verifyHmac(
///   JwsAlgorithms.HS256,
///   secretBytes,
///   signingInput,
///   signature,
/// );
/// ```
/// {@endtemplate}
abstract final class JwtCrypto {
  /// {@macro jwt_crypto}
  const JwtCrypto._();

  /// Selects the digest for [algorithm] (SHA-256, SHA-384, or SHA-512).
  ///
  /// Throws [IllegalArgumentException] when the identifier is not supported.
  static Digest _digest(String algorithm) => switch (algorithm) {
    JwsAlgorithms.HS256 ||
    JwsAlgorithms.RS256 ||
    JwsAlgorithms.PS256 ||
    JwsAlgorithms.ES256 ||
    JwsAlgorithms.ES256K =>
      SHA256Digest(),
    JwsAlgorithms.HS384 || JwsAlgorithms.RS384 || JwsAlgorithms.PS384 || JwsAlgorithms.ES384 =>
      SHA384Digest(),
    JwsAlgorithms.HS512 || JwsAlgorithms.RS512 || JwsAlgorithms.PS512 || JwsAlgorithms.ES512 =>
      SHA512Digest(),
    _ => throw IllegalArgumentException('algorithm: Unsupported (got $algorithm)'),
  };

  /// Returns a freshly seeded cryptographically secure source for the
  /// randomized parts of RSA-PSS.
  ///
  /// The Fortuna generator is seeded from [Random.secure], which the Dart VM
  /// backs with the platform entropy source. Every call returns an independent
  /// instance so two signatures never share generator state.
  static SecureRandom _secureRandom() {
    final source = Random.secure();
    final seed = Uint8List.fromList(
      List<int>.generate(32, (_) => source.nextInt(256)),
    );
    return FortunaRandom()..seed(KeyParameter(seed));
  }

  /// Returns the HMAC block size in bytes for [algorithm].
  ///
  /// Throws [IllegalArgumentException] when [algorithm] is not an HMAC
  /// identifier.
  static int _hmacBlockSize(String algorithm) => switch (algorithm) {
    JwsAlgorithms.HS256 => 64,
    JwsAlgorithms.HS384 || JwsAlgorithms.HS512 => 128,
    _ => throw IllegalArgumentException('algorithm: Not an HMAC algorithm (got $algorithm)'),
  };

  /// Minimum HMAC key length in bytes for [algorithm].
  ///
  /// RFC 7518 requires a key at least as long as the hash output. A shorter
  /// secret weakens the MAC regardless of the algorithm identifier, so it is
  /// rejected instead of silently accepted.
  static int _minimumHmacKeyLength(String algorithm) => switch (algorithm) {
    JwsAlgorithms.HS256 => 32,
    JwsAlgorithms.HS384 => 48,
    JwsAlgorithms.HS512 => 64,
    _ => throw IllegalArgumentException('algorithm: Not an HMAC algorithm (got $algorithm)'),
  };

  /// Rejects an HMAC secret shorter than RFC 7518 permits.
  static void _checkHmacKey(String algorithm, List<int> secret) {
    final minimum = _minimumHmacKeyLength(algorithm);
    if (secret.length < minimum) {
      throw IllegalArgumentException(
        'secret: HMAC key for $algorithm must be at least $minimum bytes',
      );
    }
  }

  /// Rejects an RSA modulus smaller than 2048 bits.
  static void _checkRsaModulus(BigInt n) {
    if (n.bitLength < 2048) {
      throw IllegalArgumentException('n: RSA modulus must be at least 2048 bits');
    }
  }

  /// {@template jwt_crypto.sign_hmac}
  /// Computes an HMAC signature over [data] with [secret].
  ///
  /// ### Parameters
  /// - [algorithm] — one of [JwsAlgorithms.HS256], [JwsAlgorithms.HS384],
  ///   or [JwsAlgorithms.HS512].
  /// - [secret] — the shared secret bytes; must be kept confidential.
  /// - [data] — the exact signing input (`base64url(header).base64url(payload)`).
  ///
  /// ### Returns
  /// The raw HMAC bytes, ready for base64url encoding into the compact JWS.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not an HMAC identifier or
  /// [secret] is shorter than the hash output required by RFC 7518.
  /// {@endtemplate}
  static Uint8List signHmac(String algorithm, List<int> secret, List<int> data) {
    _checkHmacKey(algorithm, secret);
    final hmac = HMac(_digest(algorithm), _hmacBlockSize(algorithm))
      ..init(KeyParameter(Uint8List.fromList(secret)));
    return Uint8List.fromList(hmac.process(Uint8List.fromList(data)));
  }

  /// {@template jwt_crypto.verify_hmac}
  /// Verifies an HMAC signature in constant time.
  ///
  /// The comparison uses [constantTimeEquals] so a mismatch does not reveal
  /// how many signature bytes matched. A malformed or wrong signature returns
  /// `false`; only an unsupported algorithm or an undersized secret throws.
  ///
  /// ### Parameters
  /// - [algorithm] — the HMAC identifier used when the token was signed.
  /// - [secret] — the same shared secret used for signing.
  /// - [data] — the exact signing input from the token.
  /// - [signature] — the decoded signature segment.
  ///
  /// ### Returns
  /// `true` only when the recomputed HMAC equals [signature] byte for byte.
  /// {@endtemplate}
  static bool verifyHmac(String algorithm, List<int> secret, List<int> data, List<int> signature) =>
    constantTimeEquals(signHmac(algorithm, secret, data), signature);

  /// {@template jwt_crypto.sign_rsa}
  /// Signs [data] with an RSA private key using PKCS#1 v1.5.
  ///
  /// All four private components are required. Supplying only the public pair
  /// is not sufficient and results in an error rather than a partial signature.
  ///
  /// ### Parameters
  /// - [algorithm] — one of [JwsAlgorithms.RS256], [JwsAlgorithms.RS384],
  ///   or [JwsAlgorithms.RS512].
  /// - [n] — the RSA modulus.
  /// - [d] — the private exponent.
  /// - [p] — the first prime factor.
  /// - [q] — the second prime factor.
  /// - [data] — the exact signing input.
  ///
  /// ### Returns
  /// The raw RSA signature bytes.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not an RSA identifier or
  /// [n] is smaller than 2048 bits.
  /// {@endtemplate}
  static Uint8List signRsa(
    String algorithm, {
    required BigInt n,
    required BigInt d,
    required BigInt p,
    required BigInt q,
    required List<int> data,
  }) {
    _checkRsaModulus(n);
    final signer = RSASigner(_digest(algorithm), JwsAlgorithms.rsaDigestIdentifier(algorithm))
      ..init(
        true,
        _RsaPrivateParam(RSAPrivateKey(n, d, p, q)),
      );
    return signer.generateSignature(Uint8List.fromList(data)).bytes;
  }

  /// {@template jwt_crypto.verify_rsa}
  /// Verifies an RSA PKCS#1 v1.5 signature with a public key.
  ///
  /// Only the public pair (`n`, `e`) is consulted; private components are never
  /// needed. A bad signature fails closed by returning `false`.
  ///
  /// ### Parameters
  /// - [algorithm] — the RSA identifier used when the token was signed.
  /// - [n] — the RSA modulus.
  /// - [e] — the public exponent.
  /// - [data] — the exact signing input from the token.
  /// - [signature] — the decoded signature segment.
  ///
  /// ### Returns
  /// `true` only when the signature is valid for [data] under this key.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not an RSA identifier or
  /// [n] is smaller than 2048 bits.
  /// {@endtemplate}
  static bool verifyRsa(
    String algorithm, {
    required BigInt n,
    required BigInt e,
    required List<int> data,
    required List<int> signature,
  }) {
    _checkRsaModulus(n);
    final signer = RSASigner(_digest(algorithm), JwsAlgorithms.rsaDigestIdentifier(algorithm))
      ..init(false, _RsaPublicParam(RSAPublicKey(n, e)));
    return signer.verifySignature(
      Uint8List.fromList(data),
      RSASignature(Uint8List.fromList(signature)),
    );
  }

  /// {@template jwt_crypto.sign_rsa_pss}
  /// Signs [data] with an RSA private key using RSASSA-PSS.
  ///
  /// The message digest and the MGF1 mask generator use the same hash as the
  /// algorithm, and the salt is exactly as long as that hash, as JWA requires.
  /// The salt is drawn from a freshly seeded secure random source, so two
  /// signatures over the same input differ.
  ///
  /// ### Parameters
  /// - [algorithm] — one of [JwsAlgorithms.PS256], [JwsAlgorithms.PS384], or
  ///   [JwsAlgorithms.PS512].
  /// - [n], [d], [p], [q] — the RSA modulus, private exponent, and both primes.
  /// - [data] — the exact signing input.
  ///
  /// ### Returns
  /// The raw RSA-PSS signature bytes.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not a PSS identifier, the
  /// modulus is smaller than 2048 bits, or the key cannot produce a signature.
  /// {@endtemplate}
  static Uint8List signRsaPss(
    String algorithm, {
    required BigInt n,
    required BigInt d,
    required BigInt p,
    required BigInt q,
    required List<int> data,
  }) {
    _checkRsaModulus(n);
    if (!JwsAlgorithms.RSA_PSS.contains(algorithm)) {
      throw IllegalArgumentException('algorithm: Not an RSA-PSS algorithm (got $algorithm)');
    }
    final digest = _digest(algorithm);
    final signer = PSSSigner(RSAEngine(), digest, _digest(algorithm));
    try {
      signer.init(
        true,
        ParametersWithSaltConfiguration(
          _RsaPrivateParam(RSAPrivateKey(n, d, p, q)),
          _secureRandom(),
          digest.digestSize,
        ),
      );
      return signer.generateSignature(Uint8List.fromList(data)).bytes;
    } on IllegalArgumentException {
      rethrow;
    } catch (error) {
      throw IllegalArgumentException('data: RSA-PSS signing failed: $error');
    }
  }

  /// {@template jwt_crypto.verify_rsa_pss}
  /// Verifies an RSASSA-PSS signature with an RSA public key.
  ///
  /// The salt length is fixed to the digest length, matching what
  /// [signRsaPss] produces and what JWA mandates, so a signature with a
  /// different salt length is rejected. Malformed input and a bad signature
  /// fail closed by returning `false`.
  ///
  /// ### Parameters
  /// - [algorithm] — the PSS identifier used when the token was signed.
  /// - [n] and [e] — the RSA public modulus and exponent.
  /// - [data] — the exact signing input from the token.
  /// - [signature] — the decoded signature segment.
  ///
  /// ### Returns
  /// `true` only when the signature is valid for [data] under this key.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not a PSS identifier or
  /// [n] is smaller than 2048 bits.
  /// {@endtemplate}
  static bool verifyRsaPss(
    String algorithm, {
    required BigInt n,
    required BigInt e,
    required List<int> data,
    required List<int> signature,
  }) {
    _checkRsaModulus(n);
    if (!JwsAlgorithms.RSA_PSS.contains(algorithm)) {
      throw IllegalArgumentException('algorithm: Not an RSA-PSS algorithm (got $algorithm)');
    }
    final digest = _digest(algorithm);
    final signer = PSSSigner(RSAEngine(), digest, _digest(algorithm));
    try {
      signer.init(
        false,
        ParametersWithSaltConfiguration(
          _RsaPublicParam(RSAPublicKey(n, e)),
          _secureRandom(),
          digest.digestSize,
        ),
      );
      return signer.verifySignature(
        Uint8List.fromList(data),
        PSSSignature(Uint8List.fromList(signature)),
      );
    } catch (_) {
      return false;
    }
  }

  /// Selects the EC domain parameters for [algorithm].
  ///
  /// Throws [IllegalArgumentException] when [algorithm] is not an EC identifier.
  static ECDomainParameters _domain(String algorithm) => switch (algorithm) {
    JwsAlgorithms.ES256 => ECCurve_secp256r1(),
    JwsAlgorithms.ES384 => ECCurve_secp384r1(),
    JwsAlgorithms.ES512 => ECCurve_secp521r1(),
    JwsAlgorithms.ES256K => ECCurve_secp256k1(),
    _ => throw IllegalArgumentException('algorithm: Not an EC algorithm (got $algorithm)'),
  };

  /// Returns the fixed byte width of one ECDSA component for [algorithm].
  static int _componentLength(String algorithm) => switch (algorithm) {
    JwsAlgorithms.ES256 || JwsAlgorithms.ES256K => 32,
    JwsAlgorithms.ES384 => 48,
    JwsAlgorithms.ES512 => 66,
    _ => throw IllegalArgumentException('algorithm: Not an EC algorithm (got $algorithm)'),
  };

  /// Left-pads [value] to exactly [length] big-endian bytes.
  static Uint8List _toFixedWidth(BigInt value, int length) {
    final bytes = Uint8List(length);
    var v = value;
    for (var i = length - 1; i >= 0; i--) {
      bytes[i] = (v & BigInt.from(0xff)).toInt();
      v >>= 8;
    }
    return bytes;
  }

  /// Encodes an ECSignature as the raw R‖S layout required by JWS.
  static Uint8List _encodeRaw(ECSignature signature, String algorithm) {
    final length = _componentLength(algorithm);
    return Uint8List.fromList([
      ..._toFixedWidth(signature.r, length),
      ..._toFixedWidth(signature.s, length),
    ]);
  }

  /// Decodes a raw R‖S signature, rejecting incorrect lengths.
  ///
  /// Throws [FormatException] when [raw] is not exactly twice the component
  /// width for [algorithm].
  static ECSignature _decodeRaw(List<int> raw, String algorithm) {
    final length = _componentLength(algorithm);
    if (raw.length != length * 2) {
      throw ParserException('Invalid ECDSA signature length');
    }

    BigInt toBigInt(List<int> bytes) => bytes.fold(BigInt.zero, (value, byte) => (value << 8) | BigInt.from(byte));
    return ECSignature(
      toBigInt(raw.sublist(0, length)),
      toBigInt(raw.sublist(length)),
    );
  }

  /// {@template jwt_crypto.sign_ec}
  /// Signs [data] with an ECDSA private scalar [d].
  ///
  /// The resulting signature is encoded as fixed-width R followed by S, the
  /// layout mandated for JWS (as opposed to a DER-encoded signature).
  ///
  /// ### Parameters
  /// - [algorithm] — one of [JwsAlgorithms.ES256], [JwsAlgorithms.ES384],
  ///   or [JwsAlgorithms.ES512].
  /// - [d] — the private scalar for the matching curve.
  /// - [data] — the exact signing input.
  ///
  /// ### Returns
  /// Raw R‖S signature bytes.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not an EC identifier.
  /// {@endtemplate}
  static Uint8List signEc(String algorithm, {
    required BigInt d,
    required List<int> data,
  }) {
    final domain = _domain(algorithm);
    final signer = ECDSASigner(_digest(algorithm))
      ..init(
        true,
        ParametersWithRandom(
          PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(d, domain)),
          _secureRandom(),
        ),
      );
    return _encodeRaw(
      signer.generateSignature(Uint8List.fromList(data)) as ECSignature,
      algorithm,
    );
  }

  /// {@template jwt_crypto.verify_ec}
  /// Verifies a raw R‖S ECDSA signature with a public point.
  ///
  /// The point is constructed from [x] and [y] on the curve selected by
  /// [algorithm] and validated before use: both coordinates must be field
  /// elements, the point must satisfy the curve equation, and it must lie in
  /// the subgroup generated by the base point. An invalid point fails closed
  /// by returning `false` rather than being fed to the verifier.
  ///
  /// ### Parameters
  /// - [algorithm] — the EC identifier used when the token was signed.
  /// - [x] — the public x coordinate.
  /// - [y] — the public y coordinate.
  /// - [data] — the exact signing input from the token.
  /// - [signature] — the decoded raw R‖S signature segment.
  ///
  /// ### Returns
  /// `true` only when the signature is valid for [data] under this point.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [algorithm] is not an EC identifier or
  /// [signature] has an invalid length.
  /// {@endtemplate}
  static bool verifyEc(String algorithm, {
    required BigInt x,
    required BigInt y,
    required List<int> data,
    required List<int> signature,
  }) {
    final domain = _domain(algorithm);
    final ECPoint point;
    try {
      final fieldX = domain.curve.fromBigInteger(x);
      final fieldY = domain.curve.fromBigInteger(y);
      final left = fieldY.square();
      final right = fieldX.square() * fieldX + domain.curve.a! * fieldX + domain.curve.b!;
      if (left != right) return false;

      point = domain.curve.createPoint(x, y);
      final order = point * domain.n;
      if (order == null || !order.isInfinity) return false;
    } on ArgumentError {
      return false;
    }

    final signer = ECDSASigner(_digest(algorithm))
      ..init(false, PublicKeyParameter(ECPublicKey(point, domain)));
    return signer.verifySignature(
      Uint8List.fromList(data),
      _decodeRaw(signature, algorithm),
    );
  }
}