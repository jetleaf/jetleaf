---
title: Authentication managers and providers
description: How ProviderManager drives providers in order, how DaoAuthenticationProvider checks a password, and how failures are handled.
---

# Authentication managers and providers

An `AuthenticationManager` is the entry point that verifies an authentication
request. `ProviderManager` implements it by consulting an ordered list of
`AuthenticationProvider`s, and `DaoAuthenticationProvider` is the provider that
checks a username and password against a `UserDetailsService` and a
`PasswordEncoder`. This page is for you when you are wiring that pipeline or
writing your own provider.

The token contract is described in
[Credentials and factors](../../concepts/credentials-and-factors.md); this page
follows one attempt from the manager down to the password comparison and back
to the exception the caller sees.

## AuthenticationManager

`AuthenticationManager` has one method:

```dart
Future<Authentication> authenticate(Authentication authentication);
```

The argument is an untrusted request token. The return value is a different,
trusted token whose `isAuthenticated()` is `true` and whose authorities are
populated. The contract has four rules:

- Failure is signalled by throwing an `AuthenticationException`, never by
  returning `null`.
- The supplied token must not be mutated; a fresh result is produced instead.
- The result must be safe to hand to authorization code.
- Implementations must be safe to call concurrently for independent requests.

A service depends on the interface, not on `ProviderManager`:

```dart title="lib/authentication_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
class AuthenticationService {
  AuthenticationService(this._manager);

  final AuthenticationManager _manager;

  Future<Authentication> signIn(String username, String password) {
    final attempt = UsernamePasswordAuthenticationToken.unauthenticated(
      principal: username,
      credentials: password,
    );
    return _manager.authenticate(attempt);
  }
}
```

The service never inspects the token type. Choosing a provider is the
manager's job.

## ProviderManager

`ProviderManager` holds a `List<AuthenticationProvider>` and an optional
`parent` manager. Its constructor copies the list into an unmodifiable list and
throws `IllegalArgumentException` when the list is empty and no parent is
supplied.

### The algorithm

For one call to `authenticate(token)`, the manager walks the providers in list
order:

1. Call `provider.supports(token)`. A provider that returns `false` is skipped
   without calling `authenticate`.
2. Call `provider.authenticate(token)` and await the result.
3. `null` means the provider declines. Continue with the next provider.
4. A non-null token whose `isAuthenticated()` is `false` is treated as a
   failure: the manager records an `AuthenticationException` and continues.
   A faulty provider cannot plant an unauthenticated token in the result.
5. A non-null, authenticated token wins. The loop stops.
6. An `AuthenticationException` is recorded and the next provider is tried.
7. An `AccountStatusException` is recorded, the attempted token's credentials
   are erased, a failure event is published, and the exception is rethrown
   immediately. Later providers are not tried.

The first non-null *authenticated* result wins. A non-null but unauthenticated
result does not.

After the loop, if no provider produced a result and a `parent` exists, the
parent is asked. If the parent returns an unauthenticated token, that is
recorded as a failure. If the parent throws an `AccountStatusException`, the
child erases credentials and rethrows it without publishing, because the parent
already published for its own attempt. Any other `AuthenticationException`
from the parent is recorded.

Finally, if a result exists, the manager erases credentials as configured and
publishes a success event unless the parent produced the result. If no result
exists, it erases credentials, publishes a failure event, and throws the last
recorded exception, or a fresh `AuthenticationException` with the message
`No AuthenticationProvider found for <token type>` when no provider supported
the token.

The wiring below gives the manager one provider and an event publisher:

```dart title="lib/authentication_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
class AuthenticationConfig {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  InMemoryUserDetailsManager userDetailsManager(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager(<UserDetails>[
        SecurityUser.withRoles(
          username: 'ada',
          password: encoder.encode('correct horse battery staple'),
          roles: ['USER'],
        ),
      ]);

  @Pod()
  BusAuthenticationEventPublisher authenticationEvents() =>
      BusAuthenticationEventPublisher();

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

  @Pod()
  AuthenticationManager authenticationManager(
    DaoAuthenticationProvider dao,
    BusAuthenticationEventPublisher events,
  ) =>
      ProviderManager(
        [dao],
        eventPublisher: events,
      );
}
```

### Parent manager

A parent is a second manager used as a fallback when no provider in the child
handles the token. It lets a tenant-specific manager handle local accounts while
a shared manager handles service tokens, for example:

```dart title="lib/service_authentication_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
class ServiceAuthenticationConfig {
  @Pod()
  AuthenticationManager authenticationManager(
    DaoAuthenticationProvider userProvider,
    JwtTokenProvider serviceProvider,
  ) {
    final serviceManager = ProviderManager([serviceProvider]);
    return ProviderManager(
      [userProvider],
      parent: serviceManager,
    );
  }
}
```

The parent is itself an `AuthenticationManager`, so it can have its own
providers and its own parent. A parent result is returned through the child,
and the child does not publish a second success event for it.

