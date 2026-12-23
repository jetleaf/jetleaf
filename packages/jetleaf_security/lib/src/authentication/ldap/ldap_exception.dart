import '../../core/shared/exceptions.dart';

/// {@template ldap_exception}
/// Base failure for LDAP transport and protocol errors.
///
/// It extends [AuthenticationException] so a directory outage or a malformed
/// reply is handled by the same code as any other credential failure. The
/// optional cause keeps the underlying socket or BER error available for logs.
///
/// ### See Also
/// - [LdapBindException] — a bind was rejected by the server.
/// - [LdapSearchException] — a search returned a non-success result.
/// - [LdapProtocolException] — the peer sent something unreadable.
/// {@endtemplate}
class LdapException extends AuthenticationException {
  /// {@macro ldap_exception}
  ///
  /// ### Parameters
  /// - [message] — what failed.
  /// - [cause] — the underlying error, when one exists.
  LdapException(super.message, [super.cause]);
}

/// {@template ldap_protocol_exception}
/// Raised when the LDAP peer violates the framing or message shape.
///
/// Typical causes are a truncated BER element, a length larger than the data,
/// a closed connection in the middle of a message, or an unexpected operation
/// tag.
///
/// ### See Also
/// - [LdapException] — the parent category.
/// {@endtemplate}
class LdapProtocolException extends LdapException {
  /// {@macro ldap_protocol_exception}
  ///
  /// ### Parameters
  /// - [message] — which part of the protocol was violated.
  /// - [cause] — the underlying error, when one exists.
  LdapProtocolException(super.message, [super.cause]);
}

/// {@template ldap_bind_exception}
/// Raised when an LDAP bind is rejected.
///
/// [resultCode] is the LDAP result code from RFC 4511, for example `49` for
/// `invalidCredentials`. [diagnosticMessage] is the server's free-form text and
/// may be empty. A provider usually translates this into
/// [BadCredentialsException] so the caller cannot distinguish a wrong password
/// from an unknown entry.
///
/// ### See Also
/// - [LdapException] — the parent category.
/// {@endtemplate}
class LdapBindException extends LdapException {
  /// LDAP result code returned by the server.
  final int resultCode;

  /// Server diagnostic text, possibly empty.
  final String? diagnosticMessage;

  /// {@macro ldap_bind_exception}
  ///
  /// ### Parameters
  /// - [resultCode] — the LDAP result code.
  /// - [diagnosticMessage] — optional server text.
  /// - [cause] — optional underlying error.
  LdapBindException(this.resultCode, [this.diagnosticMessage, Object? cause])
    : super(
        'LDAP bind failed with result code $resultCode'
        '${diagnosticMessage == null || diagnosticMessage.isEmpty ? '' : ': $diagnosticMessage'}',
        cause,
      );
}

/// {@template ldap_search_exception}
/// Raised when an LDAP search completes with a non-success result code.
///
/// ### See Also
/// - [LdapException] — the parent category.
/// {@endtemplate}
class LdapSearchException extends LdapException {
  /// LDAP result code returned by the server.
  final int resultCode;

  /// {@macro ldap_search_exception}
  ///
  /// ### Parameters
  /// - [resultCode] — the LDAP result code.
  /// - [diagnosticMessage] — optional server text.
  LdapSearchException(this.resultCode, [String? diagnosticMessage])
    : super(
        'LDAP search failed with result code $resultCode'
        '${diagnosticMessage == null || diagnosticMessage.isEmpty ? '' : ': $diagnosticMessage'}',
      );
}
