import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode, IllegalArgumentException;

/// {@template pkce_code}
/// A PKCE (Proof Key for Code Exchange, RFC 7636) verifier and its derived
/// challenge.
///
/// PKCE protects the authorization-code flow for public and confidential
/// clients alike: the client sends only the [codeChallenge] on the
/// authorization request, keeps the [codeVerifier] locally, and proves
/// possession by sending the verifier when it redeems the code. An attacker who
/// intercepts the authorization response cannot redeem the code without the
/// verifier.
///
/// - [codeChallengeMethod] is always `S256` for challenges produced by
///   [DefaultPkceGenerator]; the plain method is deliberately not offered
///   because it gives no protection if the authorization request leaks.
/// - [codeVerifier] is a credential: it is excluded from equality and hashing
///   and should not be logged.
///
/// ### See also
/// - [PkceGenerator] — creates these values.
/// - [OAuth2AuthorizationRequestBuilder] — attaches the challenge to a request.
///
/// ### Example
/// ```dart
/// final pkce = const DefaultPkceGenerator().generate();
/// final url = authorizationUri.replace(queryParameters: {
///   'code_challenge': pkce.codeChallenge,
///   'code_challenge_method': pkce.codeChallengeMethod,
/// });
/// ```
/// {@endtemplate}
final class PkceCode with EqualsAndHashCode {
  /// The `S256` challenge method defined by RFC 7636.
  static const String s256 = 'S256';

  /// The high-entropy verifier kept by the client until code redemption.
  final String codeVerifier;

  /// The base64url-encoded SHA-256 digest of [codeVerifier].
  final String codeChallenge;

  /// The transformation used to derive [codeChallenge]; always [s256].
  final String codeChallengeMethod;

  /// {@macro pkce_code}
  ///
  /// ### Parameters
  /// - [codeVerifier] — the 43-128 character verifier.
  /// - [codeChallenge] — the derived challenge.
  /// - [codeChallengeMethod] — the derivation method; defaults to [s256].
  const PkceCode({
    required this.codeVerifier,
    required this.codeChallenge,
    this.codeChallengeMethod = s256,
  });

  /// Contributes the non-secret parts to equality and hashing.
  ///
  /// [codeVerifier] is a credential and is excluded so accidental logging of
  /// an equal object never reveals it.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        codeChallenge,
        codeChallengeMethod,
      ];
}

/// {@template pkce_generator}
/// Contract for producing a fresh [PkceCode] for one authorization request.
///
/// Implementations are the extension seam for applications that must use a
/// hardware-backed or otherwise controlled source of randomness. A generator
/// is called once per authorization request, and its verifier must be stored
/// with the request state until the callback arrives.
///
/// ### See also
/// - [DefaultPkceGenerator] — the built-in secure implementation.
/// {@endtemplate}
abstract interface class PkceGenerator {
  /// {@template pkce_generator.generate}
  /// Generates a new verifier and its `S256` challenge.
  ///
  /// ### Returns
  /// A [PkceCode] whose verifier has at least 43 characters.
  /// {@endtemplate}
  PkceCode generate();
}

/// {@template default_pkce_generator}
/// [PkceGenerator] backed by [Random.secure] and SHA-256.
///
/// The verifier is the unpadded base64url encoding of [entropyBytes] random
/// bytes, which yields 43 characters for the minimum 32 bytes and stays within
/// RFC 7636's 128-character maximum for 96 bytes. The challenge is the unpadded
/// base64url SHA-256 digest of the ASCII verifier.
///
/// ### See also
/// - [PkceGenerator] — the contract.
/// {@endtemplate}
final class DefaultPkceGenerator implements PkceGenerator {
  /// Number of random bytes behind each verifier.
  final int entropyBytes;

  final Random _random;

  /// {@macro default_pkce_generator}
  ///
  /// ### Parameters
  /// - [entropyBytes] — random bytes per verifier, between 32 and 96.
  ///   Defaults to 32 (a 43-character verifier).
  /// - [random] — optional randomness source; defaults to [Random.secure].
  ///   Pass a seeded [Random] only in tests.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [entropyBytes] is outside 32-96.
  DefaultPkceGenerator({this.entropyBytes = 32, Random? random})
      : _random = random ?? Random.secure() {
    if (entropyBytes < 32 || entropyBytes > 96) {
      throw IllegalArgumentException(
        'entropyBytes: Must be between 32 and 96 (got $entropyBytes)',
      );
    }
  }

  @override
  PkceCode generate() {
    final bytes = List<int>.generate(entropyBytes, (_) => _random.nextInt(256));
    final verifier = base64Url.encode(bytes).replaceAll('=', '');
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    return PkceCode(codeVerifier: verifier, codeChallenge: challenge);
  }
}
