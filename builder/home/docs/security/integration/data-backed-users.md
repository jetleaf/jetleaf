---
title: Users from a database
description: Map a user entity, expose a repository, implement UserDetailsService, and wire the DAO provider.
---

# Users from a database

This page builds a username and password login whose accounts live in
`jetleaf_data`. You will map an account entity, expose a repository, implement
`UserDetailsService` and `UserDetailsPasswordService`, provide a
`PasswordEncoder`, and assemble the `DaoAuthenticationProvider`.

Two responsibilities stay separate. The **user store** answers "which account
has this name, and what authorities and flags does it have". The **password
store** answers "does this presented secret match the stored hash". A repository
serves the first; a `PasswordEncoder` serves the second. Neither does the other's
job, even when both values sit in one table row.

:::note
Jetleaf ships no data-backed `UserDetailsService`. The only implementation in
`jetleaf_security` is `InMemoryUserDetailsManager`, so everything below is a
composition of public APIs: `UserDetailsService`, `UserDetailsPasswordService`,
`SecurityUser`, `DaoAuthenticationProvider`, `ProviderManager`, the encoder
factory, and a generated `JetleafRepository`. See
[Users, authorities and user services](../jetleaf-security/users-and-authorities.md)
for the contracts themselves.
:::

## The user entity

The entity is the account row. Store the hash in a column of its own, keep the
four account flags as positive booleans so they map directly onto `UserDetails`,
and give the username a unique constraint because login treats it as the key.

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

  @Column(name: 'password_hash', nullable: false, length: 255)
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

The class needs a zero-argument constructor and writable fields, because the
runtime instantiates it and assigns columns through setters. `length: 255` on the
hash column leaves room for a self-describing `{id}` hash, which is longer than a
bare SHA-256 hex digest.

:::note
`@ElementCollection` and `@CollectionTable` apply to relational dialects. On a
document store, put the roles list inside the account document.
:::

The roles column is part of the user store, not the password store. Authorities
are read for authorization; the hash is read only for verification.

## The repository

Declare the repository as a contract and let `jl build` generate it. The derived
method `findByUsername` is the only lookup login needs.

```dart title="lib/account_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

import './account.dart';

@Repository('accountRepository')
abstract interface class AccountRepository
    extends JetleafRepository<Account, int> {
  Future<Account?> findByUsername(String username);
}
```

`jl build` writes the implementation under `lib/_jetleaf/proxies/data/` and
registers it as a pod named `accountRepository`. Inject it by the contract type
`AccountRepository`; do not construct it.

The nullable return is deliberate. A missing username is a normal lookup result
here, and the service below turns it into `UsernameNotFoundException`. A
required `Future<Account>` would instead throw
`EmptyResultDataAccessException` from the repository, which is a data-layer
error, not an authentication one.

## UserDetailsService

The service is the bridge between the account row and the security contracts. It
implements both `UserDetailsService`, so a provider can load an account, and
`UserDetailsPasswordService`, so a provider can write an upgraded hash back.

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

`loadUserByUsername` returns the account, including the hash, but never compares
a password. `SecurityUser.withRoles` prefixes role names with `ROLE_` and copies
the authority set into an unmodifiable set. `updatePassword` replaces the hash
and returns the updated record; it does not mutate the caller's `user`.

Keep the mapping in one method. If you later add tenant or scope rules, they
belong here, so the provider and the repository stay unaware of them.

## The password encoder pod

The encoder is the password half of the pair. `SecurityAutoConfiguration`
already registers a `DelegatingPasswordEncoder` when the application provides no
`PasswordEncoder` pod, so declare one only to pin parameters or to keep legacy
algorithm ids available.

```dart title="lib/security_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class SecurityConfiguration {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();
}
```

The factory writes Argon2id hashes prefixed with `{argon2id}` and can verify
every algorithm id it registers. Registration code calls `encodeAsync`; login
verification happens inside the provider.

```dart title="lib/registration_service.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/crypto.dart';

import './account.dart';
import './account_repository.dart';

@Service()
class RegistrationService {
  RegistrationService(this._accounts, this._encoder);

  final AccountRepository _accounts;
  final PasswordEncoder _encoder;

  Future<Account> register(String username, String rawPassword) async {
    final account = Account()
      ..username = username
      ..passwordHash = await _encoder.encodeAsync(rawPassword);
    return _accounts.save(account);
  }
}
```

Store the string returned by `encode` verbatim. It carries the algorithm
parameters, salt and digest, and verification needs all of them. See
[Password encoding](../jetleaf-security/password-encoding.md) for the algorithm
table and parameters.

## Wiring the provider

`DaoAuthenticationProvider` joins the two halves. It loads the user through the
`UserDetailsService`, runs the account-state checks, verifies the presented
password with the `PasswordEncoder`, and returns an authenticated token whose
authorities come from the account.

