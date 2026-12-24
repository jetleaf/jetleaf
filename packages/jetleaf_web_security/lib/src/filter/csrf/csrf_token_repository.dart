import 'dart:convert';
import 'dart:math';

import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfToken;

import './csrf_token.dart';
import './csrf_token_signer.dart';

/// {@template csrf_token_repository}
/// Contract for loading, saving, rotating and clearing a [CsrfToken].
///
/// The repository is the single owner of token storage. A filter asks it for
/// the token expected on this request, writes a newly issued token back, and
/// calls [rotateToken] or [clearToken] when the authentication state changes.
/// Storage can be a cookie (stateless double submit), the HTTP session
/// (server-bound), or any application-defined store.
///
/// ### Contract and invariants
/// - [loadToken] returns `null` when no usable token is present; it never
///   throws for malformed client input.
/// - [saveToken] with a `null` token removes the stored token.
/// - [generateToken] returns a fresh, high-entropy token carrying the
///   repository's [headerName] and [parameterName].
/// - Implementations must be safe to call concurrently for different
///   requests.
///
/// ### Notes
/// Rotation is only a real defense against token fixation when the stored
/// token is bound to something the attacker cannot set - the session, or a
/// signed value. For unsigned cookie double submit, rotating replaces the
/// cookie but does not invalidate a value the attacker already knows.
///
/// ### See Also
/// - [CookieCsrfTokenRepository]
/// - [SessionCsrfTokenRepository]
/// - [CsrfToken]
/// {@endtemplate}
abstract class CsrfTokenRepository {
  /// Source of randomness for [generateToken].
  final Random _random = Random.secure();

  /// Header name carried by generated tokens.
  String obtainHeaderName();

  /// Form or query parameter name carried by generated tokens.
  String obtainParameterName();

  /// Loads the token expected for [request].
  ///
  /// ### Parameters
  /// - [request]: The incoming request.
  ///
  /// ### Returns
  /// The stored token, or `null` when absent, empty, expired or invalid.
  Future<CsrfToken?> loadToken(ServerHttpRequest request);

  /// Saves [token] for [request], or removes it when [token] is `null`.
  ///
  /// ### Parameters
  /// - [token]: The token to persist, or `null` to clear.
  /// - [request]: The request being processed.
  /// - [response]: The response that may carry a `Set-Cookie` header.
  Future<void> saveToken(CsrfToken? token, ServerHttpRequest request, ServerHttpResponse response);

  /// Generates a new token with 32 secure random bytes encoded as unpadded
  /// base64url.
  ///
  /// ### Parameters
  /// - [request]: The request the token is generated for.
  ///
  /// ### Returns
  /// A fresh [CsrfToken] using [headerName] and [parameterName].
  CsrfToken generateToken(ServerHttpRequest request) {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return CsrfToken(
      token: base64UrlEncode(bytes).replaceAll('=', ''),
      headerName: obtainHeaderName(),
      parameterName: obtainParameterName(),
    );
  }

  /// Replaces any stored token with a fresh one and returns it.
  ///
  /// Call it when the request's trust level changes, such as after a
  /// successful authentication, so a token obtained before the change no
  /// longer validates.
  ///
  /// ### Parameters
  /// - [request]: The request being processed.
  /// - [response]: The response that may carry the new token.
  ///
  /// ### Returns
  /// The newly stored token.
  Future<CsrfToken?> rotateToken(ServerHttpRequest request, ServerHttpResponse response) async {
    final token = generateToken(request);
    await saveToken(token, request, response);
    return token;
  }

  /// Removes the stored token, typically on logout.
  ///
  /// ### Parameters
  /// - [request]: The request being processed.
  /// - [response]: The response that may expire a token cookie.
  Future<void> clearToken(ServerHttpRequest request, ServerHttpResponse response) => saveToken(null, request, response);
}

