---
title: Users, authorities and user services
description: UserDetails, SecurityUser, in-memory users, status checkers and loading users from a database.
---

# Users, authorities and user services

This page covers the stored-user side of authentication: how Jetleaf represents
an account, how role names become authorities, and how a provider loads a user
from memory or from `jetleaf_data`. It is for application code that authenticates
people with a username and a password.

A user record and an authenticated token are different objects. The record
(`UserDetails`) describes an account. The token (`Authentication`) is the result
of a successful check. Providers read the first and produce the second.

## The UserDetails contract

`UserDetails` is the contract for a stored account. An authentication provider
depends on it instead of on your entity class, so the same provider works with an
in-memory map, a SQL table or a directory.

| Member | Returns |
| --- | --- |
| `obtainUsername()` | The unique login identifier. |
| `obtainPassword()` | The encoded password hash, or `null` when the account cannot authenticate with a password. |
| `obtainAuthorities()` | A non-null set of `GrantedAuthority`, treated as read-only. |
| `isAccountNonExpired()` | Whether the account has not expired. |
| `isAccountNonLocked()` | Whether the account is not locked. |
| `isCredentialsNonExpired()` | Whether the stored credentials have not expired. |
| `isEnabled()` | Whether the account is enabled. |

The password accessor returns a hash, never a plaintext password. Verification
happens in the provider with a `PasswordEncoder`, not in the user record.

A service that reads the flags can be injected wherever you need to explain why a
login is refused:

```dart title="lib/login_policy.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class LoginPolicy {
  /// Returns null when the account may authenticate, otherwise the reason.
  String? rejectionReason(UserDetails user) {
    if (!user.isAccountNonLocked()) return 'account locked';
    if (!user.isEnabled()) return 'account disabled';
    if (!user.isAccountNonExpired()) return 'account expired';
    if (!user.isCredentialsNonExpired()) return 'credentials expired';
    return null;
  }
}
```

### The four account flags

All four flags are positive: `true` means the account is usable. A provider
rejects the user when any flag is `false`; it does not leave that decision to
authorization code.

| Flag | `false` means | Exception raised |
| --- | --- | --- |
| `isAccountNonLocked()` | The account is locked. | `LockedException` |
| `isEnabled()` | The account is disabled. | `DisabledException` |
| `isAccountNonExpired()` | The account has expired. | `AccountExpiredException` |
| `isCredentialsNonExpired()` | The password must be changed. | `CredentialsExpiredException` |

The first three are checked before the password is compared. The credentials
flag is checked after a successful comparison. That ordering means a caller only
learns that a password change is required once the password is known to be
correct, so the check does not reveal which usernames exist. See
[Credentials and factors](../concepts/credentials-and-factors.md) for the wider
credential model.

## SecurityUser

`SecurityUser` is the built-in `UserDetails` implementation. Its constructor
takes the username, an optional password, a set of authorities and the four flags,
which all default to `true`:

```dart title="lib/user_store_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class UserStoreConfiguration {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  UserDetails alice(PasswordEncoder encoder) => SecurityUser.withRoles(
        username: 'alice',
        password: encoder.encode('correct horse battery staple'),
        roles: const ['ADMIN'],
        authorities: const ['reports:read'],
      );
}
```

The authority set is copied and wrapped with `Set.unmodifiable` at construction
time. The password field stays mutable so a provider can replace an outdated
hash after a successful login.

### withRoles and the ROLE_ prefix

`SecurityUser.withRoles(...)` builds authorities from two lists:

- Each entry in `roles` becomes a `SimpleGrantedAuthority`. A role that does not
  already start with `ROLE_` gets the prefix, so `ADMIN` becomes `ROLE_ADMIN`.
- Each entry in `authorities` is used verbatim, so `reports:read` stays
  `reports:read`.

Both lists land in the same set, and duplicates collapse. A role is therefore
just an authority with a naming convention. See
[Access control models](../concepts/access-control-models.md) for how roles,
authorities and permissions differ.

```dart title="lib/authority_names.dart"
import 'package:jetleaf_security/core.dart';

void main() {
  final user = SecurityUser.withRoles(
    username: 'alice',
    roles: const ['ADMIN'],
    authorities: const ['reports:read'],
  );

  final names =
      user.obtainAuthorities().map((a) => a.obtainAuthority()).toSet();
  print(names.contains('ROLE_ADMIN')); // true
  print(names.contains('reports:read')); // true
}
```

