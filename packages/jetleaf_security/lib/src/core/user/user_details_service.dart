import './user_details.dart';

/// {@template user_cache}
/// Optional cache consulted by authentication providers before they hit the
/// backing [UserDetailsService].
///
/// Loading a user is often a database round trip, so a provider may ask a cache
/// first. The cache is a seam: the default [NullUserCache] caches nothing, and
/// an application can replace it with an LRU or request-scoped implementation
/// without changing the provider.
///
/// ### Contract
/// - [obtainUserFromCache] returns the cached user or `null` on a miss.
/// - [putUserInCache] stores or replaces the entry for the user's username.
/// - [removeUserFromCache] drops the entry so the next lookup reloads it.
/// - Implementations must never return the same mutable instance to two
///   callers; store and hand out defensive copies if the entry is mutable.
///
/// ### See also
/// - [NullUserCache] — the no-op default.
/// - [UserDetailsService] — the backing source on a cache miss.
/// {@endtemplate}
abstract interface class UserCache {
  /// Returns the cached user for [username], or `null` when absent.
  UserDetails? obtainUserFromCache(String username);

  /// Stores [user] under its username, replacing any previous entry.
  void putUserInCache(UserDetails user);

  /// Removes the entry for [username], if any.
  void removeUserFromCache(String username);
}

/// {@template null_user_cache}
/// [UserCache] that stores nothing, used when no cache is configured.
///
/// Every lookup misses and every write is discarded, so a provider behaves as
/// if caching did not exist. The class is stateless with a `const` constructor
/// and safe to share.
///
/// ### See also
/// - [UserCache] — the contract.
/// {@endtemplate}
final class NullUserCache implements UserCache {
  /// {@macro null_user_cache}
  const NullUserCache();

  @override
  UserDetails? obtainUserFromCache(String username) => null;

  @override
  void putUserInCache(UserDetails user) {}

  @override
  void removeUserFromCache(String username) {}
}

/// {@template user_details_password_service}
/// Contract for persisting a re-encoded password after a successful login.
///
/// A [PasswordEncoder] can report that a stored hash uses weaker parameters
/// than it currently produces. When that happens the provider verifies the
/// presented password, encodes it with the current parameters, and asks this
/// service to write the replacement back to the user store. The returned user
/// is the updated record and is what the provider puts in the authenticated
/// token.
///
/// ### Contract
/// - [updatePassword] persists [newPassword] for [user] and returns the updated
///   details, or throws when the store cannot be written.
/// - Implementations must not mutate [user] in place if it is shared.
///
/// ### See also
/// - `DaoAuthenticationProvider` — the caller.
/// - `InMemoryUserDetailsManager` — an in-memory implementation.
/// {@endtemplate}
abstract interface class UserDetailsPasswordService {
  /// Replaces [user]'s password with [newPassword].
  ///
  /// ### Parameters
  /// - [user]: the account being upgraded.
  /// - [newPassword]: the freshly encoded hash to persist.
  ///
  /// ### Returns
  /// The updated [UserDetails], including the new password.
  ///
  /// ### Throws
  /// [UsernameNotFoundException] when the account no longer exists.
  Future<UserDetails> updatePassword(UserDetails user, String newPassword);
}

/// {@template user_details_service}
/// Core interface for components that load user-specific data during
/// authentication.
///
/// Implementations bridge the authentication layer to a user store. They are
/// expected to be stateless and safe for concurrent use; any caching policy is
/// an implementation detail.
///
/// ### Example
/// ```dart
/// final service = InMemoryUserDetailsManager(users);
/// final details = await service.loadUserByUsername(username);
/// ```
///
/// ### See also
/// - [UserDetails] — the value returned by a lookup.
/// {@endtemplate}
abstract interface class UserDetailsService {
  /// Locates the user identified by [username].
  ///
  /// ### Parameters
  /// - [username]: the login identifier to resolve.
  ///
  /// ### Returns
  /// The matching [UserDetails].
  ///
  /// ### Throws
  /// [UsernameNotFoundException] if no user could be found.
  Future<UserDetails> loadUserByUsername(String username);
}