/// {@template cookie_csrf_token_repository}
/// A [CsrfTokenRepository] storing the token in a cookie for stateless
/// double-submit validation.
///
/// On a safe request the filter writes the token to a cookie; on an unsafe
/// request the client echoes it in a header and the filter compares the two.
/// This is the default repository and preserves the classic behavior, while
/// exposing the cookie attributes that were previously hard-coded.
///
/// ### Contract and invariants
/// - The cookie value is the raw token unless [signer] is set, in which case it
///   is the signed form and [loadToken] rejects a value whose signature fails.
/// - [httpOnly] defaults to `false` because a JavaScript client must read the
///   cookie to echo it. Enable it only when forms are rendered server-side.
/// - The `Secure` attribute is written when [secure] is true or when the
///   request URI scheme is `https`.
/// - Clearing writes an expired cookie with `Max-Age=0`.
///
/// ### Notes
/// Behind a TLS-terminating proxy the request scheme seen by the application
/// is often `http`, so automatic `Secure` detection is silently skipped. Set
/// [secure] to `true` when the proxy terminates TLS and forwards plain HTTP, or
/// make the deployment forward the original scheme into the request URI.
/// The `X-Forwarded-Proto` header is deliberately not trusted here because any
/// client can send it.
///
/// ### Example
/// ```dart
/// final repository = CookieCsrfTokenRepository(
///   signer: HmacCsrfTokenSigner('a-long-random-secret'),
///   sameSite: 'Strict',
///   secure: true,
/// );
/// ```
///
/// ### See Also
/// - [SessionCsrfTokenRepository]
/// - [CsrfTokenSigner]
/// {@endtemplate}
class CookieCsrfTokenRepository extends CsrfTokenRepository {
  /// Default cookie name.
  static const String DEFAULT_COOKIE_NAME = 'XSRF-TOKEN';

  /// Default header name.
  static const String DEFAULT_HEADER_NAME = 'X-XSRF-TOKEN';

  /// Default parameter name.
  static const String DEFAULT_PARAMETER_NAME = '_csrf';

  final String headerName;

  final String parameterName;

  /// Name of the cookie holding the token.
  final String cookieName;

  /// `Path` attribute of the token cookie.
  final String cookiePath;

  /// `Domain` attribute of the token cookie, or `null` for a host-only cookie.
  final String? cookieDomain;

  /// `SameSite` attribute (`Strict`, `Lax`, `None`) or `null` to omit it.
  final String? sameSite;

  /// Whether the cookie carries `HttpOnly`.
  final bool httpOnly;

  /// Whether the cookie always carries `Secure`.
  final bool secure;

  /// `Max-Age` of the token cookie; a negative duration omits the attribute.
  final Duration maxAge;

  /// Optional signer that binds the cookie value to a server secret.
  final CsrfTokenSigner? signer;

  /// {@macro cookie_csrf_token_repository}
  ///
  /// ### Parameters
  /// - [cookieName]: Cookie holding the token.
  /// - [headerName]: Header accepted on unsafe requests.
  /// - [parameterName]: Form or query parameter accepted on unsafe requests.
  /// - [cookiePath]: Cookie path, `/` by default.
  /// - [cookieDomain]: Optional cookie domain.
  /// - [sameSite]: `SameSite` value, `Lax` by default.
  /// - [httpOnly]: Whether to hide the cookie from scripts; `false` by default.
  /// - [secure]: Whether to force the `Secure` attribute.
  /// - [maxAge]: Cookie lifetime; session cookie by default.
  /// - [signer]: Optional signer for stateless verification.
  CookieCsrfTokenRepository({
    this.cookieName = DEFAULT_COOKIE_NAME,
    this.headerName = DEFAULT_HEADER_NAME,
    this.parameterName = DEFAULT_PARAMETER_NAME,
    this.cookiePath = '/',
    this.cookieDomain,
    this.sameSite = 'Lax',
    this.httpOnly = false,
    this.secure = false,
    this.maxAge = const Duration(seconds: -1),
    this.signer,
  });

  @override
  String obtainHeaderName() => headerName;

