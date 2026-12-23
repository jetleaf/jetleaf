import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../../core/user/user_details.dart';
import '../../core/user/user_details_service.dart';
import '../../crypto/core/password_encoder.dart';
import './remember_me_authentication_token.dart';
import './remember_me_token_repository.dart';

/// A remember-me mechanism: cookie issue, automatic login and cleanup.
///
/// Services are the policy object behind `RememberMeAuthenticationFilter` and
/// the form login success path. Keeping them behind one contract lets an
/// application swap hash-based cookies for persistent server-side tokens, or
/// replace the whole mechanism, without touching the filters.
///
/// ### Contract
/// - [autoLogin] returns a trusted [Authentication] when the request carries a
///   valid remember-me credential, or `null` otherwise. It must not throw for a
///   malformed or expired cookie; it clears the cookie and returns `null`.
/// - [loginSuccess] is called after an interactive login. It writes a cookie
///   only when the user asked to be remembered, and clears any stale one
///   otherwise.
/// - [loginFail] clears the cookie after a rejected login.
/// - [logout] clears the cookie and removes any server-side record.
/// - Implementations must be safe for concurrent requests.
///
/// ### Example
/// ```dart
/// final services = TokenBasedRememberMeServices(
///   'long-random-key',
///   userDetailsService,
/// );
/// final remembered = await services.autoLogin(request, response);
/// ```
///
/// ### See also
/// - [AbstractRememberMeServices]
/// - [TokenBasedRememberMeServices]
/// - [PersistentTokenBasedRememberMeServices]
abstract interface class RememberMeServices {
  /// Attempts to restore an identity from the request's remember-me cookie.
  ///
  /// ### Parameters
  /// - [request]: the incoming request.
  /// - [response]: the response that may receive a rotated or cleared cookie.
  ///
  /// ### Returns
  /// A trusted authentication, or `null` when no valid cookie is present.
  Future<Authentication?> autoLogin(ServerHttpRequest request, ServerHttpResponse response);

  /// Clears the remember-me cookie after a failed login.
  ///
  /// ### Parameters
  /// - [request]: the failed request.
  /// - [response]: the response that receives the expiring cookie.
  ///
  /// ### Returns
  /// A future completing when the cookie has been cleared.
  Future<void> loginFail(ServerHttpRequest request, ServerHttpResponse response);

  /// Issues or clears the remember-me cookie after a successful login.
  ///
  /// ### Parameters
  /// - [request]: the request, read for the remember-me parameter.
  /// - [response]: the response that receives the cookie.
  /// - [successfulAuthentication]: the trusted login result.
  ///
  /// ### Returns
  /// A future completing when the cookie has been written.
  Future<void> loginSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication successfulAuthentication);

  /// Clears the cookie and any persistent record on logout.
  ///
  /// ### Parameters
  /// - [request]: the request being logged out.
  /// - [response]: the response that receives the expiring cookie.
  /// - [authentication]: the identity being logged out, or `null` when none.
  ///
  /// ### Returns
  /// A future completing when cleanup finishes.
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication);
}

/// Base [RememberMeServices] handling the cookie mechanics.
///
/// Subclasses only decide what the cookie tokens mean: they implement
/// [processAutoLoginCookie] to validate a presented cookie and
/// [onLoginSuccess] to write one. Encoding, expiry, attribute policy and
/// cancellation live here so every mechanism behaves consistently.
///
/// ### Cookie format
/// Tokens are UTF-8 encoded, base64url encoded without padding, and joined with
/// `:`. Splitting on the encoded form keeps a username containing `:` intact,
/// unlike a single base64 blob split after decoding.
///
/// ### Contract and invariants
/// - A malformed or undecodable cookie is treated as absent and cleared.
/// - An [AuthenticationException] from [processAutoLoginCookie] clears the
///   cookie and yields `null`.
/// - The cookie is `HttpOnly` by default and `SameSite=Lax`; `Secure` is set
///   when the request is HTTPS or [secureCookie] is `true`.
/// - [loginSuccess] writes a cookie only when the request carries the
///   remember-me parameter with a value other than `false` or `off`.
///
/// ### See also
/// - [RememberMeServices]
/// - [TokenBasedRememberMeServices]
/// - [PersistentTokenBasedRememberMeServices]
abstract class AbstractRememberMeServices implements RememberMeServices {
  /// Secret used to sign token-based cookies.
  final String key;

  /// Store used to load the remembered user.
  final UserDetailsService userDetailsService;

  /// Name of the remember-me cookie.
  final String cookieName;

  /// Request parameter that asks to be remembered.
  final String parameter;

  /// How long a cookie remains valid.
  final Duration tokenValidity;

