import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;

import '../../crypto/core/password_encoder.dart' show constantTimeEquals;

/// {@template csrf_token_signer}
/// Contract for binding a CSRF token to a server-held secret.
///
/// A signed token lets a stateless repository trust a cookie value only when it
/// still carries a valid signature. An attacker who can write cookies on a
/// sibling domain can plant any token, but cannot produce a valid signature, so
/// the planted value is rejected.
///
/// ### Contract
/// - [sign] returns a self-contained value that embeds [token] and its
///   signature.
/// - [unsign] returns the original token, or `null` when the value is malformed
///   or its signature does not match.
/// - Verification must compare signatures in constant time.
///
/// ### See Also
/// - [HmacCsrfTokenSigner]
/// - [CookieCsrfTokenRepository]
/// {@endtemplate}
abstract interface class CsrfTokenSigner {
  /// Signs [token], returning an encoded value that includes the signature.
  String sign(String token);

  /// Verifies [signedToken] and returns the embedded token, or `null`.
  String? unsign(String signedToken);
}

/// {@template hmac_csrf_token_signer}
/// A [CsrfTokenSigner] using HMAC-SHA256 with a shared secret.
///
/// The signed form is `<token>.<base64url(hmac)>`; the token itself is
/// unpadded base64url and never contains the `.` delimiter. Verification
/// recomputes the MAC and compares it in constant time, so a tampered token or
/// signature is rejected without leaking where the mismatch occurred.
///
/// ### Contract and invariants
/// - The secret must be non-empty; the constructor throws
///   [IllegalArgumentException] otherwise.
/// - The signature covers the token exactly, with no length prefix.
/// - A different secret produces a different signature for the same token.
///
/// ### Notes
/// Signing proves the token was issued by a holder of the secret. It does not
/// by itself invalidate old tokens; pair it with a session-bound repository or
/// rotate the secret when tokens must be revoked.
///
/// ### Example
/// ```dart
/// final signer = HmacCsrfTokenSigner('a-long-random-secret');
/// final signed = signer.sign('raw-token');
/// assert(signer.unsign(signed) == 'raw-token');
/// assert(signer.unsign('forged.value') == null);
/// ```
///
/// ### See Also
/// - [CsrfTokenSigner]
/// {@endtemplate}
class HmacCsrfTokenSigner implements CsrfTokenSigner {
  /// Delimiter between the token and its signature.
  static const String _delimiter = '.';

  /// Secret key bytes used for the MAC.
  final List<int> _secret;

  /// {@macro hmac_csrf_token_signer}
  ///
  /// ### Parameters
  /// - [secret]: Shared secret; must not be empty.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [secret] is empty.
  HmacCsrfTokenSigner(String secret) : _secret = utf8.encode(secret) {
    if (secret.isEmpty) {
      throw IllegalArgumentException('CSRF signing secret must not be empty');
    }
  }

  @override
  String sign(String token) => '$token$_delimiter${_signature(token)}';

  @override
  String? unsign(String signedToken) {
    final separator = signedToken.lastIndexOf(_delimiter);
    if (separator <= 0 || separator == signedToken.length - 1) {
      return null;
    }

    final token = signedToken.substring(0, separator);
    final provided = signedToken.substring(separator + 1);
    final expected = _signature(token);
    return constantTimeEquals(utf8.encode(provided), utf8.encode(expected)) ? token : null;
  }

  /// Computes the unpadded base64url HMAC of [token].
  String _signature(String token) {
    final digest = Hmac(sha256, _secret).convert(utf8.encode(token)).bytes;
    return base64UrlEncode(digest).replaceAll('=', '');
  }
}
