import 'dart:convert';
import 'dart:typed_data';

import '../../core/shared/exceptions.dart';
import '../algorithms/jwe_algorithms.dart';
import '../crypto/jwe_crypto.dart';
import '../keys/jwk_set_source.dart';
import '../crypto/jwt_base64_url.dart';
import '../keys/jwt_key.dart';

/// {@template jwe_decoder}
/// Decrypts and authenticates compact JWE strings (RFC 7516) into bytes.
///
/// ### Contract
/// - [decode] returns plaintext only after the authentication tag has been
///   verified. There is no mode that returns unauthenticated plaintext.
/// - The `alg` and `enc` header values are untrusted and may only narrow the
///   application-controlled allowlists. A header can never widen them.
/// - Implementations fail closed: a malformed structure, an unknown key, a
///   key of the wrong type, or a bad tag all surface as an
///   [AuthenticationException].
///
/// ### Implementer guidance
/// - Keep both allowlists explicit and narrow.
/// - Resolve keys from a trusted source and check `use`/`key_ops` before use.
///
/// ### See also
/// - [DartJweDecoder] — the built-in implementation.
/// - [JweEncoder] — produces the strings consumed here.
///
/// ### Example
/// ```dart
/// final bytes = await decoder.decode(compactJwe);
/// ```
/// {@endtemplate}
abstract interface class JweDecoder {
  /// {@template jwe_decoder.decode}
  /// Decrypts and authenticates [token].
  ///
  /// ### Parameters
  /// - [token] — a compact JWE with five dot-separated segments.
  ///
  /// ### Returns
  /// The authenticated plaintext bytes.
  ///
  /// ### Throws
  /// [AuthenticationException] (typically [BadCredentialsException]) on any
  /// structural, key, or authentication failure.
  /// {@endtemplate}
  Future<List<int>> decode(String token);
}

/// {@template dart_jwe_decoder}
/// Built-in [JweDecoder] using one static key or a [JwkSource] looked up by
/// the token's `kid`.
///
/// Only the five-segment compact form is accepted. The protected header must
/// be a JSON object with string `alg` and `enc` values that both appear in the
/// configured allowlists; unsupported critical headers and compression (`zip`)
/// are rejected outright.
///
/// - **Static key mode:** [DartJweDecoder.withKey] uses one key. Its default
///   key-management allowlist is derived from the key type, never the full set.
/// - **JWKS mode:** [DartJweDecoder.withJwkSource] filters candidates by
///   `kty`, `use`, `key_ops`, and required members before trying to decrypt.
/// - **Fail-closed:** every error, including a bad tag or a wrong key, becomes
///   [BadCredentialsException].
///
/// ### Example
/// ```dart
/// final decoder = DartJweDecoder.withKey(
///   JwtSecretKey(List<int>.filled(32, 7)),
///   allowedKeyManagementAlgorithms: {JweAlgorithms.DIR},
/// );
/// ```
/// {@endtemplate}
final class DartJweDecoder implements JweDecoder {
  final JwtKey? _staticKey;
  final JwkSource? _jwkSource;

  /// Key-management identifiers (`alg`) this decoder accepts.
  final Set<String> allowedKeyManagementAlgorithms;

  /// Content-encryption identifiers (`enc`) this decoder accepts.
  final Set<String> allowedEncryptionAlgorithms;

  /// Header parameters this decoder understands beyond the registered ones.
  ///
  /// None are supported, so any `crit` entry is rejected.
  static const Set<String> UNDERSTOOD_CRITICAL_HEADERS = {};

  /// {@macro dart_jwe_decoder}
  ///
  /// Configures a single decryption key.
  ///
  /// ### Parameters
  /// - [key] — the key used for every token.
  /// - [allowedKeyManagementAlgorithms] — explicit `alg` allowlist; defaults
  ///   to the family compatible with [key].
  /// - [allowedEncryptionAlgorithms] — explicit `enc` allowlist; defaults to
  ///   [JweAlgorithms.ENCRYPTION].
  DartJweDecoder.withKey(
    JwtKey key, {
    Set<String>? allowedKeyManagementAlgorithms,
    Set<String>? allowedEncryptionAlgorithms,
  })  : _staticKey = key,
        _jwkSource = null,
        allowedKeyManagementAlgorithms =
            allowedKeyManagementAlgorithms ?? _algorithmsForKey(key),
        allowedEncryptionAlgorithms =
            allowedEncryptionAlgorithms ?? JweAlgorithms.ENCRYPTION;

