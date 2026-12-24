import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import '../shared/exceptions.dart';
import '../identity/granted_authority.dart';
import './user_details.dart';
import './user_details_service.dart';

/// {@template in_memory_user_details_manager}
/// Non-persistent [UserDetailsService] backed by an in-memory map, suitable for
/// testing, demos, and lightweight deployments.
///
/// Usernames are matched case-insensitively by lower-casing the supplied key.
/// The backing map is not synchronized; populate it before publishing the
/// manager to concurrent request handlers, or guard external mutation.
///
/// ### Example
/// ```dart
/// final users = InMemoryUserDetailsManager([
///   SecurityUser.withRoles(username: 'alice', password: hash, roles: ['ADMIN']),
/// ]);
/// final alice = await users.loadUserByUsername('ALICE');
/// ```
///
/// ### See also
/// - [UserDetailsService] — the contract this manager fulfils.
/// - [UserDetailsPasswordService] — upgrades stored hashes after login.
/// {@endtemplate}
class InMemoryUserDetailsManager implements UserDetailsService, UserDetailsPasswordService {
  final Map<String, UserDetails> _users = {};

  /// {@macro in_memory_user_details_manager}
  ///
  /// Each supplied user is registered through [createUser], so a duplicate
  /// username in [users] is rejected immediately.
  InMemoryUserDetailsManager([Iterable<UserDetails> users = const []]) {
    for (final user in users) {
      createUser(user);
    }
  }

  /// Registers a new user.
  ///
  /// ### Parameters
  /// - [user]: the user to add; its username is the lookup key.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when a user with the same username already
  /// exists.
  void createUser(UserDetails user) {
    final key = user.obtainUsername().toLowerCase();
    if (_users.containsKey(key)) {
      throw IllegalArgumentException('User "${user.obtainUsername()}" already exists.');
    }
    _users[key] = user;
  }

  /// Replaces an existing user.
  ///
  /// ### Parameters
  /// - [user]: the replacement, matched by username.
  ///
  /// ### Throws
  /// [UsernameNotFoundException] when no user with that username is registered.
  void updateUser(UserDetails user) {
    final key = user.obtainUsername().toLowerCase();
    if (!_users.containsKey(key)) {
      throw UsernameNotFoundException('User "${user.obtainUsername()}" not found.');
    }
    _users[key] = user;
  }

  /// Removes a user by username.
  ///
  /// ### Parameters
  /// - [username]: the key to remove, matched case-insensitively. Unknown
  ///   usernames are ignored.
  void deleteUser(String username) {
    _users.remove(username.toLowerCase());
  }

  /// Returns whether a user with the given username exists.
  ///
  /// ### Parameters
  /// - [username]: the key to test, matched case-insensitively.
  ///
  /// ### Returns
  /// `true` when the user is registered.
  bool userExists(String username) => _users.containsKey(username.toLowerCase());

  @override
  Future<UserDetails> loadUserByUsername(String username) async {
    final user = _users[username.toLowerCase()];
    if (user == null) {
      throw UsernameNotFoundException('User "$username" not found.');
    }
    return _defensiveCopy(user);
  }

  @override
  Future<UserDetails> updatePassword(UserDetails user, String newPassword) async {
    final key = user.obtainUsername().toLowerCase();
    final existing = _users[key];
    if (existing == null) {
      throw UsernameNotFoundException('User "${user.obtainUsername()}" not found.');
    }
    final updated = existing is SecurityUser
        ? existing.copyWith(password: newPassword)
        : _ImmutableUserDetails(existing, password: newPassword);
    _users[key] = updated;
    return _defensiveCopy(updated);
  }

  /// Returns an independent copy of [user].
  ///
  /// [SecurityUser] copies itself with [SecurityUser.copyWith]; any other
  /// implementation is captured in an [_ImmutableUserDetails] snapshot. Either
  /// way the caller cannot mutate the stored instance through the result.
  UserDetails _defensiveCopy(UserDetails user) {
    if (user is SecurityUser) {
      return user.copyWith();
    }
    return _ImmutableUserDetails(user);
  }
}

/// Immutable snapshot of a [UserDetails] instance.
///
/// Every value is read once at construction and the authority set is wrapped
/// with [Set.unmodifiable], so later mutation of the source cannot change this
/// object and mutation of this object cannot reach the source. The optional
/// [password] replaces the source value, which is how a re-encoded hash is
/// staged without mutating the original.
final class _ImmutableUserDetails implements UserDetails {
  /// Captures [source], optionally replacing its [password].
  _ImmutableUserDetails(UserDetails source, {String? password})
      : username = source.obtainUsername(),
        password = password ?? source.obtainPassword(),
        authorities = Set.unmodifiable(source.obtainAuthorities()),
        _isAccountNonExpired = source.isAccountNonExpired(),
        _isAccountNonLocked = source.isAccountNonLocked(),
        _isCredentialsNonExpired = source.isCredentialsNonExpired(),
        _isEnabled = source.isEnabled();

  final String username;
  @override
  String obtainUsername() => username;

  final String? password;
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
}