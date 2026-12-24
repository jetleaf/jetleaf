import 'dart:convert';
import 'dart:math';

import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfToken;

import './csrf_token.dart';

/// {@template csrf_token_request_handler}
/// Strategy that decides how a CSRF token is exposed to the client and how a
/// submitted token is resolved back to its raw value.
///
/// The repository owns storage; the request handler owns presentation. Keeping
/// them separate lets an application change masking without changing where the
/// token lives, or move the token from a cookie to a session without changing
/// how views render it.
///
/// ### Contract
/// - [resolveCsrfTokenValue] reads the header named by
///   [CsrfToken.headerName], then the parameter named by
///   [CsrfToken.parameterName], and returns the raw token value or `null`.
/// - [handle] runs for safe requests, exposes the token (possibly transformed)
///   through [CsrfToken.DEFAULT_ATTRIBUTE_NAME], and must continue the chain.
/// - Implementations must not throw for malformed client input; a value that
///   cannot be resolved is reported as `null`.
///
/// ### Who implements this
/// [PlainCsrfTokenRequestHandler] exposes the raw value and
/// [XorCsrfTokenRequestHandler] the default, which masks it per request.
///
/// ### See Also
/// - [CsrfToken]
/// - [CsrfTokenRepository]
/// {@endtemplate}
abstract interface class CsrfTokenRequestHandler {
  /// Resolves the raw token value submitted with [request].
  ///
  /// ### Parameters
  /// - [request]: The incoming request carrying a header or parameter.
  /// - [csrfToken]: The expected token; only its field names are consulted.
  ///
  /// ### Returns
  /// The submitted token in raw form, or `null` when absent or malformed.
  Future<String?> resolveCsrfTokenValue(ServerHttpRequest request, CsrfToken csrfToken);

  /// Exposes [csrfToken] to the request and continues [chain].
  ///
  /// ### Parameters
  /// - [request]: The request that receives the token attribute.
  /// - [response]: The response forwarded to the chain.
  /// - [csrfToken]: The token issued or loaded for this request.
  /// - [chain]: The remaining filter chain.
  ///
  /// ### Returns
  /// A future completing when the chain finishes.
  Future<void> handle(
    ServerHttpRequest request,
    ServerHttpResponse response,
    CsrfToken csrfToken,
    FilterChain chain,
  );
}

/// {@template plain_csrf_token_request_handler}
/// A [CsrfTokenRequestHandler] that exposes and accepts the raw token value.
///
/// It preserves the classic double-submit behavior: the value rendered for the
/// client is exactly the value stored by the repository, so a token copied from
/// a cookie or a form field can be echoed unchanged in the header.
///
/// ### Contract and invariants
/// - No transformation is applied in either direction.
/// - The token is stored under [CsrfToken.DEFAULT_ATTRIBUTE_NAME].
///
/// ### Notes
/// The raw value is vulnerable to BREACH-style compression attacks when it is
/// embedded in a compressed response body. Use [XorCsrfTokenRequestHandler]
/// for that reason unless a client requires the unmasked value.
///
/// ### Example
/// ```dart
/// final filter = CsrfFilter(
///   requestHandler: const PlainCsrfTokenRequestHandler(),
/// );
/// ```
///
/// ### See Also
/// - [XorCsrfTokenRequestHandler]
/// {@endtemplate}
class PlainCsrfTokenRequestHandler implements CsrfTokenRequestHandler {
  /// {@macro plain_csrf_token_request_handler}
  const PlainCsrfTokenRequestHandler();

  @override
  Future<String?> resolveCsrfTokenValue(ServerHttpRequest request, CsrfToken csrfToken) async => _readSubmittedToken(request, csrfToken);

  @override
  Future<void> handle(
    ServerHttpRequest request,
    ServerHttpResponse response,
    CsrfToken csrfToken,
    FilterChain chain,
  ) async {
    request.setAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME, csrfToken);
    await chain.next(request, response);
  }
}

