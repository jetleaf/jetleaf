import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../core/authentication_provider.dart';
import './x509_authentication_token.dart';
import './x509_authority_mapper.dart';
import './x509_certificate.dart';
import './x509_revocation_checker.dart';

/// {@template x509_authentication_provider}
/// [AuthenticationProvider] that validates an [X509AuthenticationToken].
///
/// The provider is the policy point between a certificate and an identity. It
/// checks the validity window with a small clock skew, consults the configured
/// revocation checker, maps authorities, and returns a verified token. It does
/// not decode a certificate: the filter or transport that builds the token is
/// responsible for that.
///
/// ### Contract and invariants
/// - [supports] accepts [X509AuthenticationToken] and its subclasses.
/// - A certificate that is not yet valid or has expired is rejected with
///   [CredentialsExpiredException].
/// - A certificate reported revoked by [revocationChecker] is rejected with
///   [CredentialsExpiredException].
/// - [authorityMapper] decides the authorities; an empty result is allowed.
/// - The principal is the subject common name when present, otherwise the
///   rendered subject.
/// - The token's certificate is preserved in the returned authentication.
///
/// ### Notes
/// Chain-of-trust and signature verification are out of scope. The certificate
/// must already have been verified by the TLS terminator or by a component the
/// deployment trusts; this provider only checks dates, revocation and mapping.
///
/// ### Example
/// ```dart
/// final provider = X509AuthenticationProvider(
///   authorityMapper: SubjectAttributeX509AuthorityMapper(),
/// );
/// final verified = await provider.authenticate(
///   X509AuthenticationToken.unauthenticated(certificate),
/// );
/// ```
///
/// ### See Also
/// - [X509AuthenticationToken] — the token this provider validates.
/// - [X509AuthorityMapper] — the authority policy seam.
/// - [X509RevocationChecker] — the revocation seam.
/// {@endtemplate}
final class X509AuthenticationProvider implements AuthenticationProvider {
  /// Maps a validated certificate to authorities.
  final X509AuthorityMapper authorityMapper;

  /// Checks revocation; defaults to [NoOpX509RevocationChecker].
  final X509RevocationChecker revocationChecker;

  /// Supplies the current instant; defaults to [DateTime.now].
  final DateTime Function() clock;

  /// Tolerance applied to the validity window.
  final Duration clockSkew;

  /// {@macro x509_authentication_provider}
  ///
  /// ### Parameters
  /// - [authorityMapper] — required authority policy.
  /// - [revocationChecker] — optional revocation source; defaults to
  ///   [NoOpX509RevocationChecker].
  /// - [clock] — optional time source, for tests; defaults to
  ///   [DateTime.now].
  /// - [clockSkew] — tolerance for clock differences; defaults to
  ///   [Duration.zero].
  X509AuthenticationProvider({
    required this.authorityMapper,
    X509RevocationChecker? revocationChecker,
    DateTime Function()? clock,
    this.clockSkew = Duration.zero,
  }) : revocationChecker =
           revocationChecker ?? const NoOpX509RevocationChecker(),
       clock = clock ?? DateTime.now;

  @override
  bool supports(Authentication authentication) =>
      authentication is X509AuthenticationToken;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! X509AuthenticationToken) {
      return null;
    }

    final certificate = authentication.certificate;
    final now = clock().toUtc();

    if (certificate.isNotYetValidAt(now.add(clockSkew))) {
      throw CredentialsExpiredException(
        'Client certificate is not valid before ${certificate.notBefore.toIso8601String()}',
      );
    }
    if (certificate.isExpiredAt(now.subtract(clockSkew))) {
      throw CredentialsExpiredException(
        'Client certificate expired at ${certificate.notAfter.toIso8601String()}',
      );
    }
    if (await revocationChecker.isRevoked(certificate)) {
      throw CredentialsExpiredException('Client certificate has been revoked');
    }

    return X509AuthenticationToken.authenticated(
      certificate: certificate,
      principal: _principal(certificate),
      authorities: authorityMapper.map(certificate),
      details: authentication.details,
    );
  }

  /// Chooses the identity carried by the verified token.
  ///
  /// The subject common name is the conventional login name; when it is absent
  /// the rendered subject still identifies the certificate holder.
  ///
  /// ### Parameters
  /// - [certificate] — the validated certificate.
  ///
  /// ### Returns
  /// The common name, or the rendered subject.
  static String _principal(X509Certificate certificate) =>
      certificate.subject.obtainCommonName() ?? certificate.subject.obtainRendered();
}
