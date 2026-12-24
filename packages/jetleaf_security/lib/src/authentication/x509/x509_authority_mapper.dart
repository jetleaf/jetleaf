import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';
import './x509_certificate.dart';
import './x509_distinguished_name.dart';

/// {@template x509_authority_mapper}
/// Derives granted authorities from a verified [X509Certificate].
///
/// A certificate alone proves an identity; a mapper decides what that identity
/// may do. Deployments differ: some encode roles in organizational units, others
/// in a custom extension or a subject alternative name. The contract keeps that
/// policy outside the provider so an application can plug in its own scheme.
///
/// ### Contract and invariants
/// - Called only after the certificate passed the validity and revocation
///   checks.
/// - Returns a possibly empty set; an empty set is a valid outcome meaning
///   "authenticated but unprivileged".
/// - Must not retain the certificate beyond the call.
///
/// ### See Also
/// - [SubjectAttributeX509AuthorityMapper] — the default mapper.
/// {@endtemplate}
abstract interface class X509AuthorityMapper {
  /// {@template x509_authority_mapper.map}
  /// Maps [certificate] to the authorities its subject should receive.
  ///
  /// ### Parameters
  /// - [certificate] — a certificate that already passed validation.
  ///
  /// ### Returns
  /// The authorities, possibly empty.
  /// {@endtemplate}
  Set<GrantedAuthority> map(X509Certificate certificate);
}

/// {@template subject_attribute_x509_authority_mapper}
/// [X509AuthorityMapper] that turns one subject attribute into role authorities.
///
/// Every value of [attributeType] in the certificate subject becomes
/// `rolePrefix + value`. With the defaults, `OU=Operations` yields
/// `ROLE_Operations`. The mapper is intentionally simple and predictable;
/// applications with a richer directory should supply their own.
///
/// ### Contract and invariants
/// - Values are used verbatim after trimming; no case folding is applied.
/// - Blank values are ignored.
/// - Duplicate values collapse because the result is a set.
/// - When the subject has no such attribute the result is empty.
///
/// ### Example
/// ```dart
/// final mapper = SubjectAttributeX509AuthorityMapper(rolePrefix: 'ROLE_');
/// final authorities = mapper.map(certificate);
/// ```
///
/// ### See Also
/// - [X509AuthorityMapper] — the contract.
/// - [X509ObjectIdentifiers] — the known attribute OIDs.
/// {@endtemplate}
final class SubjectAttributeX509AuthorityMapper implements X509AuthorityMapper {
  /// Subject attribute OID whose values become authorities.
  final String attributeType;

  /// Prefix prepended to each authority.
  final String rolePrefix;

  /// {@macro subject_attribute_x509_authority_mapper}
  ///
  /// ### Parameters
  /// - [attributeType] — the subject OID to read; defaults to
  ///   [X509ObjectIdentifiers.ORGANIZATIONAL_UNIT].
  /// - [rolePrefix] — the authority prefix; defaults to `ROLE_`.
  const SubjectAttributeX509AuthorityMapper({
    this.attributeType = X509ObjectIdentifiers.ORGANIZATIONAL_UNIT,
    this.rolePrefix = 'ROLE_',
  });

  @override
  Set<GrantedAuthority> map(X509Certificate certificate) {
    final roles = <GrantedAuthority>{};
    for (final value in certificate.subject.valuesFor(attributeType)) {
      final role = value.trim();
      if (role.isNotEmpty) {
        roles.add(SimpleGrantedAuthority('$rolePrefix$role'));
      }
    }
    return roles;
  }
}
