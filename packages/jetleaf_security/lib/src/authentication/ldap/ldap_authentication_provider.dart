import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';
import '../../core/user/user_details.dart';
import '../core/authentication_provider.dart';
import './ldap_connection.dart';
import './ldap_exception.dart';
import './ldap_filter.dart';

/// {@template ldap_authentication_token}
/// An [Authentication] carrying an LDAP username and password.
///
/// The unauthenticated form holds the credentials; the authenticated form holds
/// the mapped [UserDetails] as principal and the user's authorities. Trust is
/// one-way: only [LdapAuthenticationToken.authenticated] grants it and the
/// [updateAuthenticated] method can only revoke it.
///
/// ### Contract and invariants
/// - [password] is a mutable credential cleared by [eraseCredentials].
/// - [username] is never used as the authenticated principal; the mapped user
///   details are.
/// - Equality covers [username], the principal, authorities and details, not
///   the mutable password or trust flag.
///
/// ### Example
/// ```dart
/// final attempt = LdapAuthenticationToken.unauthenticated(
///   username: 'alice',
///   password: 's3cret',
/// );
/// final verified = await provider.authenticate(attempt);
/// ```
///
/// ### See Also
/// - [LdapAuthenticationProvider] — verifies the token.
/// {@endtemplate}
class LdapAuthenticationToken with EqualsAndHashCode implements Authentication {
  /// The login name supplied by the client.
  final String username;

  /// The password, or `null` after [eraseCredentials].
  String? password;

  final Object? principal;
  @override
  Object? obtainPrincipal() => principal;

  final Set<GrantedAuthority> authorities;
  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  final Object? details;
  @override
  Object? obtainDetails() => details;

  bool _isAuthenticated;

  /// {@macro ldap_authentication_token}
  ///
  /// ### Parameters
  /// - [username] and [password] — the presented credentials.
  /// - [details] — optional request context.
  LdapAuthenticationToken.unauthenticated({
    required this.username,
    required this.password,
    this.details,
  }) : principal = null,
       authorities = const {},
       _isAuthenticated = false;

  /// Creates a verified token.
  ///
  /// ### Parameters
  /// - [username] — the login name that was verified.
  /// - [principal] — the mapped user details.
  /// - [authorities] — the user's authorities; copied unmodifiable.
  /// - [details] — optional request context.
  LdapAuthenticationToken.authenticated({
    required this.username,
    required this.principal,
    Set<GrantedAuthority> authorities = const {},
    this.details,
  }) : authorities = Set.unmodifiable(authorities),
       password = null,
       _isAuthenticated = true;

  @override
  Object? obtainCredentials() => password;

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
    if (identity is UserDetails) return identity.obtainUsername();
    return identity?.toString() ?? username;
  }

  @override
  void eraseCredentials() {
    password = null;
  }

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    username,
    principal,
    authorities,
    details,
  ];
}

/// {@template ldap_user_search}
/// Finds the directory entry for a login name before it is bound.
///
/// A bind needs the entry's distinguished name, which is usually not the login
/// name. The search runs on the already-open connection, so a provider can bind
/// a manager identity first when the server does not allow anonymous search.
///
/// ### See Also
/// - [FilterLdapUserSearch] — the default equality search.
/// {@endtemplate}
abstract interface class LdapUserSearch {
  /// {@template ldap_user_search.search}
  /// Returns the entry for [username], or `null`.
  ///
  /// ### Parameters
  /// - [connection] — an open connection, possibly anonymous.
  /// - [username] — the login name.
  ///
  /// ### Returns
  /// The first matching entry, or `null` when none matches.
  /// {@endtemplate}
  Future<LdapEntry?> search(LdapConnection connection, String username);
}

/// {@template filter_ldap_user_search}
/// [LdapUserSearch] that matches one attribute against the login name.
///
/// It builds `(&(<uidAttribute>=<escaped username>)(<extra filter>))` and runs a
/// subtree search from [baseDn]. The username is escaped with
/// [LdapFilter.escapeValue], so it cannot inject filter syntax.
///
/// ### Example
/// ```dart
/// final search = FilterLdapUserSearch(
///   baseDn: 'ou=people,dc=example,dc=com',
///   attributes: ['cn', 'mail', 'memberOf'],
/// );
/// ```
///
/// ### See Also
/// - [LdapUserSearch] — the contract.
/// {@endtemplate}
final class FilterLdapUserSearch implements LdapUserSearch {
  /// Search base.
  final String baseDn;