  /// Path attribute of the cookie.
  final String cookiePath;

  /// Optional domain attribute of the cookie.
  final String? cookieDomain;

  /// Forces the `Secure` cookie attribute even on plain HTTP.
  final bool secureCookie;

  /// Whether the cookie is `HttpOnly`.
  final bool httpOnly;

  /// Optional `SameSite` attribute.
  final String? sameSite;

  /// Creates the base services.
  ///
  /// ### Parameters
  /// - [key]: signing secret; it must be long, random and stable.
  /// - [userDetailsService]: loads the remembered user.
  /// - [cookieName]: cookie name; defaults to `remember-me`.
  /// - [parameter]: request parameter; defaults to `remember-me`.
  /// - [tokenValidity]: cookie lifetime; defaults to fourteen days.
  /// - [cookiePath]: cookie path; defaults to `/`.
  /// - [cookieDomain]: optional cookie domain.
  /// - [secureCookie]: force the `Secure` attribute.
  /// - [httpOnly]: whether the cookie is script-inaccessible; defaults to
  ///   `true`.
  /// - [sameSite]: `SameSite` value; defaults to `Lax`.
  const AbstractRememberMeServices(
    this.key,
    this.userDetailsService, {
    this.cookieName = 'remember-me',
    this.parameter = 'remember-me',
    this.tokenValidity = const Duration(days: 14),
    this.cookiePath = '/',
    this.cookieDomain,
    this.secureCookie = false,
    this.httpOnly = true,
    this.sameSite = 'Lax',
  });

  @override
  Future<Authentication?> autoLogin(ServerHttpRequest request, ServerHttpResponse response) async {
    final raw = request.getCookies().get(cookieName)?.getValue();
    if (raw == null || raw.isEmpty) return null;

    final cookieTokens = decodeCookie(raw);
    if (cookieTokens.isEmpty) {
      await cancelCookie(request, response);
      return null;
    }

    try {
      final authentication = await processAutoLoginCookie(cookieTokens, request, response);
      if (authentication == null) {
        await cancelCookie(request, response);
        return null;
      }
      return authentication;
    } on AuthenticationException {
      await cancelCookie(request, response);
      return null;
    }
  }

  @override
  Future<void> loginFail(ServerHttpRequest request, ServerHttpResponse response) => cancelCookie(request, response);

  @override
  Future<void> loginSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication successfulAuthentication) async {
    final requested = request.getParameter(parameter);
    if (requested == null || requested == 'false' || requested == 'off') {
      await cancelCookie(request, response);
      return;
    }
    await onLoginSuccess(request, response, successfulAuthentication);
  }

  @override
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) async {
    await cancelCookie(request, response);
    if (authentication != null) {
      await onLogout(request, response, authentication);
    }
  }

  /// Validates the decoded cookie tokens and builds the remembered identity.
  ///
  /// ### Parameters
  /// - [cookieTokens]: the decoded token parts, in the order they were written.
  /// - [request]: the incoming request.
  /// - [response]: the response that may receive a rotated cookie.
  ///
  /// ### Returns
  /// The trusted authentication, or `null` when the cookie cannot be used.
  ///
  /// ### Throws
  /// [AuthenticationException] when the cookie is malformed, expired or does
  /// not match; the base class then clears it.
  Future<Authentication?> processAutoLoginCookie(
    List<String> cookieTokens,
    ServerHttpRequest request,
    ServerHttpResponse response,
  );

  /// Writes the remember-me cookie for a successful login.
  ///
  /// ### Parameters
  /// - [request]: the request that asked to be remembered.
  /// - [response]: the response that receives the cookie.
  /// - [authentication]: the trusted login result.
  ///
  /// ### Returns
  /// A future completing when the cookie has been written.
  Future<void> onLoginSuccess(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication authentication,
  );

  /// Removes server-side state on logout.
  ///
  /// The default does nothing; the persistent implementation deletes the user's
  /// stored tokens.
  ///
  /// ### Parameters
  /// - [request]: the request being logged out.
  /// - [response]: the response after the cookie was cleared.
  /// - [authentication]: the identity being logged out, or `null`.
  ///
  /// ### Returns
  /// A future completing when cleanup finishes.
  Future<void> onLogout(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication authentication,
  ) async {}

  /// Writes [tokens] as the remember-me cookie.
  ///
  /// ### Parameters
  /// - [request]: used to decide the `Secure` attribute.
  /// - [response]: receives the `Set-Cookie` header.
  /// - [tokens]: the token parts to encode.
  ///
  /// ### Returns
  /// A future completing when the header has been added.
  Future<void> setCookie(ServerHttpRequest request, ServerHttpResponse response, List<String> tokens) async {
    final cookie = ResponseCookie(
      name: cookieName,
      value: encodeCookie(tokens),
      maxAge: tokenValidity,
      path: cookiePath,
      domain: cookieDomain,
      secure: secureCookie || request.getUri().scheme == 'https',
      httpOnly: httpOnly,
      sameSite: sameSite,
    );
    response.getHeaders().add(HttpHeaders.SET_COOKIE, cookie.toString());
  }

  /// Expires the remember-me cookie.
  ///
  /// ### Parameters
  /// - [request]: the current request.
  /// - [response]: receives the expiring `Set-Cookie` header.
  ///
  /// ### Returns
  /// A future completing when the header has been added.
  Future<void> cancelCookie(ServerHttpRequest request, ServerHttpResponse response) async {
    final cookie = ResponseCookie(
      name: cookieName,
      value: '',
      maxAge: Duration.zero,
      path: cookiePath,
      domain: cookieDomain,
      secure: secureCookie || request.getUri().scheme == 'https',
      httpOnly: httpOnly,
      sameSite: sameSite,
    );
    response.getHeaders().add(HttpHeaders.SET_COOKIE, cookie.toString());
  }

  /// Encodes [tokens] into a cookie value.
  ///
  /// ### Parameters
  /// - [tokens]: the raw token parts.
  ///
  /// ### Returns
  /// The base64url-encoded parts joined with `:`.
  String encodeCookie(List<String> tokens) => tokens
      .map((token) => base64Url.encode(utf8.encode(token)).replaceAll('=', ''))
      .join(':');

  /// Decodes a cookie value into its token parts.
  ///
  /// ### Parameters
  /// - [cookieValue]: the value previously produced by [encodeCookie].
  ///
  /// ### Returns
  /// The decoded parts, or an empty list when the value is malformed.
  List<String> decodeCookie(String cookieValue) {
    final tokens = <String>[];
    try {
      for (final part in cookieValue.split(':')) {
        final padded = part.padRight(part.length + (4 - part.length % 4) % 4, '=');
        tokens.add(utf8.decode(base64Url.decode(padded)));
      }
    } on FormatException {
      return const [];
    }
    return tokens;
  }
}