  @override
  String obtainParameterName() => parameterName;

  @override
  Future<CsrfToken?> loadToken(ServerHttpRequest request) async {
    final cookie = request.getCookies().get(cookieName);
    if (cookie == null) {
      return null;
    }

    final value = cookie.getValue();
    if (value.isEmpty) {
      return null;
    }

    final signer = this.signer;
    final token = signer == null ? value : signer.unsign(value);
    if (token == null || token.isEmpty) {
      return null;
    }

    return CsrfToken(token: token, headerName: headerName, parameterName: parameterName);
  }

  @override
  Future<void> saveToken(CsrfToken? token, ServerHttpRequest request, ServerHttpResponse response) async {
    final signer = this.signer;
    final value = token == null ? '' : (signer?.sign(token.token) ?? token.token);
    final cookie = ResponseCookie(
      name: cookieName,
      value: value,
      path: cookiePath,
      domain: cookieDomain,
      sameSite: sameSite,
      httpOnly: httpOnly,
      secure: secure || request.getUri().scheme == 'https',
      maxAge: token == null ? Duration.zero : maxAge,
    );
    response.getHeaders().add('Set-Cookie', cookie.toString());
  }
}

/// {@template session_csrf_token_repository}
/// A [CsrfTokenRepository] binding the token to the HTTP session.
///
/// Because the expected token lives server-side under the session, an attacker
/// who plants a cookie cannot choose it, and [rotateToken] on authentication
/// genuinely invalidates the pre-authentication value. This is the stronger
/// option for stateful applications.
///
/// ### Contract and invariants
/// - The token is stored under [sessionAttributeName] as a string.
/// - [loadToken] reads an existing session without creating one.
/// - [saveToken] creates a session when none exists, so the first safe request
///   establishes it.
/// - Clearing removes the attribute but does not invalidate the session;
///   logout owns that decision.
///
/// ### Notes
/// A request without a session (stateless clients) never receives a token from
/// this repository. Use [CookieCsrfTokenRepository] for those.
///
/// ### Example
/// ```dart
/// final repository = SessionCsrfTokenRepository(headerName: 'X-CSRF-TOKEN');
/// ```
///
/// ### See Also
/// - [CookieCsrfTokenRepository]
/// {@endtemplate}
class SessionCsrfTokenRepository extends CsrfTokenRepository {
  /// Default session attribute name.
  static const String DEFAULT_SESSION_ATTRIBUTE_NAME = 'jetleaf.security.csrf.token';

  final String headerName;

  final String parameterName;

  /// Session attribute holding the token string.
  final String sessionAttributeName;

  /// {@macro session_csrf_token_repository}
  ///
  /// ### Parameters
  /// - [headerName]: Header accepted on unsafe requests.
  /// - [parameterName]: Form or query parameter accepted on unsafe requests.
  /// - [sessionAttributeName]: Key used inside the session.
  SessionCsrfTokenRepository({
    this.headerName = CookieCsrfTokenRepository.DEFAULT_HEADER_NAME,
    this.parameterName = CookieCsrfTokenRepository.DEFAULT_PARAMETER_NAME,
    this.sessionAttributeName = DEFAULT_SESSION_ATTRIBUTE_NAME,
  });

  @override
  String obtainHeaderName() => headerName;

  @override
  String obtainParameterName() => parameterName;

  @override
  Future<CsrfToken?> loadToken(ServerHttpRequest request) async {
    final session = request.getSession(false);
    final value = session?.getAttribute(sessionAttributeName);
    if (value is! String || value.isEmpty) {
      return null;
    }
    return CsrfToken(token: value, headerName: headerName, parameterName: parameterName);
  }

  @override
  Future<void> saveToken(CsrfToken? token, ServerHttpRequest request, ServerHttpResponse response) async {
    if (token == null) {
      request.getSession(false)?.removeAttribute(sessionAttributeName);
      return;
    }
    request.getSession()?.setAttribute(sessionAttributeName, token.token);
  }
}