  /// Attribute compared with the login name; defaults to `uid`.
  final String uidAttribute;

  /// Attributes requested from the server.
  final List<String> attributes;

  /// Optional additional filter ANDed with the identity filter.
  final LdapFilter? filter;

  /// Search scope; defaults to the whole subtree.
  final LdapSearchScope scope;

  /// {@macro filter_ldap_user_search}
  ///
  /// ### Parameters
  /// - [baseDn] — the search base.
  /// - [uidAttribute] — the identity attribute; defaults to `uid`.
  /// - [attributes] — attributes to return; defaults to `cn`, `mail` and
  ///   `memberOf`.
  /// - [filter] and [scope] — optional narrowing.
  FilterLdapUserSearch({
    required this.baseDn,
    this.uidAttribute = 'uid',
    this.attributes = const ['cn', 'mail', 'memberOf'],
    this.filter,
    this.scope = LdapSearchScope.wholeSubtree,
  });

  @override
  Future<LdapEntry?> search(LdapConnection connection, String username) async {
    final identity = LdapEqualityFilter(
      uidAttribute,
      LdapFilter.escapeValue(username),
    );
    final extra = filter;
    final entries = await connection.search(
      baseDn: baseDn,
      filter: extra == null ? identity : LdapAndFilter([identity, extra]),
      scope: scope,
      attributes: attributes,
      sizeLimit: 1,
    );
    return entries.isEmpty ? null : entries.first;
  }
}

/// {@template ldap_user_details_mapper}
/// Maps an LDAP entry to the [UserDetails] a provider exposes.
///
/// ### See Also
/// - [AttributeLdapUserDetailsMapper] — the default implementation.
/// {@endtemplate}
abstract interface class LdapUserDetailsMapper {
  /// {@template ldap_user_details_mapper.map}
  /// Maps [entry] to user details.
  ///
  /// ### Parameters
  /// - [entry] — the directory entry found for the login name.
  ///
  /// ### Returns
  /// The user details, including authorities.
  /// {@endtemplate}
  UserDetails map(LdapEntry entry);
}

/// {@template attribute_ldap_user_details_mapper}
/// [LdapUserDetailsMapper] that reads the username and roles from attributes.
///
/// The username is the first value of [usernameAttribute], falling back to the
/// entry distinguished name. Every value of every attribute in
/// [roleAttributes] becomes `rolePrefix + value`. Group values are used
/// verbatim: a `memberOf` DN such as `cn=admins,ou=groups,...` becomes
/// `ROLE_cn=admins,ou=groups,...`. Supply a custom mapper when a directory
/// stores group names inside DNs.
///
/// ### Example
/// ```dart
/// final mapper = AttributeLdapUserDetailsMapper();
/// final user = mapper.map(entry);
/// ```
///
/// ### See Also
/// - [LdapUserDetailsMapper] — the contract.
/// {@endtemplate}
final class AttributeLdapUserDetailsMapper implements LdapUserDetailsMapper {
  /// Attribute holding the login name; defaults to `uid`.
  final String usernameAttribute;

  /// Attributes whose values become authorities.
  final List<String> roleAttributes;

  /// Authority prefix.
  final String rolePrefix;

  /// {@macro attribute_ldap_user_details_mapper}
  ///
  /// ### Parameters
  /// - [usernameAttribute] and [roleAttributes] — attribute names with the
  ///   defaults `uid` and `memberOf`.
  /// - [rolePrefix] — authority prefix; defaults to `ROLE_`.
  const AttributeLdapUserDetailsMapper({
    this.usernameAttribute = 'uid',
    this.roleAttributes = const ['memberOf'],
    this.rolePrefix = 'ROLE_',
  });

  @override
  UserDetails map(LdapEntry entry) {
    final authorities = <GrantedAuthority>{};
    for (final attribute in roleAttributes) {
      for (final value in entry.valuesFor(attribute)) {
        final role = value.trim();
        if (role.isNotEmpty) {
          authorities.add(SimpleGrantedAuthority('$rolePrefix$role'));
        }
      }
    }
    return SecurityUser(
      username:
          entry.firstValueFor(usernameAttribute) ?? entry.distinguishedName,
      authorities: authorities,
    );
  }
}

