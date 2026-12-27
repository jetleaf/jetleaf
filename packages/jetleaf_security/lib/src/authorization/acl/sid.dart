import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../authentication/core/anonymous_authentication_token.dart';
import '../../core/identity/authentication.dart';

/// {@template acl_sid}
/// Security identity an ACL entry applies to.
///
/// A SID ("security identity") names either a principal (a person or service)
/// or an authority (a role or fine-grained permission). Entries are matched
/// against the SIDs derived from the current [Authentication], so one ACL can
/// grant access to a single user and to everyone holding a role.
///
/// ### Contract and invariants
/// - Implementations must be immutable and value-comparable so they can live in
///   sets and map keys.
/// - [obtainValue] is the textual form used for display and diagnostics; equality is
///   defined by the concrete subtype, not by [obtainValue] alone.
///
/// ### See Also
/// - [PrincipalSid]
/// - [AuthoritySid]
/// - [SidResolver]
/// {@endtemplate}
abstract interface class Sid {
  /// The textual value of this identity, such as a username or role name.
  String obtainValue();
}

/// {@template principal_sid}
/// [Sid] identifying a single principal by name.
///
/// The name is compared with [Authentication.obtainName], so it is whatever the
/// authentication token reports as its principal name.
///
/// ### Example
/// ```dart
/// const sid = PrincipalSid('alice');
/// print(sid.value); // alice
/// ```
///
/// ### See Also
/// - [AuthoritySid]
/// {@endtemplate}
final class PrincipalSid with EqualsAndHashCode implements Sid {
  /// The principal name this SID matches.
  final String principal;

  /// {@macro principal_sid}
  const PrincipalSid(this.principal);

  @override
  String obtainValue() => principal;

  @override
  List<Object?> equalizedProperties() => [runtimeType, principal];
}

/// {@template authority_sid}
/// [Sid] identifying everyone who holds a granted authority.
///
/// The authority string is compared with `GrantedAuthority.obtainAuthority()`, so it
/// matches roles such as `ROLE_ADMIN` and fine-grained permissions such as
/// `invoice:approve` alike.
///
/// ### Example
/// ```dart
/// const sid = AuthoritySid('ROLE_ADMIN');
/// print(sid.value); // ROLE_ADMIN
/// ```
///
/// ### See Also
/// - [PrincipalSid]
/// {@endtemplate}
final class AuthoritySid with EqualsAndHashCode implements Sid {
  /// The authority name this SID matches.
  final String authority;

  /// {@macro authority_sid}
  const AuthoritySid(this.authority);

  @override
  String obtainValue() => authority;

  @override
  List<Object?> equalizedProperties() => [runtimeType, authority];
}

/// {@template sid_resolver}
/// Derives the set of [Sid]s an authentication matches.
///
/// ACL checks compare an entry's SID with this set, so the resolver is the seam
/// that decides which identities a caller presents. Replace it to add custom
/// SID types, to map a principal to a group, or to change how anonymous and
/// unauthenticated requests are treated.
///
/// ### Contract and invariants
/// - Implementations must be side-effect free and safe to call concurrently.
/// - An empty result means "no identity", and every permission check then
///   fails closed.
/// {@endtemplate}
abstract interface class SidResolver {
  /// Resolves the SIDs presented by [authentication].
  ///
  /// ### Parameters
  /// - [authentication]: the current authentication, or `null`.
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty set of SIDs.
  Set<Sid> resolve(Authentication? authentication);
}

/// {@template authentication_sid_resolver}
/// [SidResolver] that reads a principal SID and one authority SID per granted
/// authority from an [Authentication].
///
/// It returns no SIDs for a `null`, unauthenticated or anonymous
/// authentication, which makes every ACL check deny those callers even when an
/// ACL happens to grant `ROLE_ANONYMOUS`. Authenticated callers contribute
/// [PrincipalSid] from [Authentication.obtainName] plus an [AuthoritySid] for each
/// entry in [Authentication.obtainAuthorities].
///
/// ### Example
/// ```dart
/// const resolver = AuthenticationSidResolver();
/// final sids = resolver.resolve(authentication); // {PrincipalSid(alice), AuthoritySid(ROLE_USER)}
/// ```
///
/// ### See Also
/// - [SidResolver]
/// {@endtemplate}
final class AuthenticationSidResolver implements SidResolver {
  /// {@macro authentication_sid_resolver}
  const AuthenticationSidResolver();

  @override
  Set<Sid> resolve(Authentication? authentication) {
    if (authentication == null || !authentication.isAuthenticated()) {
      return const <Sid>{};
    }
    if (authentication is AnonymousAuthenticationToken) {
      return const <Sid>{};
    }
    final sids = <Sid>{PrincipalSid(authentication.obtainName())};
    for (final authority in authentication.obtainAuthorities()) {
      sids.add(AuthoritySid(authority.obtainAuthority()));
    }
    return Set.unmodifiable(sids);
  }
}