/// Remember-me services that sign a cookie with the user's password hash.
///
/// The cookie contains the username, an expiry timestamp and an HMAC-SHA256
/// signature over both plus the stored password hash and [key]. Changing the
/// password invalidates every outstanding cookie, and no server-side state is
/// needed.
///
/// ### Contract and invariants
/// - The signature is compared in constant time.
/// - An expired cookie is rejected even when the signature is valid.
/// - The password hash is never written to the cookie.
///
/// ### Notes
/// Every request that carries the cookie loads the user to recompute the
/// signature. Use [PersistentTokenBasedRememberMeServices] when that lookup is
/// too expensive or when individual sessions must be revocable.
///
/// ### Example
/// ```dart
/// final services = TokenBasedRememberMeServices('long-random-key', userDetailsService);
/// ```
///
/// ### See also
/// - [AbstractRememberMeServices]
/// - [PersistentTokenBasedRememberMeServices]
class TokenBasedRememberMeServices extends AbstractRememberMeServices {
  /// Creates the hash-based services.
  ///
  /// ### Parameters
  /// - [key]: signing secret.
  /// - [userDetailsService]: loads the remembered user.
  /// - [cookieName], [parameter], [tokenValidity], [cookiePath], [cookieDomain],
  ///   [secureCookie], [httpOnly], [sameSite]: cookie policy; see
  ///   [AbstractRememberMeServices].
  TokenBasedRememberMeServices(
    super.key,
    super.userDetailsService, {
    super.cookieName,
    super.parameter,
    super.tokenValidity,
    super.cookiePath,
    super.cookieDomain,
    super.secureCookie,
    super.httpOnly,
    super.sameSite,
  });

  @override
  Future<Authentication?> processAutoLoginCookie(
    List<String> cookieTokens,
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    if (cookieTokens.length != 3) {
      throw BadCredentialsException('Remember-me cookie has the wrong number of tokens');
    }

    final username = cookieTokens[0];
    final expiry = int.tryParse(cookieTokens[1]);
    if (expiry == null || DateTime.now().millisecondsSinceEpoch > expiry) {
      throw BadCredentialsException('Remember-me cookie has expired');
    }

    final user = await userDetailsService.loadUserByUsername(username);
    final expected = _signature(username, expiry, user.password ?? '');
    if (!constantTimeEquals(utf8.encode(expected), utf8.encode(cookieTokens[2]))) {
      throw BadCredentialsException('Remember-me cookie is not valid');
    }

    return RememberMeAuthenticationToken.authenticated(
      key: key,
      principal: user,
      authorities: user.authorities,
    );
  }

