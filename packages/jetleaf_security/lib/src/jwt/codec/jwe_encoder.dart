import 'dart:convert';
import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;

import '../algorithms/jwe_algorithms.dart';
import '../crypto/jwe_crypto.dart';
import '../crypto/jwt_base64_url.dart';
import '../keys/jwt_key.dart';

/// {@template jwe_encoder}
/// Encrypts bytes into a compact JWE string (RFC 7516).
///
/// ### Contract
/// - The result has five base64url segments: protected header, encrypted key,
///   initialization vector, ciphertext, and authentication tag.
/// - The key-management and content-encryption algorithms are fixed by
///   configuration, never by the payload.
/// - The protected header is authenticated as additional data, so it cannot be
///   altered without invalidating the tag.
///
/// ### Implementer guidance
/// - Validate both identifiers against [JweAlgorithms] before touching a key.
/// - Use a fresh content encryption key and a fresh initialization vector for
///   every message.
///
/// ### See also
/// - [DartJweEncoder] — the built-in implementation.
/// - [JweDecoder] — decrypts the strings produced here.
///
/// ### Example
/// ```dart
/// final jwe = encoder.encode(utf8.encode('{"sub":"alice"}'));
/// ```
/// {@endtemplate}
abstract interface class JweEncoder {
  /// {@template jwe_encoder.encode}
  /// Encrypts [plaintext] and returns a compact JWE string.
  ///
  /// ### Parameters
  /// - [plaintext] — the bytes to protect.
  /// - [keyId] — optional `kid` written into the protected header.
  ///
  /// ### Returns
  /// The five-segment compact JWE.
  /// {@endtemplate}
  String encode(List<int> plaintext, {String? keyId});
}

/// {@template dart_jwe_encoder}
/// Built-in [JweEncoder] using one configured key.
///
/// The key-management [algorithm] selects the key type and the shape of the
/// encrypted-key segment:
///
/// | `alg` | Key | Encrypted key |
/// |-------|-----|---------------|
/// | [JweAlgorithms.RSA_OAEP256] | [JwtRsaKey] with `n` and `e` | RSA-OAEP-256 of a random content key |
/// | [JweAlgorithms.DIR] | [JwtSecretKey] of the content key length | empty |
/// | [JweAlgorithms.A128KW], [JweAlgorithms.A256KW] | [JwtSecretKey] of 16 or 32 bytes | AES key wrap of a random content key |
///
/// A key whose type or length does not match the algorithm is rejected rather
/// than used with reduced security.
///
/// ### Example
/// ```dart
/// final encoder = DartJweEncoder(
///   encryptionKey: JwtSecretKey(List<int>.filled(32, 7)),
///   algorithm: JweAlgorithms.DIR,
/// );
/// ```
/// {@endtemplate}
final class DartJweEncoder implements JweEncoder {
  /// The key used to obtain or wrap the content encryption key.
  final JwtKey encryptionKey;

  /// The key-management identifier (`alg`).
  final String algorithm;

  /// The content-encryption identifier (`enc`).
  final String encryptionAlgorithm;

  /// {@macro dart_jwe_encoder}
  ///
  /// ### Throws
  /// [IllegalArgumentException] when either identifier is unsupported.
  DartJweEncoder({
    required this.encryptionKey,
    required this.algorithm,
    this.encryptionAlgorithm = JweAlgorithms.A256GCM,
  }) {
    if (!JweAlgorithms.KEY_MANAGEMENT.contains(algorithm)) {
      throw IllegalArgumentException('algorithm: Unsupported JWE key management (got $algorithm)');
    }
    if (!JweAlgorithms.ENCRYPTION.contains(encryptionAlgorithm)) {
      throw IllegalArgumentException('encryptionAlgorithm: Unsupported JWE encryption (got $encryptionAlgorithm)');
    }
  }

  @override
  String encode(List<int> plaintext, {String? keyId}) {
    final header = <String, Object?>{
      'alg': algorithm,
      'enc': encryptionAlgorithm,
      'kid': ?keyId,
    };
    final protected = JwtBase64Url.encode(utf8.encode(jsonEncode(header)));
    final aad = utf8.encode(protected);
    final contentLength = JweAlgorithms.contentKeyLength(encryptionAlgorithm);

    final Uint8List contentKey;
    final Uint8List encryptedKey;
    switch (algorithm) {
      case JweAlgorithms.DIR:
        contentKey = Uint8List.fromList(_secretBytes(contentLength));
        encryptedKey = Uint8List(0);
      case JweAlgorithms.A128KW || JweAlgorithms.A256KW:
        final kek = _secretBytes(JweAlgorithms.keyWrapKeyLength(algorithm));
        contentKey = JweCrypto.randomBytes(contentLength);
        encryptedKey = JweCrypto.aesKeyWrap(kek, contentKey);
      case JweAlgorithms.RSA_OAEP256:
        final (n, e) = _rsaPublicComponents();
        contentKey = JweCrypto.randomBytes(contentLength);
        encryptedKey = JweCrypto.rsaOaepEncrypt(n: n, e: e, message: contentKey);
      default:
        throw IllegalArgumentException('algorithm: Unsupported JWE key management (got $algorithm)');
    }

    final iv = JweCrypto.randomBytes(12);
    final sealed = JweCrypto.encryptGcm(
      cek: contentKey,
      iv: iv,
      aad: aad,
      plaintext: plaintext,
    );
    return [
      protected,
      JwtBase64Url.encode(encryptedKey),
      JwtBase64Url.encode(iv),
      JwtBase64Url.encode(sealed.ciphertext),
      JwtBase64Url.encode(sealed.tag),
    ].join('.');
  }

  /// Returns the bytes of a [JwtSecretKey], requiring exactly [length].
  ///
  /// Throws [IllegalArgumentException] when the key is another type or has the
  /// wrong length for the algorithm.
  List<int> _secretBytes(int length) {
    final key = encryptionKey;
    if (key is! JwtSecretKey) {
      throw IllegalArgumentException('encryptionKey: $algorithm requires a symmetric key');
    }
    if (key.bytes.length != length) {
      throw IllegalArgumentException(
        'encryptionKey: $algorithm requires $length bytes (got ${key.bytes.length})',
      );
    }
    return key.bytes;
  }

  /// Returns the public RSA components, requiring both to be present.
  ///
  /// Throws [IllegalArgumentException] when the key is not an RSA key or lacks
  /// `n` or `e`.
  (BigInt, BigInt) _rsaPublicComponents() {
    final key = encryptionKey;
    if (key is! JwtRsaKey || key.n == null || key.e == null) {
      throw IllegalArgumentException('encryptionKey: $algorithm requires an RSA public key');
    }
    return (key.n!, key.e!);
  }
}