### Credential erasure

Credentials are erased at the end of an attempt, whether it succeeds or fails:

- With `eraseCredentialsAfterAuthentication` at its default `true`, the winning
  token and the attempted token both have `eraseCredentials()` called.
- With it set to `false`, the attempted token is still erased when the result is
  a different object, so the raw password does not stay attached to the request.
- On a failure, and on an `AccountStatusException`, the attempted token is
  erased before the exception is published or thrown.
- Erasure is best effort. An exception from `eraseCredentials()` is swallowed so
  it cannot mask the authentication outcome.

`DaoAuthenticationProvider` already returns a token with `credentials: null`;
the manager's erasure is a second layer of defence.

## AuthenticationProvider

A provider handles one shape of token. It has two methods:

```dart
bool supports(Authentication authentication);
Future<Authentication?> authenticate(Authentication authentication);
```

`supports` inspects the concrete instance, usually with `is`, so subclasses are
accepted naturally. `authenticate` returns `null` when the provider declines the
token. A supported token with invalid credentials must throw instead of
returning `null`, so "not applicable" and "rejected" stay distinct.

The provider below is page-local and not part of Jetleaf. It gates a delegate
with an allow-list and shows both the decline and the throw paths:

```dart title="lib/allowed_user_provider.dart"
import 'package:jetleaf_security/jetleaf_security.dart';

// Not part of Jetleaf: a page-local provider used to show the contract.
final class AllowedUserProvider implements AuthenticationProvider {
  AllowedUserProvider(this._delegate, this._allowed);

  final AuthenticationProvider _delegate;
  final Set<String> _allowed;

  @override
  bool supports(Authentication authentication) =>
      _delegate.supports(authentication);

  @override
  Future<Authentication?> authenticate(
    Authentication authentication,
  ) async {
    if (!supports(authentication)) {
      return null;
    }
    if (!_allowed.contains(authentication.obtainName())) {
      throw BadCredentialsException('Invalid username or password');
    }
    return _delegate.authenticate(authentication);
  }
}
```

A provider is not required to inspect the token again inside `authenticate`,
but doing so keeps it correct when it is called directly.

## DaoAuthenticationProvider

`DaoAuthenticationProvider` supports exactly `UsernamePasswordAuthenticationToken`
and its subclasses. For any other token it returns `null`. Its constructor
takes the user store and encoder, plus optional policy objects:

```dart
DaoAuthenticationProvider({
  required UserDetailsService userDetailsService,
  required PasswordEncoder passwordEncoder,
  bool hideUserNotFoundExceptions = true,
  UserCache? userCache,
  UserDetailsPasswordService? userDetailsPasswordService,
  UserDetailsChecker? preAuthenticationChecks,
  UserDetailsChecker? postAuthenticationChecks,
})
```

### User loading and status checks

The provider resolves the username from the principal: a `UserDetails`
principal is unwrapped to `obtainUsername()`, anything else uses its string
form. A missing or empty raw password is rejected with
`BadCredentialsException` before any lookup.

The user is loaded from `userCache` first. On a miss, `userDetailsService`
is called and the result is written back to the cache. The default cache is
`NullUserCache`, which stores nothing.

Two checks bracket the password comparison:

| Check | Default | Rejects |
| --- | --- | --- |
| `preAuthenticationChecks` | `AccountStatusUserDetailsChecker` | locked, then disabled, then expired account |
| `postAuthenticationChecks` | `CredentialsExpiredUserDetailsChecker` | expired credentials |

The pre-check runs before hashing the password. The post-check runs only after
the password matched, so a caller learns that a password change is needed only
when the password is known to be correct.

### Dummy hash for unknown users

An unknown username and a wrong password must take about the same time. If the
unknown user were rejected before hashing, an attacker could enumerate accounts
by timing alone. When the user is not found and `hideUserNotFoundExceptions`
is `true`, the provider encodes a fixed dummy password once, caches the hash,
and runs `passwordEncoder.matches(rawPassword, dummyHash)` before throwing
`BadCredentialsException`. The same dummy match runs when the stored user has
no password hash.

### PasswordEncoder.matches

`matches(rawPassword, encodedPassword)` returns `true` only when the candidate
derives to the stored hash. Encoders compare in constant time. A malformed or
unreadable stored hash can still make an encoder throw, so the login path keeps
its exception handling.

### Hash upgrade

After a successful match, the provider asks
`passwordEncoder.upgradeEncoding(encodedPassword)`. When that returns `true`
and a `userDetailsPasswordService` is configured, it re-encodes the raw
password with `encodeAsync`, calls `updatePassword(user, newHash)`, and puts the
updated user back in the cache. The returned token carries the upgraded user.
Without a password service, an outdated hash still verifies but is not
upgraded.

The configuration below sets the policies explicitly:

