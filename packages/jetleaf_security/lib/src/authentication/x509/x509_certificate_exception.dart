import '../../core/shared/exceptions.dart';

/// {@template x509_certificate_exception}
/// Raised when client-certificate material cannot be decoded or is
/// structurally invalid.
///
/// The exception wraps the low-level failure (a malformed base64 body, an
/// unsupported ASN.1 tag, a truncated certificate) in the Jetleaf security
/// hierarchy, so callers never have to handle a raw `FormatException` from the
/// decoder or the ASN.1 library.
///
/// ### See Also
/// - [AuthenticationException] — the parent category.
/// - [BadCredentialsException] — used instead when a well-formed certificate is
///   rejected because its credentials no longer hold.
/// {@endtemplate}
class X509CertificateException extends AuthenticationException {
  /// {@macro x509_certificate_exception}
  ///
  /// ### Parameters
  /// - [message] — what failed, in human-readable terms.
  /// - [cause] — the underlying error, when one exists.
  X509CertificateException(super.message, [super.cause]);
}
