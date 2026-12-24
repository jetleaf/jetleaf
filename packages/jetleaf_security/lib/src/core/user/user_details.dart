import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../shared/exceptions.dart';
import '../identity/granted_authority.dart';
import '../identity/simple_granted_authority.dart';

/// {@template user_details}
/// Provides the core user information needed for authentication and
/// authorization decisions.
///
/// Implementations expose the username and encoded password plus four account
/// flags. All four flags are positive: `true` means the account is usable.
/// Providers should reject a user when any flag is `false` rather than leaving
/// that decision to downstream authorization code.
///
/// ### See also
/// - [SecurityUser] — a ready-to-use implementation.
/// - [GrantedAuthority] — the permissions returned by [obtainAuthorities].
/// {@endtemplate}
abstract interface class UserDetails {
  /// Returns the authorities granted to the user.
  ///
  /// ### Returns
  /// A non-null set of authorities; callers should treat it as read-only.
  Set<GrantedAuthority> obtainAuthorities();

  /// Returns the encoded password used to authenticate the user.
  ///
  /// ### Returns
  /// The hash, or `null` when the user cannot authenticate with a password.
  String? obtainPassword();

  /// Returns the username used to authenticate the user.
  ///
  /// ### Returns
  /// The unique login identifier.
  String obtainUsername();

  /// Indicates whether the user's account has not expired.
  ///
  /// ### Returns
  /// `true` when the account is still valid.
  bool isAccountNonExpired();

  /// Indicates whether the user's account is unlocked.
  ///
  /// ### Returns
  /// `false` when the account has been locked.
  bool isAccountNonLocked();

  /// Indicates whether the user's credentials have not expired.
  ///
  /// ### Returns
  /// `false` when a password change is required.
  bool isCredentialsNonExpired();

  /// Indicates whether the user is enabled.
  ///
  /// ### Returns
  /// `false` when the account has been disabled.
  bool isEnabled();
}

/// {@template security_user}
/// Default [UserDetails] implementation with immutable account state.
///
/// The [authorities] set is wrapped with [Set.unmodifiable] at construction
/// time. The password field remains mutable so a provider can migrate a hash
/// after a successful login, or a credential-clearing hook can drop it.
///
/// ### Example
/// ```dart
/// final user = SecurityUser.withRoles(
///   username: 'alice',
///   password: hash,
///   roles: ['ADMIN'],
/// );
/// print(user.obtainAuthorities().first.obtainAuthority()); // ROLE_ADMIN
/// ```
///
/// ### See also
/// - [UserDetails] — the contract being implemented.
/// - [SimpleGrantedAuthority] — used to build the authority set.
/// {@endtemplate}
class SecurityUser with EqualsAndHashCode implements UserDetails {
  final String username;
  @override
  String obtainUsername() => username;

  String? password;
  @override
  String? obtainPassword() => password;

  final Set<GrantedAuthority> authorities;
  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  final bool _isAccountNonExpired;
  @override
  bool isAccountNonExpired() => _isAccountNonExpired;

  final bool _isAccountNonLocked;
  @override
  bool isAccountNonLocked() => _isAccountNonLocked;

  final bool _isCredentialsNonExpired;
  @override
  bool isCredentialsNonExpired() => _isCredentialsNonExpired;

  final bool _isEnabled;
  @override
  bool isEnabled() => _isEnabled;

  /// {@macro security_user}
  ///
  /// [authorities] is defensively copied into an unmodifiable set.
  SecurityUser({
    required this.username,
    this.password,
    Set<GrantedAuthority> authorities = const {},
    bool isAccountNonExpired = true,
    bool isAccountNonLocked = true,
    bool isCredentialsNonExpired = true,
    bool isEnabled = true,
  }) : authorities = Set.unmodifiable(authorities),
       _isAccountNonExpired = isAccountNonExpired,
       _isAccountNonLocked = isAccountNonLocked,
       _isCredentialsNonExpired = isCredentialsNonExpired,
       _isEnabled = isEnabled;

  /// {@template security_user_with_roles}
  /// Creates a [SecurityUser] from role names and plain authority strings.
  ///
  /// Role names that do not already start with `ROLE_` are prefixed
  /// automatically; entries in [authorities] are used verbatim.
  ///
  /// ### Parameters
  /// - [username]: the login identifier.
  /// - [password]: the encoded password, if any.
  /// - [roles]: role names to prefix and grant.
  /// - [authorities]: fine-grained permissions to grant as-is.
  /// - [isAccountNonExpired], [isAccountNonLocked],
  ///   [isCredentialsNonExpired], [isEnabled]: account-state flags.
  ///
  /// ### Returns
  /// A user whose authority set contains both roles and permissions.
  /// {@endtemplate}
  /// {@macro security_user}
  factory SecurityUser.withRoles({
    required String username,
    String? password,
    List<String> roles = const [],
    List<String> authorities = const [],
    bool isAccountNonExpired = true,
    bool isAccountNonLocked = true,
    bool isCredentialsNonExpired = true,
    bool isEnabled = true,
  }) {
    final granted = <GrantedAuthority>{
      for (final role in roles) ...{
        SimpleGrantedAuthority(role.startsWith('ROLE_') ? role : 'ROLE_$role')
      },
      for (final auth in authorities) ...{
        SimpleGrantedAuthority(auth)
      },
    };
    return SecurityUser(
      username: username,
      password: password,
      authorities: granted,
      isAccountNonExpired: isAccountNonExpired,
      isAccountNonLocked: isAccountNonLocked,
      isCredentialsNonExpired: isCredentialsNonExpired,
      isEnabled: isEnabled,
    );
  }