### copyWith

`copyWith({String? password})` returns a new `SecurityUser` with the same
username, authorities and flags. A non-null `password` replaces the current hash;
`null` keeps it. Because `null` means "keep", the method cannot clear a password.

Equality ignores the password, since it is a credential rather than part of the
user's identity. A service that rotates a hash can therefore compare the result
to the original by identity fields alone:

```dart title="lib/password_rotator.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Service()
class PasswordRotator {
  PasswordRotator(this._encoder);

  final PasswordEncoder _encoder;

  SecurityUser rotate(SecurityUser user, String rawPassword) =>
      user.copyWith(password: _encoder.encode(rawPassword));
}
```

## UserDetailsService

`UserDetailsService` has one method:

```dart
Future<UserDetails> loadUserByUsername(String username);
```

It returns the matching user or throws `UsernameNotFoundException`. Implementations
are expected to be stateless and safe for concurrent use; caching is an
implementation detail.

A user store is not a password store. The service locates and returns an account,
including its hash, but it never compares a password. Comparison belongs to the
`PasswordEncoder`, which the provider calls. Keeping the two apart lets the store
be a map, a table or a directory without changing how passwords are hashed or
verified. See [Password storage](../concepts/password-storage.md).

Application code usually depends on the service rather than on a concrete store:

```dart title="lib/user_directory.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class UserDirectory {
  UserDirectory(this._users);

  final UserDetailsService _users;

  Future<Set<String>> authorityNames(String username) async {
    try {
      final user = await _users.loadUserByUsername(username);
      return user
          .obtainAuthorities()
          .map((authority) => authority.obtainAuthority())
          .toSet();
    } on UsernameNotFoundException {
      return {};
    }
  }
}
```

## InMemoryUserDetailsManager

`InMemoryUserDetailsManager` is a `UserDetailsService` backed by a map. It also
implements `UserDetailsPasswordService`. Use it for tests, demos and small
deployments. The map is not synchronized, so populate it before sharing the
manager with concurrent request handlers.

Its constructor accepts an optional list of users. Each one is registered
through `createUser`, so a duplicate username fails immediately:

```dart title="lib/dev_user_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class DevUserConfiguration {
  @Pod()
  InMemoryUserDetailsManager userDetailsManager(PasswordEncoder encoder) {
    final users = InMemoryUserDetailsManager();
    users.createUser(SecurityUser.withRoles(
      username: 'alice',
      password: encoder.encode('alice-password'),
      roles: const ['ADMIN'],
    ));
    users.createUser(SecurityUser.withRoles(
      username: 'bob',
      password: encoder.encode('bob-password'),
      roles: const ['USER'],
    ));
    return users;
  }
}
```

### Case-insensitive names

Every operation lower-cases the username before touching the map: `createUser`,
`updateUser`, `deleteUser`, `userExists` and `loadUserByUsername`. `ALICE` and
`alice` are the same account.

```dart title="lib/account_maintenance.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class AccountMaintenance {
  AccountMaintenance(this._users);

  final InMemoryUserDetailsManager _users;

  Future<bool> rename(String oldName, String newName) async {
    if (!_users.userExists(oldName)) return false;
    if (_users.userExists(newName)) return false;

    final existing = await _users.loadUserByUsername(oldName);
    _users.updateUser(SecurityUser.withRoles(
      username: newName,
      password: existing.obtainPassword(),
      authorities: existing
          .obtainAuthorities()
          .map((authority) => authority.obtainAuthority())
          .toList(),
    ));
    _users.deleteUser(oldName);
    return true;
  }
}
```

### create, update, delete, exists

| Method | Behavior |
| --- | --- |
| `createUser(user)` | Adds the user under its lower-cased username. Throws `IllegalArgumentException` when the name already exists. |
| `updateUser(user)` | Replaces an existing user. Throws `UsernameNotFoundException` when the name is absent. |
| `deleteUser(username)` | Removes the user. An unknown name is ignored. |
| `userExists(username)` | Returns whether the name is registered. |
| `updatePassword(user, newPassword)` | Replaces the stored password and returns a copy. Throws `UsernameNotFoundException` when the user is gone. |

