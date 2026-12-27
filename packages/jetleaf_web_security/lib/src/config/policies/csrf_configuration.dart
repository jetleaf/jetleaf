import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../filter/chain/security_filter_chain.dart' show PathPatternMatcher, RequestMatcher;

/// {@template jetleaf_security_csrf_configuration}
/// Configures Cross-Site Request Forgery (CSRF) protection for a `CsrfFilter`.
///
/// The configuration is immutable and selects the cookie/header pair used for
/// the double-submit token pattern, the attributes of the token cookie, whether
/// protection is active at all, and which requests are exempt.
///
/// ### Contract and invariants
/// - [enabled] is true by default; disabled configurations bypass the filter
///   entirely.
/// - [cookieName] identifies the cookie holding the token issued on safe
///   requests.
/// - [headerName] identifies the request header that must echo that token on
///   unsafe requests.
/// - [parameterName] identifies the form or query parameter accepted as a
///   fallback.
/// - [ignoringRequestMatchers] holds arbitrary matchers; [ignoringRequestPaths]
///   is the legacy prefix form converted by [obtainEffectiveIgnoringMatchers].
/// - An empty legacy path exempts nothing and `/` exempts only the root path.
///
/// ### Cookie attributes
/// [cookieSameSite] defaults to `Lax`, [cookieHttpOnly] to `false` (a
/// JavaScript double-submit client must read the cookie), and [cookiePath] to
/// `/`. [secure] forces the `Secure` attribute; otherwise it is written only
/// when the request URI scheme is `https`.
///
/// ### Notes
/// Behind a TLS-terminating proxy the application often sees an `http` request
/// URI even though the browser used `https`, so automatic `Secure` detection is
/// skipped. Set [secure] to `true` in that deployment instead of relying on the
/// scheme.
///
/// ### Example
/// ```dart
/// const config = CsrfConfiguration(
///   cookieName: 'XSRF-TOKEN',
///   headerName: 'X-XSRF-TOKEN',
///   ignoringRequestPaths: ['/webhooks/'],
///   cookieSameSite: 'Strict',
/// );
/// ```
/// {@endtemplate}
class CsrfConfiguration with EqualsAndHashCode {
  /// Whether CSRF protection is enabled.
  final bool enabled;

  /// Cookie name storing the CSRF token. Defaults to `'XSRF-TOKEN'`.
  final String cookieName;

  /// Request header name carrying the CSRF token. Defaults to `'X-XSRF-TOKEN'`.
  final String headerName;

  /// Form or query parameter name carrying the CSRF token. Defaults to
  /// `'_csrf'`.
  final String parameterName;

  /// Path prefixes exempt from CSRF validation (for example webhook
  /// endpoints).
  ///
  /// This legacy form is converted to matchers by
  /// [obtainEffectiveIgnoringMatchers]. Matching is segment-aware, so `/api/webhook`
  /// does not exempt `/api/webhook_secret`, `/` exempts only the root path, and
  /// an empty string exempts nothing.
  final List<String> ignoringRequestPaths;

  /// Matchers exempt from CSRF validation.
  ///
  /// Prefer this over [ignoringRequestPaths]: any [RequestMatcher] - path,
  /// method, header or a custom predicate - can express an exemption exactly.
  final List<RequestMatcher> ignoringRequestMatchers;

  /// Whether the CSRF cookie always carries the `Secure` attribute.
  final bool secure;

  /// `Path` attribute of the CSRF cookie. Defaults to `'/'`.
  final String cookiePath;

  /// `Domain` attribute of the CSRF cookie, or `null` for a host-only cookie.
  final String? cookieDomain;

  /// `SameSite` attribute of the CSRF cookie. Defaults to `'Lax'`; `null`
  /// omits it.
  final String? cookieSameSite;

  /// Whether the CSRF cookie carries `HttpOnly`.
  ///
  /// Defaults to `false` because the double-submit pattern relies on a script
  /// reading the cookie. Enable it for server-rendered forms that submit the
  /// token from a hidden field or for a session-bound repository.
  final bool cookieHttpOnly;

  /// `Max-Age` of the CSRF cookie; a negative duration makes it a session
  /// cookie.
  final Duration cookieMaxAge;

  /// {@macro jetleaf_security_csrf_configuration}
  const CsrfConfiguration({
    this.enabled = true,
    this.cookieName = 'XSRF-TOKEN',
    this.headerName = 'X-XSRF-TOKEN',
    this.parameterName = '_csrf',
    this.ignoringRequestPaths = const [],
    this.ignoringRequestMatchers = const [],
    this.secure = false,
    this.cookiePath = '/',
    this.cookieDomain,
    this.cookieSameSite = 'Lax',
    this.cookieHttpOnly = false,
    this.cookieMaxAge = const Duration(seconds: -1),
  });

  /// Disabled CSRF configuration (commonly used for stateless JWT APIs).
  ///
  /// Use this for stateless APIs that authenticate with tokens and do not rely
  /// on ambient credentials such as cookies.
  const CsrfConfiguration.disabled()
    : enabled = false,
      cookieName = 'XSRF-TOKEN',
      headerName = 'X-XSRF-TOKEN',
      parameterName = '_csrf',
      ignoringRequestPaths = const [],
      ignoringRequestMatchers = const [],
      secure = false,
      cookiePath = '/',
      cookieDomain = null,
      cookieSameSite = 'Lax',
      cookieHttpOnly = false,
      cookieMaxAge = const Duration(seconds: -1);

  /// All exemptions expressed as matchers.
  ///
  /// Combines [ignoringRequestMatchers] with the matchers derived from
  /// [ignoringRequestPaths]. A legacy path becomes an exact matcher plus a
  /// subtree matcher, so `/api/webhook` covers `/api/webhook` and
  /// `/api/webhook/...` but not `/api/webhook_secret`.
  ///
  /// ### Returns
  /// A new list of [RequestMatcher] instances; empty when nothing is exempt.
  List<RequestMatcher> obtainEffectiveIgnoringMatchers() => [
    ...ignoringRequestMatchers,
    for (final path in ignoringRequestPaths) ..._matchersForPath(path),
  ];

  /// Converts one legacy path prefix into matchers.
  ///
  /// A trailing slash is ignored except for the root path. An empty prefix
  /// yields no matcher, and `/` yields only the root matcher.
  ///
  /// ### Parameters
  /// - [path]: The configured prefix.
  ///
  /// ### Returns
  /// Zero, one or two matchers covering the exact path and its subtree.
  static List<RequestMatcher> _matchersForPath(String path) {
    final normalized = path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;
    if (normalized.isEmpty) {
      return const [];
    }
    if (normalized == '/') {
      return [PathPatternMatcher('/')];
    }
    return [PathPatternMatcher(normalized), PathPatternMatcher('$normalized/**')];
  }

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    enabled,
    cookieName,
    headerName,
    parameterName,
    ignoringRequestPaths,
    ignoringRequestMatchers,
    secure,
    cookiePath,
    cookieDomain,
    cookieSameSite,
    cookieHttpOnly,
    cookieMaxAge,
  ];
}
