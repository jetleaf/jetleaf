import '../../core/shared/exceptions.dart';

/// {@template cas_authentication_exception}
/// A CAS protocol failure reported by the CAS server or by the local response
/// parser.
///
/// The exception carries the CAS failure [code] (for example
/// `INVALID_TICKET`, `INVALID_SERVICE` or `invalid_response` for a malformed
/// local reply) and the server's optional [description]. It extends
/// [AuthenticationException], so callers handle CAS failures through the same
/// hierarchy as other credential failures.
///
/// ### See Also
/// - [AuthenticationException] — the parent category.
/// {@endtemplate}
class CasAuthenticationException extends AuthenticationException {
  /// Machine-readable CAS failure code, or a local code such as
  /// `invalid_response`.
  final String code;

  /// Human-readable description supplied by the server, when present.
  final String? description;

  /// {@macro cas_authentication_exception}
  ///
  /// ### Parameters
  /// - [code] — the machine-readable failure code.
  /// - [description] — optional human-readable text; becomes the message.
  /// - [cause] — optional underlying error.
  CasAuthenticationException(this.code, {this.description, Object? cause})
    : super(description ?? code, cause);
}