## Account status checkers

A `UserDetailsChecker` is the policy seam that decides whether a loaded account
may authenticate at all. Its one method, `check(UserDetails user)`, returns
normally when the user may proceed and throws an `AccountStatusException`
subtype otherwise.

Two implementations ship with the package:

| Checker | Checks | Runs |
| --- | --- | --- |
| `AccountStatusUserDetailsChecker` | Locked, then disabled, then account expired. | Before the password comparison. |
| `CredentialsExpiredUserDetailsChecker` | Credentials expired. | After the password matches. |

`DaoAuthenticationProvider` applies them as `preAuthenticationChecks` and
`postAuthenticationChecks`. The order inside `authenticate` is fixed: load the
user, run the pre-checks, compare the password, run the post-checks. This is why
a locked account is rejected before its password is even looked at.

A provider can be wired with the defaults stated explicitly, which also makes
the two roles visible:

```dart title="lib/authentication_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class AuthenticationConfiguration {
  @Pod()
  DaoAuthenticationProvider daoAuthenticationProvider(
    UserDetailsService users,
    PasswordEncoder encoder,
  ) =>
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
        preAuthenticationChecks: const AccountStatusUserDetailsChecker(),
        postAuthenticationChecks: const CredentialsExpiredUserDetailsChecker(),
      );

  @Pod()
  AuthenticationManager authenticationManager(
    DaoAuthenticationProvider provider,
  ) =>
      ProviderManager([provider]);
}
```

Replace either checker when your policy differs, for example to add an audit
hook or to reject an account whose tenant is suspended. The interface is small
enough that a custom checker stays testable on its own.

## UserCache and NullUserCache

Loading a user is often a database round trip, so `DaoAuthenticationProvider`
consults a `UserCache` before it calls the `UserDetailsService`. On a miss it
loads the user and writes it to the cache.

`UserCache` has three methods:

- `obtainUserFromCache(String username)` returns the cached user or `null`.
- `putUserInCache(UserDetails user)` stores or replaces the entry.
- `removeUserFromCache(String username)` drops it, so the next lookup reloads.

`NullUserCache` is the default. It stores nothing, so the provider behaves as if
caching did not exist. Replacing it changes the provider's performance, not its
decisions.

A cache must not hand the same mutable instance to two callers. `SecurityUser`
has a mutable password, so copy it on the way out:

```dart title="lib/map_user_cache.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Component()
class MapUserCache implements UserCache {
  final Map<String, SecurityUser> _entries = {};

  @override
  UserDetails? obtainUserFromCache(String username) =>
      _entries[username.toLowerCase()]?.copyWith();

  @override
  void putUserInCache(UserDetails user) {
    if (user is SecurityUser) {
      _entries[user.obtainUsername().toLowerCase()] = user;
    }
  }

  @override
  void removeUserFromCache(String username) {
    _entries.remove(username.toLowerCase());
  }
}
```

The example only stores `SecurityUser`, because it is the one implementation the
package can copy safely. Other `UserDetails` implementations are left uncached
rather than shared.

:::caution
This map grows without a limit. In a long-running process use a bounded cache
with an eviction policy, and remove an entry when the account changes.
:::

Wire the cache into the provider:

```dart title="lib/cached_authentication_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class CachedAuthenticationConfiguration {
  @Pod()
  DaoAuthenticationProvider daoAuthenticationProvider(
    UserDetailsService users,
    PasswordEncoder encoder,
    MapUserCache cache,
  ) =>
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
        userCache: cache,
      );
}
```

## UserDetailsPasswordService

`UserDetailsPasswordService` persists a re-encoded hash after a successful
login:

```dart
Future<UserDetails> updatePassword(UserDetails user, String newPassword);
```

It returns the updated record and throws `UsernameNotFoundException` when the
account no longer exists. Implementations must not mutate a shared `user` in
place.

`DaoAuthenticationProvider` calls it only when both conditions hold: a
`PasswordEncoder` reports `upgradeEncoding(encodedPassword)` as `true`, and a
password service is configured. It then writes the updated user back to the user
cache. Without a service, an outdated hash still verifies but is never upgraded.

`InMemoryUserDetailsManager` already implements the contract, so one pod can
serve as both the user store and the password service:

