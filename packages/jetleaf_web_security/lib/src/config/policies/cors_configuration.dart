import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode, IllegalArgumentException;

/// {@template jetleaf_security_cors_origin_matcher}
/// Decides whether a request origin is permitted by a [CorsConfiguration].
///
/// Matching is a policy decision separate from the rest of the CORS policy, so
/// an application can replace exact matching, wildcard matching or pattern
/// matching with its own rule (for example a tenant registry or a dynamic
/// allow list) without subclassing [CorsConfiguration].
///
/// ### Contract and invariants
/// - [matches] is pure: it must not mutate the configuration or keep state
///   between calls.
/// - A matcher is consulted for every request that carries an `Origin` header.
/// - Returning `true` only grants the origin; the value written to
///   `Access-Control-Allow-Origin` is still derived from the configuration's
///   origin lists.
///
/// ### See also
/// - [DefaultCorsOriginMatcher]
/// - [CorsConfiguration]
/// {@endtemplate}
abstract interface class CorsOriginMatcher {
  /// Returns whether [origin] may access the resource described by
  /// [configuration].
  ///
  /// ### Parameters
  /// - [origin]: The value of the request's `Origin` header.
  /// - [configuration]: The policy being evaluated; matchers read its origin
  ///   lists and any other policy fields they care about.
  ///
  /// ### Returns
  /// `true` when the origin is allowed, `false` otherwise.
  bool matches(String origin, CorsConfiguration configuration);
}

/// {@template jetleaf_security_default_cors_origin_matcher}
/// The default [CorsOriginMatcher]: exact origins, a `*` wildcard and
/// shell-style origin patterns.
///
/// An origin matches when any of the following is true:
/// - [CorsConfiguration.allowedOrigins] contains `*`.
/// - [CorsConfiguration.allowedOrigins] contains the origin verbatim.
/// - One of [CorsConfiguration.allowedOriginPatterns] matches it, where `*`
///   stands for any sequence of characters and `?` for exactly one character.
///
/// Patterns are matched case-insensitively against the whole origin. They are
/// intended for shapes such as `https://*.example.com` or
/// `https://app-??.example.com`; port lists and other structured pattern
/// syntax are not supported and are matched literally.
///
/// ### Example
/// ```dart
/// const matcher = DefaultCorsOriginMatcher();
/// const config = CorsConfiguration(
///   allowedOrigins: [],
///   allowedOriginPatterns: ['https://*.example.com'],
/// );
/// print(matcher.matches('https://app.example.com', config)); // true
/// print(matcher.matches('https://evil.test', config)); // false
/// ```
///
/// ### See also
/// - [CorsOriginMatcher]
/// - [CorsConfiguration]
/// {@endtemplate}
final class DefaultCorsOriginMatcher with EqualsAndHashCode implements CorsOriginMatcher {
  /// {@macro jetleaf_security_default_cors_origin_matcher}
  const DefaultCorsOriginMatcher();

  @override
  bool matches(String origin, CorsConfiguration configuration) {
    if (configuration.allowedOrigins.contains('*')) {
      return true;
    }
    if (configuration.allowedOrigins.contains(origin)) {
      return true;
    }
    for (final pattern in configuration.allowedOriginPatterns) {
      if (_matchesPattern(pattern, origin)) {
        return true;
      }
    }
    return false;
  }

  /// Compiles one shell-style [pattern] and tests it against [origin].
  ///
  /// `*` becomes any sequence, `?` becomes one character and every other
  /// character is escaped, so a pattern can never be interpreted as raw regex.
  static bool _matchesPattern(String pattern, String origin) {
    final expression = StringBuffer('^');
    for (var index = 0; index < pattern.length; index++) {
      final character = pattern[index];
      if (character == '*') {
        expression.write('.*');
      } else if (character == '?') {
        expression.write('.');
      } else {
        expression.write(RegExp.escape(character));
      }
    }
    expression.write(r'$');
    return RegExp(expression.toString(), caseSensitive: false).hasMatch(origin);
  }

  /// Contributes the runtime type to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType];
}

/// {@template jetleaf_security_cors_configuration}
/// Configures Cross-Origin Resource Sharing (CORS) policies for a `CorsFilter`.
///
/// The configuration is immutable and safe to share across chains. It describes
/// which origins, methods and headers are permitted, which response headers are
/// exposed to browser clients, whether credentials are allowed, and how long a
/// preflight result may be cached.
///
/// Origins can be listed exactly, as a `*` wildcard, or as patterns. Matching is
/// delegated to an [originMatcher] so applications can supply their own rule.
///
/// ### Contract and invariants
/// - A wildcard in [allowedOrigins] grants access to any origin. It must not be
///   combined with [allowCredentials]: browsers reject `Access-Control-Allow-
///   Origin: *` on credentialed requests and echoing the caller's origin would
///   defeat the same-origin policy. [validate] rejects that combination.
/// - [allowedOriginPatterns] are matched by the default matcher with `*` and
///   `?` wildcards, and always echo the concrete origin.
/// - [allowedMethods] and [allowedHeaders] are compared case-insensitively by
///   the filter.
/// - An empty [exposedHeaders] list emits no `Access-Control-Expose-Headers`
///   header.
/// - [maxAgeSeconds] controls the `Access-Control-Max-Age` preflight cache.
///
/// ### Example
/// ```dart
/// const config = CorsConfiguration(
///   allowedOrigins: ['https://app.example.com'],
///   allowedOriginPatterns: ['https://*.example.com'],
///   allowedMethods: ['GET', 'POST'],
///   allowCredentials: true,
/// );
/// ```
/// {@endtemplate}
class CorsConfiguration with EqualsAndHashCode {
  /// {@template jetleaf_security_cors_configuration_allowed_origins}
  /// Allowed request origins (for example `['https://app.example.com']` or
  /// `['*']`).
  ///
  /// An exact entry is compared verbatim. The `*` entry allows every origin and
  /// is mutually exclusive with [allowCredentials].
  /// {@endtemplate}
  final List<String> allowedOrigins;

