import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../core/identity/granted_authority.dart';
import './x509_certificate.dart';
import './x509_distinguished_name.dart';

/// {@template x509_authentication_token}
/// An [Authentication] carrying a client certificate.
///
/// The unauthenticated form holds only the certificate and optional request
/// details; a provider validates the certificate and returns an authenticated
/// form with a principal and authorities. Trust is one-way: only
/// [X509AuthenticationToken.authenticated] establishes it and the
/// [updateAuthenticated] method can only revoke it.
///
/// ### Contract and invariants
/// - [certificate] is never `null`; it is the credential being proven.
/// - [principal] defaults to the certificate subject for an unverified token
///   and is supplied by the provider for a verified one.
/// - [obtainCredentials] exposes the encoded certificate until
///   [eraseCredentials] runs; the certificate itself stays available for
///   auditing.
/// - Equality covers the certificate, principal, authorities and details but
///   not the mutable trust flag.
///
/// ### Example
/// ```dart
/// final attempt = X509AuthenticationToken.unauthenticated(certificate);
/// final verified = await provider.authenticate(attempt);
/// ```
///
/// ### See Also
/// - `X509AuthenticationProvider` in `x509_authentication_provider.dart`
///   verifies the token.
/// {@endtemplate}
class X509AuthenticationToken with EqualsAndHashCode implements Authentication {
  /// The client certificate being presented.
  final X509Certificate certificate;

  /// The authenticated identity; the subject for an unverified token.
  final Object? principal;
  @override
  Object? obtainPrincipal() => principal;

  /// The verified authorities; empty until authentication succeeds.
  final Set<GrantedAuthority> authorities;
  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  /// Optional request context.
  final Object? details;
  @override
  Object? obtainDetails() => details;

  /// Encoded certificate exposed as the raw credential, or `null` after
  /// [eraseCredentials].
  Object? _credentials;

  bool _isAuthenticated;

  /// {@macro x509_authentication_token}
  ///
  /// ### Parameters
  /// - [certificate] — the presented certificate.
  /// - [details] — optional request context.
  X509AuthenticationToken.unauthenticated(this.certificate, {this.details})
    : principal = certificate.subject,
      authorities = const {},
      _credentials = certificate.der,
      _isAuthenticated = false;

  /// Creates a verified token.
  ///
  /// ### Parameters
  /// - [certificate] — the certificate that passed validation.
  /// - [principal] — the authenticated identity; defaults to the subject.
  /// - [authorities] — mapped authorities; copied unmodifiable.
  /// - [details] — optional request context.
  X509AuthenticationToken.authenticated({
    required this.certificate,
    Object? principal,
    Set<GrantedAuthority> authorities = const {},
    this.details,
  }) : principal = principal ?? certificate.subject,
       authorities = Set.unmodifiable(authorities),
       _credentials = certificate.der,
       _isAuthenticated = true;

  @override
  Object? obtainCredentials() => _credentials;

  @override
  bool isAuthenticated() => _isAuthenticated;

  @override
  void updateAuthenticated(bool value) {
    checkAuthenticationRevocation(value);
    _isAuthenticated = false;
  }

  @override
  String obtainName() {
    final identity = principal;
    if (identity is X509DistinguishedName) {
      return identity.obtainCommonName() ?? identity.obtainRendered();
    }
    return identity?.toString() ?? certificate.subject.obtainCommonName() ?? '';
  }

  @override
  void eraseCredentials() {
    _credentials = null;
  }

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    certificate,
    principal,
    authorities,
    details,
  ];
}
