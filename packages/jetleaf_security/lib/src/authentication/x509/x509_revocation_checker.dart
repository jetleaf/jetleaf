import './x509_certificate.dart';

/// {@template x509_revocation_checker}
/// Decides whether a certificate has been revoked.
///
/// Revocation is the one validity check a certificate cannot answer by itself:
/// it requires a CRL, an OCSP responder or a deployment-specific deny list.
/// The security package ships no such source, so the provider depends on this
/// contract and defaults to [NoOpX509RevocationChecker].
///
/// ### Contract and invariants
/// - Returns `true` only when revocation is positively established.
/// - A transport failure must throw rather than return `false`, so a provider
///   never silently treats an unreachable responder as "not revoked".
/// - Implementations receive a certificate that already passed the date
///   checks.
///
/// ### See Also
/// - [NoOpX509RevocationChecker] — the default that performs no check.
/// {@endtemplate}
abstract interface class X509RevocationChecker {
  /// {@template x509_revocation_checker.is_revoked}
  /// Reports whether [certificate] is revoked.
  ///
  /// ### Parameters
  /// - [certificate] — the certificate to check.
  ///
  /// ### Returns
  /// `true` when the certificate is known to be revoked.
  ///
  /// ### Throws
  /// An [AuthenticationException] when the revocation source cannot be
  /// consulted.
  /// {@endtemplate}
  Future<bool> isRevoked(X509Certificate certificate);
}

/// {@template no_op_x509_revocation_checker}
/// [X509RevocationChecker] that performs no check and always reports valid.
///
/// It is the default because there is no CRL or OCSP source in this package.
/// Use it only when revocation is handled elsewhere, for example by the TLS
/// terminator that presented the certificate.
///
/// ### Notes
/// Choosing this checker means a revoked-but-unexpired certificate is
/// accepted. That limitation is deliberate and documented rather than hidden.
///
/// ### See Also
/// - [X509RevocationChecker] — the contract.
/// {@endtemplate}
final class NoOpX509RevocationChecker implements X509RevocationChecker {
  /// {@macro no_op_x509_revocation_checker}
  const NoOpX509RevocationChecker();

  @override
  Future<bool> isRevoked(X509Certificate certificate) async => false;
}