```dart title="lib/password_upgrade_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class PasswordUpgradeConfiguration {
  @Pod()
  InMemoryUserDetailsManager userDetailsManager(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager([
        SecurityUser.withRoles(
          username: 'alice',
          password: encoder.encode('old-password'),
          roles: const ['USER'],
        ),
      ]);

  @Pod()
  DaoAuthenticationProvider daoAuthenticationProvider(
    InMemoryUserDetailsManager users,
    PasswordEncoder encoder,
  ) =>
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
        userDetailsPasswordService: users,
      );
}
```

## Loading users from jetleaf_data

A `UserDetailsService` can be backed by a `jetleaf_data` repository. Keep the
mapping in one place: the entity holds the account row, and the service turns it
into a `UserDetails`. The repository supplies the hash; the provider still does
the comparison.

Start with an entity. The four flags are stored as positive booleans so they map
directly onto `UserDetails`:

```dart title="lib/account.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'accounts')
class Account {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  @Column(name: 'username', nullable: false, unique: true)
  String username = '';

  @Column(name: 'password_hash', nullable: false)
  String passwordHash = '';

  @ElementCollection()
  @CollectionTable(
    name: 'account_roles',
    joinColumn: 'account_id',
    valueColumn: 'role',
  )
  List<String> roles = [];

  @Column(name: 'enabled')
  bool enabled = true;

  @Column(name: 'account_non_expired')
  bool accountNonExpired = true;

  @Column(name: 'account_non_locked')
  bool accountNonLocked = true;

  @Column(name: 'credentials_non_expired')
  bool credentialsNonExpired = true;

  Account();
}
```

:::note
`@ElementCollection` applies to relational dialects. On a document store, store
the roles list inside the account document instead.
:::

Declare the repository. `jl build` generates the implementation, and Jetleaf
registers it as a pod you can inject by contract type:

```dart title="lib/account_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

import './account.dart';

@Repository('accountRepository')
abstract interface class AccountRepository
    extends JetleafRepository<Account, int> {
  Future<Account?> findByUsername(String username);
}
```

The service implements both user contracts, so a re-encoded hash is written
back through the same repository:

```dart title="lib/account_user_details_service.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

import './account.dart';
import './account_repository.dart';

@Service()
class AccountUserDetailsService
    implements UserDetailsService, UserDetailsPasswordService {
  AccountUserDetailsService(this._accounts);

  final AccountRepository _accounts;

  @override
  Future<UserDetails> loadUserByUsername(String username) async {
    final account = await _accounts.findByUsername(username);
    if (account == null) {
      throw UsernameNotFoundException('User "$username" not found.');
    }
    return _toDetails(account);
  }

  @override
  Future<UserDetails> updatePassword(
    UserDetails user,
    String newPassword,
  ) async {
    final account = await _accounts.findByUsername(user.obtainUsername());
    if (account == null) {
      throw UsernameNotFoundException(
        'User "${user.obtainUsername()}" not found.',
      );
    }
    account.passwordHash = newPassword;
    await _accounts.save(account);
    return _toDetails(account);
  }

  UserDetails _toDetails(Account account) => SecurityUser.withRoles(
        username: account.username,
        password: account.passwordHash,
        roles: account.roles,
        isEnabled: account.enabled,
        isAccountNonExpired: account.accountNonExpired,
        isAccountNonLocked: account.accountNonLocked,
        isCredentialsNonExpired: account.credentialsNonExpired,
      );
}
```

Finally, wire the provider. The service is a pod, and so is the generated
repository it receives:

```dart title="lib/account_security_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

import './account_user_details_service.dart';

@Configuration()
class AccountSecurityConfiguration {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  DaoAuthenticationProvider daoAuthenticationProvider(
    AccountUserDetailsService users,
    PasswordEncoder encoder,
  ) =>
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
        userDetailsPasswordService: users,
      );
}
```

Run `dart run jetleaf_tools:jl build` after adding the entity or repository so
the generated implementation and reflection registry include them. See the
data documentation for the repository and entity details.

For how the loaded user becomes a request identity, see
[Security fundamentals](../concepts/security-fundamentals.md). For hash
algorithms and upgrades, see
[Password storage](../concepts/password-storage.md).
