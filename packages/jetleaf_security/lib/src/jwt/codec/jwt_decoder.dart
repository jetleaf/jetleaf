import 'dart:convert';

import '../../core/shared/exceptions.dart';
import '../keys/jwk_set_source.dart';
import '../algorithms/jws_algorithms.dart';
import '../crypto/jwt_base64_url.dart';
import '../token/jwt_claims_set.dart';
import '../crypto/jwt_crypto.dart';
import '../keys/jwt_key.dart';
import '../token/jwt_validator.dart';

/// {@template jwt_decoder}
/// Decodes and verifies compact JWS token strings into a [JwtClaimsSet].
///
/// ### Contract
/// - [decode] returns claims only after the signature has been verified and
///   the configured validator has accepted the claims. There is no mode that
///   returns unverified claims; a token that fails any check is rejected.
/// - The token's `alg` header is untrusted and may only narrow an application
///   controlled allowlist. It never selects the verification key family by
///   itself, and it never widens the accepted algorithms.
/// - Implementations must fail closed: malformed input, an unknown `kid`, a
///   key whose `use`/`alg`/`kty` does not permit verification, a bad signature,
///   or a failed claim check all surface as an [AuthenticationException].
///
/// ### Implementer guidance
/// - Keep the algorithm allowlist explicit and as narrow as the issuer set
///   permits; prefer a family set from [JwsAlgorithms] over the full set.
/// - Resolve keys from a trusted source and apply `Jwk.canVerify()` before using
///   them, including curve checks for EC keys.
/// - Run an [OAuth2TokenValidator] after signature verification so clock skew,
///   issuer, audience, and expiry policy are applied consistently.
///
/// ### See also
/// - [DartJwtDecoder] — the built-in implementation.
/// - [JwtEncoder] — produces the compact strings consumed here.
///
/// ### Example
/// ```dart
/// JwtClaimsSet claims = await decoder.decode(compactJwt);
/// ```
/// {@endtemplate}
abstract interface class JwtDecoder {
  /// {@template jwt_decoder.decode}
  /// Decodes, verifies, and validates [token], returning its claims.
  ///
  /// ### Parameters
  /// - [token] — a compact JWS string with three non-empty dot-separated
  ///   segments.
  ///
  /// ### Returns
  /// The verified [JwtClaimsSet]. This method never returns claims for a token
  /// whose signature or policy checks failed.
  ///
  /// ### Throws
  /// [AuthenticationException] (typically [BadCredentialsException] or
  /// [JwtValidationException]) on any verification failure.
  /// {@endtemplate}
  Future<JwtClaimsSet> decode(String token);
}

/// {@template dart_jwt_decoder}
/// Built-in [JwtDecoder] using either one static verification key or a
/// [JwkSource] looked up by the token's `kid`.
///
/// Verification is fail-closed at every stage: the compact structure must be
/// well formed, the header must not request unsupported critical extensions,
/// `alg` must appear in [allowedAlgorithms], the resolved keys must pass family
/// and parameter checks for that algorithm, at least one signature must verify,
/// and [validator] must accept the decoded claims.
///
/// - **Static key mode:** [DartJwtDecoder.withKey] avoids key lookup and is
///   suited to a single issuer with a pinned key. Its default allowlist is the
///   family matching the key type, never every algorithm.
/// - **JWKS mode:** [DartJwtDecoder.withJwkSet] resolves keys by `kid` and
///   rejects the token when no usable key is found. Its default allowlist is
///   the asymmetric families, so a symmetric `oct` key in a public document can
///   never be used to verify an asymmetric token.
/// - **Clock skew:** applied by [validator] after verification, never during
///   signature checking.
///
/// ### Example
/// ```dart
/// final decoder = DartJwtDecoder.withJwkSet(
///   RemoteJwkSetSource(Uri.parse('https://issuer.example.com/jwks')),
///   validator: JwtValidator(expectedIssuer: 'https://issuer.example.com'),
/// );
/// ```
/// {@endtemplate}
final class DartJwtDecoder implements JwtDecoder {
  final JwtKey? _staticKey;
  final JwkSource? _jwkSource;

  /// Validator applied after cryptographic signature verification.
  final OAuth2TokenValidator<JwtClaimsSet> validator;

  /// Algorithms this decoder accepts. The untrusted header never widens it.
  final Set<String> allowedAlgorithms;

  /// Header `typ` values accepted when the header carries one.
  static const Set<String> ACCEPTED_TYPES = {'JWT', 'at+jwt', 'application/at+jwt'};

  /// Critical header parameters this decoder understands.
  ///
  /// None are supported: unencoded payloads (`b64`) and extension parameters
  /// must be rejected rather than ignored, as RFC 7515 requires.
  static const Set<String> UNDERSTOOD_CRITICAL_HEADERS = {};