/// {@template xor_csrf_token_request_handler}
/// A [CsrfTokenRequestHandler] that masks the token with a fresh random mask on
/// every request, mitigating BREACH-style response compression attacks.
///
/// The exposed value is `base64url(mask).base64url(mask XOR tokenBytes)`. Each
/// call to [handle] draws a new mask, so the same secret renders differently
/// every time and cannot be recovered by watching repeated responses. When a
/// client echoes the masked value, [resolveCsrfTokenValue] removes the mask
/// before the filter compares it; a value that is not in the masked format is
/// returned unchanged, so raw header values keep working.
///
/// ### Contract and invariants
/// - Masking is reversible only with the mask carried by the value itself.
/// - A malformed masked value resolves to `null` rather than throwing.
/// - Raw values are accepted for compatibility with clients that read the
///   repository token directly.
///
/// ### Notes
/// Masking protects the rendering of the token, not its storage. The repository
/// still stores the raw secret, and the cookie double-submit repository writes
/// the raw value to the cookie so JavaScript clients can read it.
///
/// ### Example
/// ```dart
/// final handler = XorCsrfTokenRequestHandler();
/// // The attribute now holds a masked token, different on every request.
/// ```
///
/// ### See Also
/// - [PlainCsrfTokenRequestHandler]
/// {@endtemplate}
class XorCsrfTokenRequestHandler implements CsrfTokenRequestHandler {
  /// {@template xor_csrf_token_request_handler.random}
  /// Source of mask bytes; secure by default.
  /// {@endtemplate}
  final Random _random;

  /// {@macro xor_csrf_token_request_handler}
  ///
  /// ### Parameters
  /// - [random]: Optional byte source, mainly for deterministic tests. Defaults
  ///   to [Random.secure].
  XorCsrfTokenRequestHandler({Random? random}) : _random = random ?? Random.secure();

  @override
  Future<String?> resolveCsrfTokenValue(ServerHttpRequest request, CsrfToken csrfToken) async {
    final submitted = _readSubmittedToken(request, csrfToken);
    if (submitted == null || submitted.isEmpty) {
      return null;
    }
    return _unmask(submitted) ?? submitted;
  }

  @override
  Future<void> handle(
    ServerHttpRequest request,
    ServerHttpResponse response,
    CsrfToken csrfToken,
    FilterChain chain,
  ) async {
    request.setAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME, csrfToken.withToken(_mask(csrfToken.token)));
    await chain.next(request, response);
  }

  /// Masks [token] with a fresh random mask of the same byte length.
  String _mask(String token) {
    final tokenBytes = utf8.encode(token);
    final mask = List<int>.generate(tokenBytes.length, (_) => _random.nextInt(256));
    final masked = List<int>.generate(tokenBytes.length, (i) => tokenBytes[i] ^ mask[i]);
    return '${_encode(mask)}.${_encode(masked)}';
  }

  /// Reverses [_mask], or returns `null` when [value] is not a valid masked
  /// token.
  String? _unmask(String value) {
    final separator = value.indexOf('.');
    if (separator <= 0 || separator == value.length - 1) {
      return null;
    }

    final List<int> mask;
    final List<int> masked;
    try {
      mask = base64Url.decode(base64Url.normalize(value.substring(0, separator)));
      masked = base64Url.decode(base64Url.normalize(value.substring(separator + 1)));
    } on FormatException {
      return null;
    }

    if (mask.isEmpty || mask.length != masked.length) {
      return null;
    }

    final tokenBytes = List<int>.generate(mask.length, (i) => mask[i] ^ masked[i]);
    try {
      return utf8.decode(tokenBytes);
    } on FormatException {
      return null;
    }
  }

  /// Encodes [bytes] as unpadded base64url.
  static String _encode(List<int> bytes) => base64UrlEncode(bytes).replaceAll('=', '');
}

/// Reads the submitted token from the configured header, then the configured
/// parameter, returning `null` when neither carries a non-empty value.
String? _readSubmittedToken(ServerHttpRequest request, CsrfToken csrfToken) {
  final header = request.getHeaders().getFirst(csrfToken.headerName);
  if (header != null && header.isNotEmpty) {
    return header;
  }
  final parameter = request.getParameter(csrfToken.parameterName);
  return parameter != null && parameter.isNotEmpty ? parameter : null;
}