```dart title="lib/dao_authentication_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
class DaoAuthenticationConfig {
  @Pod()
  DaoAuthenticationProvider daoAuthenticationProvider(
    InMemoryUserDetailsManager users,
    PasswordEncoder encoder,
  ) =>
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
        userDetailsPasswordService: users,
        hideUserNotFoundExceptions: false,
        userCache: const NullUserCache(),
        preAuthenticationChecks:
            const AccountStatusUserDetailsChecker(),
        postAuthenticationChecks:
            const CredentialsExpiredUserDetailsChecker(),
      );
}
```

With `hideUserNotFoundExceptions: false`, an unknown username surfaces as
`UsernameNotFoundException` instead of `BadCredentialsException`. The default
is `true`, and it is the safer choice when the error can reach a client.

### hideUserNotFoundExceptions

| Value | Unknown user throws | Timing |
| --- | --- | --- |
| `true` (default) | `BadCredentialsException` | Dummy password match runs |
| `false` | `UsernameNotFoundException` | No dummy match |

`BusAuthenticationEventPublisher` maps both `BadCredentialsException` and
`UsernameNotFoundException` to `AuthenticationFailureBadCredentialsEvent`,
because the exception hierarchy alone cannot tell a wrong password from an
unknown user.

## Ordering providers

The list order is the only ordering mechanism. `supports` is checked first, so
a provider that does not claim the token is never called. When two providers
claim the same token type, the earlier one is tried first, and its authenticated
result wins.

An exception does not end the search, except for an `AccountStatusException`.
That means a later provider can still authenticate after an earlier one threw
`BadCredentialsException`. Put the provider that should be authoritative first,
and remember that an unknown user masked as bad credentials will fall through
to the next provider.

This manager tries a staff store before a customer store:

```dart title="lib/realm_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
class RealmConfig {
  @Pod()
  AuthenticationManager authenticationManager(PasswordEncoder encoder) =>
      ProviderManager([
        DaoAuthenticationProvider(
          userDetailsService: InMemoryUserDetailsManager(<UserDetails>[
            SecurityUser.withRoles(
              username: 'ada',
              password: encoder.encode('staff-secret'),
              roles: ['STAFF'],
            ),
          ]),
          passwordEncoder: encoder,
        ),
        DaoAuthenticationProvider(
          userDetailsService: InMemoryUserDetailsManager(<UserDetails>[
            SecurityUser.withRoles(
              username: 'grace',
              password: encoder.encode('customer-secret'),
              roles: ['CUSTOMER'],
            ),
          ]),
          passwordEncoder: encoder,
        ),
      ]);
}
```

Both providers support `UsernamePasswordAuthenticationToken`, so the order
decides which store is consulted first.

## Failure semantics

All authentication failures extend `AuthenticationException`, which extends
`SecurityException`. The manager's handling depends on the subtype:

| Exception | Meaning | Manager behavior |
| --- | --- | --- |
| `BadCredentialsException` | Wrong password, or an unknown user that was masked | Recorded; the next provider is tried |
| `UsernameNotFoundException` | Unknown user with masking disabled | Recorded; the next provider is tried |
| `DisabledException`, `LockedException`, `AccountExpiredException`, `CredentialsExpiredException` | The account cannot authenticate | Credentials erased, failure published, rethrown immediately |
| Another `AuthenticationException` | A generic verification failure | Recorded; the next provider is tried |
| Any non-`AuthenticationException` | A programming or infrastructure error | Propagates immediately |

The four account-state exceptions are subclasses of `AccountStatusException`.
They are rethrown immediately because they describe the account, not the
credential mechanism, and another provider would only repeat the same verdict.
The immediate rethrow is also why a disabled account does not fall through to a
second user store.

If no provider succeeds, the caller receives the last recorded exception, or a
fresh `AuthenticationException` when no provider supported the token. The
manager never returns `null`.

A caller can separate the cases it can act on:

```dart title="lib/sign_in_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
class SignInService {
  SignInService(this._manager);

  final AuthenticationManager _manager;

  Future<String> signIn(String username, String password) async {
    final attempt = UsernamePasswordAuthenticationToken.unauthenticated(
      principal: username,
      credentials: password,
    );
    try {
      final result = await _manager.authenticate(attempt);
      return 'signed in as ${result.obtainName()}';
    } on AccountStatusException catch (error) {
      return 'account unavailable: ${error.message}';
    } on BadCredentialsException {
      return 'invalid username or password';
    } on AuthenticationException catch (error) {
      return 'sign-in failed: ${error.message}';
    }
  }
}
```

Publishing is a side channel. `ProviderManager` swallows exceptions from the
`AuthenticationEventPublisher`, so a failing audit sink cannot turn a successful
login into a failure or replace the real exception. For the wider attacker
model behind these choices, see [Threat model](../../concepts/threat-model.md);
for the hashing side, see
[Password storage](../../concepts/password-storage.md).