  /// {@macro dart_jwt_decoder}
  ///
  /// Configures a single pinned verification key.
  ///
  /// ### Parameters
  /// - [key] — the key used for every token; its family must match `alg`.
  /// - [validator] — claim policy; defaults to [JwtValidator].
  /// - [allowedAlgorithms] — explicit algorithm allowlist; defaults to the
  ///   family compatible with [key] (HMAC, RSA, or EC).
  DartJwtDecoder.withKey(
    JwtKey key, {
    OAuth2TokenValidator<JwtClaimsSet>? validator,
    Set<String>? allowedAlgorithms,
  })  : _staticKey = key,
        _jwkSource = null,
        validator = validator ?? JwtValidator(),
        allowedAlgorithms = allowedAlgorithms ?? _algorithmsForKey(key);

  /// {@macro dart_jwt_decoder}
  ///
  /// Configures dynamic key lookup from a [JwkSetSource].
  ///
  /// ### Parameters
  /// - [jwkSetSource] — supplies verification keys by `kid`.
  /// - [validator] — claim policy applied after signature verification.
  /// - [allowedAlgorithms] — explicit allowlist; defaults to
  ///   [JwsAlgorithms.ASYMMETRIC].
  DartJwtDecoder.withJwkSet(
    JwkSetSource jwkSetSource, {
    OAuth2TokenValidator<JwtClaimsSet>? validator,
    Set<String>? allowedAlgorithms,
  })  : _jwkSource = jwkSetSource,
        _staticKey = null,
        validator = validator ?? JwtValidator(),
        allowedAlgorithms = allowedAlgorithms ?? JwsAlgorithms.ASYMMETRIC;

  /// {@macro dart_jwt_decoder}
  ///
  /// Configures dynamic key lookup from any [JwkSource].
  ///
  /// ### Parameters
  /// - [jwkSource] — supplies every candidate key by `kid`.
  /// - [validator] — claim policy applied after signature verification.
  /// - [allowedAlgorithms] — explicit allowlist; defaults to
  ///   [JwsAlgorithms.ASYMMETRIC].
  DartJwtDecoder.withJwkSource(
    JwkSource jwkSource, {
    OAuth2TokenValidator<JwtClaimsSet>? validator,
    Set<String>? allowedAlgorithms,
  })  : _jwkSource = jwkSource,
        _staticKey = null,
        validator = validator ?? JwtValidator(),
        allowedAlgorithms = allowedAlgorithms ?? JwsAlgorithms.ASYMMETRIC;

  /// Returns the algorithm family compatible with [key].
  static Set<String> _algorithmsForKey(JwtKey key) => switch (key) {
    JwtSecretKey() => JwsAlgorithms.HMAC,
    JwtRsaKey() => JwsAlgorithms.RSA_ALL,
    JwtEcKey() => JwsAlgorithms.EC,
  };

  @override
  Future<JwtClaimsSet> decode(String token) async {
    try {
      final parts = token.split('.');
      if (parts.length != 3 || parts.any((part) => part.isEmpty)) {
        throw BadCredentialsException('Malformed JWT token');
      }

      final header = _decodeJson(parts[0]);
      _validateHeader(header);

      final headerAlgorithm = header['alg'];
      if (headerAlgorithm is! String) {
        throw BadCredentialsException('JWT header has no algorithm');
      }
      JwsAlgorithms.checkAllowed(headerAlgorithm, allowedAlgorithms);
      final algorithm = headerAlgorithm;

      final rawKid = header['kid'];
      if (rawKid != null && rawKid is! String) {
        throw BadCredentialsException('JWT header kid is not a string');
      }
      final kid = rawKid as String?;

      final signingInput = utf8.encode('${parts[0]}.${parts[1]}');
      final signature = JwtBase64Url.decode(parts[2]);
      final keys = await _resolveKeys(algorithm, kid);

      var verified = false;
      for (final key in keys) {
        if (_verify(algorithm, key, signingInput, signature)) {
          verified = true;
          break;
        }
      }
      if (!verified) {
        throw BadCredentialsException('Invalid JWT signature');
      }

      final claims = JwtClaimsSet(_decodeJson(parts[1]));
      final result = validator.validate(claims);
      if (result.hasErrors()) {
        throw JwtValidationException(result.errors.first.description);
      }
      return claims;
    } on AuthenticationException {
      rethrow;
    } catch (error) {
      throw BadCredentialsException('Failed to decode JWT token', error);
    }
  }