```dart title="lib/authentication_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

import './account_user_details_service.dart';

@Configuration()
class AuthenticationConfiguration {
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

  @Pod()
  AuthenticationManager authenticationManager(
    DaoAuthenticationProvider provider,
  ) =>
      ProviderManager([provider]);
}
```

The service is injected by its concrete type, so the provider receives the one
object that implements both user contracts. `ProviderManager` drives the
providers in order and needs at least one provider or a parent.

After a successful match the provider builds the result token with
`credentials: null`. `ProviderManager` then calls `eraseCredentials()` on the
result because `eraseCredentialsAfterAuthentication` defaults to `true`. Never
return the stored hash as the principal's credential:

- pass `credentials: null` from any custom provider, as
  `DaoAuthenticationProvider` does;
- do not copy `user.obtainPassword()` into a token, a session, or a log line;
- remember that `eraseCredentials()` clears the token's `credentials`, not the
  password field on the principal. The authenticated principal is still the
  `UserDetails` record, and its `obtainPassword()` still returns the hash. Treat
  it as unusable after login. If the principal outlives the request, drop the
  value explicitly (`SecurityUser.password` is mutable) before storing it.

For the rest of the provider set, see
[Managers and providers](../jetleaf-security/managers-and-providers.md) and
[Authentication](../authentication.md).

## Transactions and caching

`updatePassword` performs a read, a mutation and a write. Put a transaction
boundary around such a method so a failed save does not leave the loaded entity
half-updated in the unit of work. `@Transactional` comes from `jetleaf_data`.

```dart title="lib/account_admin_service.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

import './account.dart';
import './account_repository.dart';

@Service()
class AccountAdminService {
  AccountAdminService(this._accounts, this._encoder);

  final AccountRepository _accounts;
  final PasswordEncoder _encoder;

  @Transactional()
  Future<void> changePassword(String username, String rawPassword) async {
    final account = await _accounts.findByUsername(username);
    if (account == null) {
      throw UsernameNotFoundException('User "$username" not found.');
    }
    account.passwordHash = await _encoder.encodeAsync(rawPassword);
    await _accounts.save(account);
  }
}
```

The class must be a pod and the call must go through its proxy; a direct
`await` inside the same object does not start a new transaction.

Caching is optional and sits in front of the user store, not the password
check. `DaoAuthenticationProvider` consults a `UserCache` before calling the
service and writes a loaded user back on a miss. Pass one when you have a cache
pod:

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
    UserCache cache,
  ) =>
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
        userCache: cache,
      );
}
```

A cache must not hand the same mutable instance to two callers, and it must be
evicted when an account changes. The map-backed `UserCache` in
[Users, authorities and user services](../jetleaf-security/users-and-authorities.md)
shows the copy-on-read pattern. The data layer has a separate repository cache
for entity reads; the two solve different problems and can be enabled
independently.

## Migrating hashes

Old rows may hold SHA-256, MD5 or BCrypt hashes without an `{id}` prefix. The
delegating encoder verifies any id you register, while `upgradeEncoding` flags a
hash whose id differs from the default writer. That flag is what drives the
automatic upgrade on login.

Register the legacy verifiers first, and keep the map covering every id still
present in the table:

```dart title="lib/legacy_password_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class LegacyPasswordConfig {
  @Pod()
  PasswordEncoder passwordEncoder() => DelegatingPasswordEncoder(
        PasswordEncoderFactories.ARGON2_ID,
        {
          PasswordEncoderFactories.ARGON2_ID: Argon2idPasswordEncoder(),
          PasswordEncoderFactories.BCRYPT_ID: BCryptPasswordEncoder(),
          PasswordEncoderFactories.SHA256_ID: const Sha256PasswordEncoder(),
        },
      );
}
```

With `userDetailsPasswordService` wired as above, the provider verifies the old
hash, re-encodes the raw password with the current default, and calls
`updatePassword` to persist the new value. The upgrade happens only on a
successful login, because that is the only moment the raw password is available.

A bulk job cannot re-hash a password it does not have. For rows whose owners do
not log in, force a reset through `AccountAdminService.changePassword` (after an
identity check) or expire the credentials so the next login must set a new one.
Do not try to convert an unsalted digest into a stronger one.

After the table holds no legacy ids, remove them from the encoder map. An id you
drop makes its remaining rows unverifiable, and the delegating encoder throws
`IllegalArgumentException` for an unknown id. See
[Password storage](../concepts/password-storage.md) for the format background and
[Exceptions](../jetleaf-security/exceptions.md) for the failure types.

For the contracts behind this composition, read
[Users, authorities and user services](../jetleaf-security/users-and-authorities.md)
and [Password encoding](../jetleaf-security/password-encoding.md). To connect
the provider to an HTTP login form, continue with
[Form login](../jetleaf-web-security/form-login.md), and for provider ordering
see [Managers and providers](../jetleaf-security/managers-and-providers.md).