  /// {@macro dart_jwe_decoder}
  ///
  /// Configures dynamic key lookup from a [JwkSource].
  ///
  /// ### Parameters
  /// - [jwkSource] — supplies candidate decryption keys by `kid`.
  /// - [allowedKeyManagementAlgorithms] — explicit `alg` allowlist; defaults
  ///   to `{RSA-OAEP-256}` because a public JWKS is an asymmetric document.
  ///   Pass [JweAlgorithms.SYMMETRIC_KEY_MANAGEMENT] explicitly for shared keys.
  /// - [allowedEncryptionAlgorithms] — explicit `enc` allowlist; defaults to
  ///   [JweAlgorithms.ENCRYPTION].
  DartJweDecoder.withJwkSource(
    JwkSource jwkSource, {
    Set<String>? allowedKeyManagementAlgorithms,
    Set<String>? allowedEncryptionAlgorithms,
  })  : _jwkSource = jwkSource,
        _staticKey = null,
        allowedKeyManagementAlgorithms = allowedKeyManagementAlgorithms ??
            const {JweAlgorithms.RSA_OAEP256},
        allowedEncryptionAlgorithms =
            allowedEncryptionAlgorithms ?? JweAlgorithms.ENCRYPTION;

  /// Returns the key-management family compatible with [key].
  static Set<String> _algorithmsForKey(JwtKey key) => switch (key) {
    JwtSecretKey() => JweAlgorithms.SYMMETRIC_KEY_MANAGEMENT,
    JwtRsaKey() => const {JweAlgorithms.RSA_OAEP256},
    JwtEcKey() => const {},
  };

  @override
  Future<List<int>> decode(String token) async {
    try {
      final parts = token.split('.');
      if (parts.length != 5) {
        throw BadCredentialsException('Malformed JWE token');
      }

      final header = _decodeHeader(parts[0]);
      _validateHeader(header);

      final algorithm = header['alg'];
      final encryption = header['enc'];
      if (algorithm is! String || encryption is! String) {
        throw BadCredentialsException('JWE header is missing alg or enc');
      }
      JweAlgorithms.checkAllowedKeyManagement(algorithm, allowedKeyManagementAlgorithms);
      JweAlgorithms.checkAllowedEncryption(encryption, allowedEncryptionAlgorithms);

      final rawKid = header['kid'];
      if (rawKid != null && rawKid is! String) {
        throw BadCredentialsException('JWE header kid is not a string');
      }
      final kid = rawKid as String?;

      if (parts[0].isEmpty || parts[2].isEmpty || parts[4].isEmpty) {
        throw BadCredentialsException('Malformed JWE token');
      }
      final encryptedKey = JwtBase64Url.decode(parts[1]);
      final iv = JwtBase64Url.decode(parts[2]);
      final ciphertext = JwtBase64Url.decode(parts[3]);
      final tag = JwtBase64Url.decode(parts[4]);

      if (algorithm == JweAlgorithms.DIR && encryptedKey.isNotEmpty) {
        throw BadCredentialsException('JWE dir token must not carry an encrypted key');
      }
      if (algorithm != JweAlgorithms.DIR && encryptedKey.isEmpty) {
        throw BadCredentialsException('JWE token is missing its encrypted key');
      }
      if (iv.length != 12) {
        throw BadCredentialsException('JWE initialization vector is not 12 bytes');
      }
      if (tag.length != 16) {
        throw BadCredentialsException('JWE authentication tag is not 16 bytes');
      }

      final contentLength = JweAlgorithms.contentKeyLength(encryption);
      final aad = utf8.encode(parts[0]);
      final keys = await _resolveKeys(algorithm, kid);
      for (final key in keys) {
        final contentKey = _unwrap(algorithm, key, encryptedKey, contentLength);
        if (contentKey == null) continue;
        try {
          return JweCrypto.decryptGcm(
            cek: contentKey,
            iv: iv,
            aad: aad,
            ciphertext: ciphertext,
            tag: tag,
          );
        } on BadCredentialsException {
          continue;
        }
      }
      throw BadCredentialsException('Invalid JWE');
    } on AuthenticationException {
      rethrow;
    } catch (error) {
      throw BadCredentialsException('Failed to decode JWE token', error);
    }
  }