  /// Rejects headers this decoder cannot safely process.
  ///
  /// RFC 7515 requires a recipient to reject a token whose `crit` list names
  /// any parameter it does not understand, and to reject an unencoded payload
  /// when it only supports the compact base64url form. A `typ` that is present
  /// must be one of [ACCEPTED_TYPES].
  void _validateHeader(Map<String, Object?> header) {
    final critical = header['crit'];
    if (critical != null) {
      if (critical is! List) {
        throw BadCredentialsException('JWT crit header must be a list');
      }
      for (final name in critical) {
        if (name is! String || !UNDERSTOOD_CRITICAL_HEADERS.contains(name)) {
          throw BadCredentialsException('JWT uses an unsupported critical header parameter');
        }
      }
    }
    if (header['b64'] == false) {
      throw BadCredentialsException('JWT unencoded payloads are not supported');
    }
    final type = header['typ'];
    if (type != null && (type is! String || !ACCEPTED_TYPES.contains(type))) {
      throw BadCredentialsException('JWT type is not accepted');
    }
  }

  /// Decodes a base64url JSON segment, rejecting non-object payloads.
  ///
  /// Throws [BadCredentialsException] when the segment is not canonical
  /// base64url UTF-8 JSON.
  Map<String, Object?> _decodeJson(String segment) {
    try {
      final decoded = jsonDecode(utf8.decode(JwtBase64Url.decode(segment)));
      if (decoded is Map<String, Object?>) return decoded;
      throw BadCredentialsException('JWT segment is not a JSON object');
    } on BadCredentialsException {
      rethrow;
    } catch (error) {
      throw BadCredentialsException('Invalid JWT segment', error);
    }
  }

  /// Resolves every verification key for [algorithm] and optional [kid].
  ///
  /// A static key bypasses lookup but is still used only if its family matches
  /// the algorithm (checked in [_verify]). For a [JwkSource], `Jwk.canVerify()`
  /// and the decoder allowlist are applied before conversion to a [JwtKey]; a
  /// symmetric key is dropped whenever the allowlist is asymmetric. A missing
  /// or unusable key fails closed with [BadCredentialsException].
  Future<List<JwtKey>> _resolveKeys(String algorithm, String? kid) async {
    final staticKey = _staticKey;
    if (staticKey != null) return [staticKey];

    final jwks = await _jwkSource!.resolveKeys(kid);
    final keys = <JwtKey>[];
    for (final jwk in jwks) {
      if (!jwk.canVerify(algorithm)) continue;
      if (jwk.obtainKty() == 'oct' && !JwsAlgorithms.HMAC.contains(algorithm)) continue;
      switch (jwk.obtainKty()) {
        case 'oct':
          final secret = jwk.obtainKBytes();
          if (secret != null) keys.add(JwtSecretKey(secret));
        case 'RSA':
          keys.add(JwtRsaKey(n: jwk.obtainN(), e: jwk.obtainE()));
        case 'EC':
          keys.add(JwtEcKey(crv: jwk.obtainCrv() ?? '', x: jwk.obtainX(), y: jwk.obtainY()));
      }
    }
    if (keys.isEmpty) {
      throw BadCredentialsException('No suitable JWK found');
    }
    return keys;
  }

  /// Verifies [signature] over [signingInput] with [key].
  ///
  /// Each branch checks that the key family matches [algorithm] before any
  /// cryptography: an HMAC secret is never used for RSA or EC, an RSA key is
  /// never used for EC, and an EC key is only used for EC algorithms on its own
  /// curve. An unmatched family returns `false` without throwing.
  bool _verify(String algorithm, JwtKey key, List<int> signingInput, List<int> signature) {
    if (key case JwtSecretKey(:final bytes)) {
      return JwsAlgorithms.HMAC.contains(algorithm) &&
          JwtCrypto.verifyHmac(algorithm, bytes, signingInput, signature);
    }
    if (key case JwtRsaKey(:final n, :final e)) {
      if (n == null || e == null) return false;
      if (JwsAlgorithms.RSA_PSS.contains(algorithm)) {
        return JwtCrypto.verifyRsaPss(
          algorithm,
          n: n,
          e: e,
          data: signingInput,
          signature: signature,
        );
      }
      return JwsAlgorithms.RSA.contains(algorithm) &&
          JwtCrypto.verifyRsa(
            algorithm,
            n: n,
            e: e,
            data: signingInput,
            signature: signature,
          );
    }
    if (key case JwtEcKey(:final crv, :final x, :final y)) {
      if (!JwsAlgorithms.EC.contains(algorithm)) return false;
      if (crv != JwsAlgorithms.ecCurve(algorithm)) return false;
      if (x == null || y == null) return false;
      return JwtCrypto.verifyEc(
        algorithm,
        x: x,
        y: y,
        data: signingInput,
        signature: signature,
      );
    }
    return false;
  }
}