  @override
  Future<void> onLoginSuccess(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication authentication,
  ) async {
    final username = authentication.name;
    final principal = authentication.principal;
    final user = principal is UserDetails ? principal : await userDetailsService.loadUserByUsername(username);
    final expiry = DateTime.now().add(tokenValidity).millisecondsSinceEpoch;
    final signature = _signature(username, expiry, user.password ?? '');
    await setCookie(request, response, [username, '$expiry', signature]);
  }

  /// Computes the HMAC-SHA256 signature for a cookie.
  ///
  /// ### Parameters
  /// - [username]: the principal name.
  /// - [expiry]: the expiry timestamp in milliseconds.
  /// - [password]: the stored password hash, which binds the cookie to the
  ///   current password.
  ///
  /// ### Returns
  /// The hexadecimal signature.
  String _signature(String username, int expiry, String password) {
    final data = '$username:$expiry:$password';
    return Hmac(sha256, utf8.encode(key)).convert(utf8.encode(data)).toString();
  }
}

/// Remember-me services backed by a [PersistentTokenRepository].
///
/// The cookie carries a stable series and a rotating token. Every auto-login
/// reads the series, compares the token in constant time, loads the user and
/// writes a fresh token, so a copied cookie stops working after its first use.
///
/// ### Contract and invariants
/// - A missing series, a token mismatch or an expired record is rejected with
///   [BadCredentialsException].
/// - The token is rotated before the new cookie is written.
/// - Logout deletes every record of the user.
///
/// ### Example
/// ```dart
/// final services = PersistentTokenBasedRememberMeServices(
///   'long-random-key',
///   userDetailsService,
///   InMemoryTokenRepositoryImpl(),
/// );
/// ```
///
/// ### See also
/// - [AbstractRememberMeServices]
/// - [PersistentTokenRepository]
class PersistentTokenBasedRememberMeServices extends AbstractRememberMeServices {
  /// Server-side record store.
  final PersistentTokenRepository tokenRepository;

  /// Cryptographically secure source of series and token values.
  final Random _random = Random.secure();

  /// Creates the persistent services.
  ///
  /// ### Parameters
  /// - [key]: signing secret kept for compatibility with the base contract.
  /// - [userDetailsService]: loads the remembered user.
  /// - [tokenRepository]: stores the series/token records.
  /// - [cookieName], [parameter], [tokenValidity], [cookiePath], [cookieDomain],
  ///   [secureCookie], [httpOnly], [sameSite]: cookie policy; see
  ///   [AbstractRememberMeServices].
  PersistentTokenBasedRememberMeServices(
    super.key,
    super.userDetailsService,
    this.tokenRepository, {
    super.cookieName,
    super.parameter,
    super.tokenValidity,
    super.cookiePath,
    super.cookieDomain,
    super.secureCookie,
    super.httpOnly,
    super.sameSite,
  });

  @override
  Future<Authentication?> processAutoLoginCookie(
    List<String> cookieTokens,
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    if (cookieTokens.length != 2) {
      throw BadCredentialsException('Remember-me cookie has the wrong number of tokens');
    }

    final series = cookieTokens[0];
    final presented = cookieTokens[1];
    final stored = await tokenRepository.getTokenForSeries(series);
    if (stored == null) {
      throw BadCredentialsException('Remember-me token not found');
    }
    if (!constantTimeEquals(utf8.encode(presented), utf8.encode(stored.tokenValue))) {
      throw BadCredentialsException('Remember-me token does not match');
    }
    if (stored.date.add(tokenValidity).isBefore(DateTime.now())) {
      throw BadCredentialsException('Remember-me token has expired');
    }

    final user = await userDetailsService.loadUserByUsername(stored.username);
    final rotated = _generateValue();
    await tokenRepository.updateToken(series, rotated, DateTime.now());
    await setCookie(request, response, [series, rotated]);

    return RememberMeAuthenticationToken.authenticated(
      key: key,
      principal: user,
      authorities: user.authorities,
    );
  }

  @override
  Future<void> onLoginSuccess(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication authentication,
  ) async {
    final series = _generateValue();
    final token = _generateValue();
    await tokenRepository.createNewToken(RememberMeToken(
      username: authentication.name,
      series: series,
      tokenValue: token,
      date: DateTime.now(),
    ));
    await setCookie(request, response, [series, token]);
  }

  @override
  Future<void> onLogout(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication authentication,
  ) async {
    await tokenRepository.removeUserTokens(authentication.name);
  }

  /// Generates an unguessable series or token value.
  ///
  /// ### Returns
  /// Sixteen secure random bytes as unpadded base64url.
  String _generateValue() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }
}
