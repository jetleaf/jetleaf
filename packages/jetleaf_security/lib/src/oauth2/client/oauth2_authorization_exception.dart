import '../../core/shared/exceptions.dart';

/// {@template oauth2_authorization_exception}
/// An OAuth2 protocol failure reported by an authorization server.
///
/// The exception carries the machine-readable [errorCode] from RFC 6749
/// (`invalid_request`, `invalid_client`, `invalid_grant`, `unauthorized_client`,
/// `unsupported_grant_type`, `invalid_scope`) or from a token-related
/// extension (`invalid_token`, `invalid_response` for a malformed local
/// reply), plus the optional [errorDescription] and [errorUri] returned by the
/// server.
///
/// It extends [AuthenticationException], so every OAuth2 failure is handled by
/// the same hierarchy as other credential failures. Descriptions from a remote
/// server are untrusted text and should be logged, not rendered verbatim.
///
/// ### See also
/// - [AuthenticationException] — the parent category.
/// - `OAuth2AccessTokenResponseClient` — the main producer.
///
/// ### Example
/// ```dart
/// try {
///   await client.exchangeAuthorizationCode(...);
/// } on OAuth2AuthorizationException catch (error) {
///   logger.warning('OAuth2 failed: ${error.errorCode}');
/// }
/// ```
/// {@endtemplate}
class OAuth2AuthorizationException extends AuthenticationException {
  /// Machine-readable error code from the server or the local parser.
  final String errorCode;

  /// Human-readable description, when the server supplied one.
  final String? errorDescription;

  /// URI to a human-readable error page, when the server supplied one.
  final Uri? errorUri;

  /// {@macro oauth2_authorization_exception}
  ///
  /// ### Parameters
  /// - [errorCode] — the machine-readable code.
  /// - [description] — optional human-readable text; becomes the message.
  /// - [errorUri] — optional documentation URI.
  /// - [cause] — optional underlying error.
  OAuth2AuthorizationException(
    this.errorCode, {
    String? description,
    this.errorUri,
    Object? cause,
  })  : errorDescription = description,
        super(description ?? errorCode, cause);
}