  /// Rejects headers that cannot be safely processed.
  void _validateHeader(Map<String, Object?> header) {
    if (header.containsKey('zip')) {
      throw BadCredentialsException('JWE compression is not supported');
    }
    final critical = header['crit'];
    if (critical != null) {
      if (critical is! List) {
        throw BadCredentialsException('JWE crit header must be a list');
      }
      for (final name in critical) {
        if (name is! String || !UNDERSTOOD_CRITICAL_HEADERS.contains(name)) {
          throw BadCredentialsException('JWE uses an unsupported critical header parameter');
        }
      }
    }
  }

  /// Decodes the protected header segment as a JSON object.
  Map<String, Object?> _decodeHeader(String segment) {
    try {
      final decoded = jsonDecode(utf8.decode(JwtBase64Url.decode(segment)));
      if (decoded is Map<String, Object?>) return decoded;
      throw BadCredentialsException('JWE header is not a JSON object');
    } on BadCredentialsException {
      rethrow;
    } catch (error) {
      throw BadCredentialsException('Invalid JWE header', error);
    }
  }

  /// Resolves candidate keys for [algorithm] and optional [kid].
  ///
  /// In JWKS mode a candidate must also declare an encryption-compatible
  /// `use` and, when `key_ops` is present, an unwrap or decrypt operation.
  Future<List<JwtKey>> _resolveKeys(String algorithm, String? kid) async {
    final staticKey = _staticKey;
    if (staticKey != null) return [staticKey];

    final jwks = await _jwkSource!.resolveKeys(kid);
    final keys = <JwtKey>[];
    for (final jwk in jwks) {
      final use = jwk.obtainUse();
      if (use != null && use != 'enc') continue;
      final operations = jwk.obtainKeyOps();
      if (operations != null &&
          !operations.contains('decrypt') &&
          !operations.contains('unwrapKey')) {
        continue;
      }
      if (algorithm == JweAlgorithms.RSA_OAEP256) {
        if (jwk.obtainKty() != 'RSA' || jwk.obtainN() == null) continue;
        keys.add(JwtRsaKey(n: jwk.obtainN(), e: jwk.obtainE(), d: jwk.obtainD(), p: jwk.obtainP(), q: jwk.obtainQ()));
      } else {
        final secret = jwk.obtainKBytes();
        if (jwk.obtainKty() != 'oct' || secret == null) continue;
        keys.add(JwtSecretKey(secret));
      }
    }
    if (keys.isEmpty) {
      throw BadCredentialsException('No suitable JWK found');
    }
    return keys;
  }

  /// Recovers the content encryption key from [encryptedKey] with [key].
  ///
  /// Returns `null` when the key type, length, or unwrap result does not fit
  /// [algorithm], so the caller can try the next candidate.
  Uint8List? _unwrap(
    String algorithm,
    JwtKey key,
    List<int> encryptedKey,
    int contentLength,
  ) {
    if (algorithm == JweAlgorithms.DIR) {
      if (key is! JwtSecretKey || key.bytes.length != contentLength) return null;
      return Uint8List.fromList(key.bytes);
    }
    if (algorithm == JweAlgorithms.A128KW || algorithm == JweAlgorithms.A256KW) {
      if (key is! JwtSecretKey) return null;
      if (key.bytes.length != JweAlgorithms.keyWrapKeyLength(algorithm)) return null;
      try {
        final contentKey = JweCrypto.aesKeyUnwrap(key.bytes, encryptedKey);
        return contentKey.length == contentLength ? contentKey : null;
      } on BadCredentialsException {
        return null;
      }
    }
    if (algorithm == JweAlgorithms.RSA_OAEP256) {
      if (key is! JwtRsaKey) return null;
      final n = key.n;
      final d = key.d;
      final p = key.p;
      final q = key.q;
      if (n == null || d == null || p == null || q == null) return null;
      try {
        final contentKey = JweCrypto.rsaOaepDecrypt(
          n: n,
          d: d,
          p: p,
          q: q,
          ciphertext: encryptedKey,
        );
        return contentKey.length == contentLength ? contentKey : null;
      } on BadCredentialsException {
        return null;
      }
    }
    return null;
  }
}
