import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template csrf_token}
/// A CSRF token together with the names used to submit it.
///
/// A token is an opaque, high-entropy string that the server issued and can
/// later verify. It carries the request header and form parameter names that
/// the client must use to echo it back, so a [CsrfToken] is self-describing:
/// the filter, a template or an API client can render the right field without
/// reaching into configuration.
///
/// ### Contract and invariants
/// - [token] is never interpreted by this type; it is compared by the CSRF
///   filter in constant time.
/// - [headerName] and [parameterName] are the two accepted submission
///   locations, header first.
/// - Equality covers all three values, so two tokens with the same secret but
///   different field names are different values.
///
/// ### Example
/// ```dart
/// const token = CsrfToken(
///   token: 'abc123',
///   headerName: 'X-XSRF-TOKEN',
///   parameterName: '_csrf',
/// );
/// request.setAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME, token);
/// ```
///
/// ### See Also
/// - [CsrfTokenRepository] - issues and stores tokens.
/// - [CsrfTokenRequestHandler] - resolves and exposes tokens.
/// {@endtemplate}
class CsrfToken with EqualsAndHashCode {
  /// {@template csrf_token.attribute_name}
  /// Request attribute name under which the active token is exposed.
  ///
  /// Templates and handlers read `request.getAttribute(csrfToken)` to render a
  /// hidden form field. It uses the widely understood `_csrf` name so view
  /// helpers can look for one well-known key.
  /// {@endtemplate}
  static const String DEFAULT_ATTRIBUTE_NAME = '_csrf';

  /// The opaque secret value.
  final String token;

  /// Request header name accepted for this token.
  final String headerName;

  /// Form or query parameter name accepted for this token.
  final String parameterName;

  /// {@macro csrf_token}
  const CsrfToken({
    required this.token,
    required this.headerName,
    required this.parameterName,
  });

  /// Returns a copy carrying [maskedToken] as its value and keeping the same
  /// field names.
  ///
  /// ### Parameters
  /// - [maskedToken]: The masked representation produced by a
  ///   [CsrfTokenRequestHandler].
  ///
  /// ### Returns
  /// A new [CsrfToken] with [token] replaced.
  CsrfToken withToken(String maskedToken) => CsrfToken(
        token: maskedToken,
        headerName: headerName,
        parameterName: parameterName,
      );

  @override
  List<Object?> equalizedProperties() => [runtimeType, token, headerName, parameterName];
}