  /// {@template security_user_copy_with}
  /// Returns a copy of this user with an updated password.
  ///
  /// ### Parameters
  /// - [password]: the replacement hash; when `null`, the current password is
  ///   retained.
  ///
  /// ### Returns
  /// A new [SecurityUser] with identical identity, authorities, and flags.
  /// {@endtemplate}
  /// {@macro security_user}
  SecurityUser copyWith({String? password}) => SecurityUser(
    username: username,
    password: password ?? this.password,
    authorities: authorities,
    isAccountNonExpired: _isAccountNonExpired,
    isAccountNonLocked: _isAccountNonLocked,
    isCredentialsNonExpired: _isCredentialsNonExpired,
    isEnabled: _isEnabled,
  );

  @override
  String toString() => 'SecurityUser(username: $username, enabled: ${isEnabled()}, authorities: $authorities)';

  /// Contributes the immutable identity fields to equality and hashing.
  ///
  /// The mutable [password] is excluded because it is a credential, not part of
  /// the user's identity.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    username,
    authorities,
    _isAccountNonExpired,
    _isAccountNonLocked,
    _isCredentialsNonExpired,
    _isEnabled,
  ];
}

/// {@template user_details_checker}
/// Policy contract that validates a loaded [UserDetails] before or after a
/// credential comparison.
///
/// A checker is the seam that decides whether an account may authenticate at
/// all. Splitting the decision out of a provider lets applications replace the
/// policy, add audit hooks, or relax a specific rule without editing the
/// provider. Implementations inspect the account flags on [UserDetails] and
/// throw an [AccountStatusException] subtype when the account is unusable.
///
/// ### Contract
/// - [check] returns normally when the user may proceed.
/// - [check] throws a [LockedException], [DisabledException],
///   [AccountExpiredException], or [CredentialsExpiredException] when the
///   corresponding state makes the account unusable.
/// - Implementations must be stateless or thread-safe; a provider may call
///   them for concurrent requests.
///
/// ### Example
/// ```dart
/// const checker = AccountStatusUserDetailsChecker();
/// checker.check(user); // throws if the account is locked, disabled, or expired
/// ```
///
/// ### See also
/// - [AccountStatusUserDetailsChecker] — the default pre-authentication policy.
/// - [CredentialsExpiredUserDetailsChecker] — the default post-authentication policy.
/// {@endtemplate}
abstract interface class UserDetailsChecker {
  /// Validates [user] and throws when the account is unusable.
  ///
  /// ### Parameters
  /// - [user]: the loaded account details to inspect.
  ///
  /// ### Throws
  /// An [AccountStatusException] subtype describing the first failed check.
  void check(UserDetails user);
}

/// {@template account_status_user_details_checker}
/// Default [UserDetailsChecker] that rejects locked, disabled, or expired
/// accounts before a password is compared.
///
/// Checks run in a fixed order so the most actionable status wins when several
/// flags are set: locked, then disabled, then account expired. It intentionally
/// does not inspect credentials expiry; that check belongs after a successful
/// password comparison and is provided by
/// [CredentialsExpiredUserDetailsChecker].
///
/// ### Contract and invariants
/// - The checker is stateless and can be shared across requests.
/// - A user with every flag set to `true` passes.
/// {@endtemplate}
final class AccountStatusUserDetailsChecker implements UserDetailsChecker {
  /// {@macro account_status_user_details_checker}
  const AccountStatusUserDetailsChecker();

  @override
  void check(UserDetails user) {
    if (!user.isAccountNonLocked()) {
      throw LockedException();
    }
    if (!user.isEnabled()) {
      throw DisabledException();
    }
    if (!user.isAccountNonExpired()) {
      throw AccountExpiredException();
    }
  }
}

/// {@template credentials_expired_user_details_checker}
/// Default [UserDetailsChecker] that rejects an account whose credentials have
/// expired.
///
/// Providers run this after the presented password has been verified, so a
/// caller only learns that a password change is required once the password is
/// known to be correct. That ordering avoids turning the check into an oracle
/// for valid usernames.
///
/// ### Contract and invariants
/// - The checker is stateless and can be shared across requests.
/// - It throws [CredentialsExpiredException] when
///   [UserDetails.isCredentialsNonExpired()] is `false`.
/// {@endtemplate}
final class CredentialsExpiredUserDetailsChecker implements UserDetailsChecker {
  /// {@macro credentials_expired_user_details_checker}
  const CredentialsExpiredUserDetailsChecker();

  @override
  void check(UserDetails user) {
    if (!user.isCredentialsNonExpired()) {
      throw CredentialsExpiredException();
    }
  }
}