  /// {@template jetleaf_security_cors_configuration_allowed_origin_patterns}
  /// Shell-style origin patterns matched in addition to [allowedOrigins].
  ///
  /// `*` matches any sequence of characters and `?` matches one character, for
  /// example `https://*.example.com`. A pattern match always echoes the
  /// concrete origin in `Access-Control-Allow-Origin`, because a pattern is not
  /// a valid header value.
  /// {@endtemplate}
  final List<String> allowedOriginPatterns;

  /// {@template jetleaf_security_cors_configuration_allowed_methods}
  /// Allowed HTTP methods (for example `['GET', 'POST', 'PUT', 'DELETE',
  /// 'OPTIONS']`).
  /// {@endtemplate}
  final List<String> allowedMethods;

  /// {@template jetleaf_security_cors_configuration_allowed_headers}
  /// Allowed request headers (for example `['Authorization', 'Content-Type']`).
  /// {@endtemplate}
  final List<String> allowedHeaders;

  /// {@template jetleaf_security_cors_configuration_exposed_headers}
  /// Response headers exposed to browser clients.
  /// {@endtemplate}
  final List<String> exposedHeaders;

  /// {@template jetleaf_security_cors_configuration_allow_credentials}
  /// Whether credentials (cookies, authorization headers) are supported.
  ///
  /// When `true`, [allowedOrigins] must not contain `*`.
  /// {@endtemplate}
  final bool allowCredentials;

  /// {@template jetleaf_security_cors_configuration_max_age}
  /// Preflight cache duration in seconds.
  /// {@endtemplate}
  final int? maxAgeSeconds;

  /// {@template jetleaf_security_cors_configuration_origin_matcher}
  /// Strategy deciding whether an origin is permitted.
  ///
  /// Defaults to [DefaultCorsOriginMatcher]; supply another
  /// [CorsOriginMatcher] to replace exact/wildcard/pattern matching entirely.
  /// {@endtemplate}
  final CorsOriginMatcher originMatcher;

  /// {@macro jetleaf_security_cors_configuration}
  const CorsConfiguration({
    this.allowedOrigins = const ['*'],
    this.allowedOriginPatterns = const [],
    this.allowedMethods = const ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
    this.allowedHeaders = const ['Authorization', 'Content-Type', 'X-XSRF-TOKEN'],
    this.exposedHeaders = const [],
    this.allowCredentials = false,
    this.maxAgeSeconds = 3600,
    this.originMatcher = const DefaultCorsOriginMatcher(),
  });

  /// Validates that the policy can be represented in HTTP response headers.
  ///
  /// Called by `CorsFilter` when it is constructed, so an impossible policy
  /// fails at configuration time rather than silently echoing arbitrary
  /// origins at runtime.
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when [allowCredentials] is `true` and
  ///   [allowedOrigins] contains `*`. List the origins explicitly or move the
  ///   wildcard into [allowedOriginPatterns].
  void validate() {
    if (allowCredentials && allowedOrigins.contains('*')) {
      throw IllegalArgumentException(
        'CorsConfiguration cannot combine allowedOrigins ["*"] with '
        'allowCredentials: true because the wildcard cannot be used with '
        'credentialed requests. List the allowed origins explicitly or use '
        'allowedOriginPatterns instead.',
      );
    }
  }

  /// Resolves the `Access-Control-Allow-Origin` value for [origin].
  ///
  /// The [originMatcher] decides whether [origin] is permitted. When it is, the
  /// result is `*` if [allowedOrigins] contains the wildcard and credentials are
  /// not allowed; otherwise the concrete [origin] is echoed, which is required
  /// for patterns and credentialed requests.
  ///
  /// ### Parameters
  /// - [origin]: The value of the request's `Origin` header.
  ///
  /// ### Returns
  /// The header value to emit, or `null` when the origin is not permitted.
  ///
  /// ### Example
  /// ```dart
  /// const config = CorsConfiguration(allowedOrigins: ['https://app.example.com']);
  /// print(config.resolveAllowedOrigin('https://app.example.com'));
  /// // https://app.example.com
  /// print(config.resolveAllowedOrigin('https://evil.example.com')); // null
  /// ```
  String? resolveAllowedOrigin(String origin) {
    if (!originMatcher.matches(origin, this)) {
      return null;
    }
    if (allowedOrigins.contains('*') && !allowCredentials) {
      return '*';
    }
    return origin;
  }

  /// Contributes the runtime type and every policy field to equality and
  /// hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    allowedOrigins,
    allowedOriginPatterns,
    allowedMethods,
    allowedHeaders,
    exposedHeaders,
    allowCredentials,
    maxAgeSeconds,
    originMatcher,
  ];
}