/// {@template ldap_authentication_provider}
/// [AuthenticationProvider] that authenticates against an LDAP directory.
///
/// The flow is: open a connection, optionally bind as a manager, search for the
/// user's entry, bind as that entry with the supplied password, map the entry to
/// [UserDetails] and run the account-status checks. The connection is closed in
/// a `finally` block.
///
/// ### Contract and invariants
/// - [supports] accepts [LdapAuthenticationToken] and subclasses.
/// - An empty password throws [BadCredentialsException].
/// - An unknown entry throws [BadCredentialsException] when
///   [hideUserNotFoundExceptions] is `true` (the default), and
///   [UsernameNotFoundException] otherwise.
/// - A rejected bind becomes [BadCredentialsException], so a wrong password and
///   an unknown entry are indistinguishable by default.
/// - [managerDn] is bound before the search only when configured; without it the
///   search is anonymous.
///
/// ### Example
/// ```dart
/// final provider = LdapAuthenticationProvider(
///   connectionFactory: SocketLdapConnectionFactory(host: 'ldap.example.com'),
///   userSearch: FilterLdapUserSearch(baseDn: 'ou=people,dc=example,dc=com'),
/// );
/// ```
///
/// ### See Also
/// - [LdapAuthenticationToken] — the token.
/// - [LdapUserSearch] and [LdapUserDetailsMapper] — the extension points.
/// {@endtemplate}
final class LdapAuthenticationProvider implements AuthenticationProvider {
  /// Opens directory connections.
  final LdapConnectionFactory connectionFactory;

  /// Finds the user entry.
  final LdapUserSearch userSearch;

  /// Maps entries to user details.
  final LdapUserDetailsMapper userDetailsMapper;

  /// Optional manager bind DN used for the search.
  final String? managerDn;

  /// Password for [managerDn]; ignored when the DN is `null`.
  final String? managerPassword;

  /// Whether an unknown user is reported as bad credentials.
  final bool hideUserNotFoundExceptions;

  /// Account-status policy run after a successful bind.
  final UserDetailsChecker preAuthenticationChecks;

  /// {@macro ldap_authentication_provider}
  ///
  /// ### Parameters
  /// - [connectionFactory], [userSearch] and [userDetailsMapper] — required
  ///   collaborators.
  /// - [managerDn] and [managerPassword] — optional search identity.
  /// - [hideUserNotFoundExceptions] — defaults to `true`.
  /// - [preAuthenticationChecks] — defaults to
  ///   [AccountStatusUserDetailsChecker].
  LdapAuthenticationProvider({
    required this.connectionFactory,
    required this.userSearch,
    LdapUserDetailsMapper? userDetailsMapper,
    this.managerDn,
    this.managerPassword,
    this.hideUserNotFoundExceptions = true,
    UserDetailsChecker? preAuthenticationChecks,
  }) : userDetailsMapper =
           userDetailsMapper ?? const AttributeLdapUserDetailsMapper(),
       preAuthenticationChecks =
           preAuthenticationChecks ?? const AccountStatusUserDetailsChecker();

  @override
  bool supports(Authentication authentication) =>
      authentication is LdapAuthenticationToken;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! LdapAuthenticationToken) {
      return null;
    }
    final password = authentication.password;
    if (password == null || password.isEmpty) {
      throw BadCredentialsException('Credentials must not be empty');
    }

    final connection = await connectionFactory.connect();
    try {
      final manager = managerDn;
      if (manager != null) {
        await connection.bind(
          distinguishedName: manager,
          password: managerPassword ?? '',
        );
      }

      final entry = await userSearch.search(
        connection,
        authentication.username,
      );
      if (entry == null) {
        if (hideUserNotFoundExceptions) {
          throw BadCredentialsException('Invalid username or password');
        }
        throw UsernameNotFoundException(
          'User ${authentication.username} not found',
        );
      }

      try {
        await connection.bind(
          distinguishedName: entry.distinguishedName,
          password: password,
        );
      } on LdapBindException catch (error) {
        throw BadCredentialsException('Invalid username or password', error);
      }

      final user = userDetailsMapper.map(entry);
      preAuthenticationChecks.check(user);

      return LdapAuthenticationToken.authenticated(
        username: authentication.username,
        principal: user,
        authorities: user.obtainAuthorities(),
        details: authentication.details,
      );
    } finally {
      await connection.close();
    }
  }
}
