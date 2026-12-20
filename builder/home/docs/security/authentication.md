---
title: Authentication
description: Providers, the authentication manager, custom authentication, loading users and authentication events.
---

# Authentication

Authentication establishes who is calling. In Jetleaf it is a chain: a token carries credentials, an `AuthenticationManager` delegates to providers, and a provider verifies them. A `DaoAuthenticationProvider` checks a user store and a password encoder; a JWT or OAuth2 provider verifies a signed token. The result is an `Authentication` with a principal and authorities.

It answers "who", not "may they". The authorization decision happens later, in the filter chain or in method security. See [Authorization](./authorization.md).

## How an authentication attempt flows

1. A filter builds an `Authentication` token from the request: a user name and password, a bearer JWT, or a custom credential.
2. `ProviderManager` asks each registered provider `supports(token)`.
3. Each supporting provider is tried in order. It may decline by returning `null` or throw an `AuthenticationException`; the manager records the failure and tries the next supporting provider. An `AccountStatusException` is rethrown immediately.
4. The first non-null result wins and becomes an authenticated token with a principal and authorities. If none succeeds, an optional parent manager is consulted.
5. On failure the last authentication exception reaches the entry point, which writes a `401`.
6. Success and failure events are sent to the configured `AuthenticationEventPublisher` (a no-op publisher by default).

The distinction between "not authenticated" and "authenticated but not allowed" is the `401` versus `403` response.

## Providers and the authentication manager

`ProviderManager` delegates each `Authentication` request to registered `AuthenticationProvider`s in order. Every supporting provider is attempted, and the first non-null result wins. A provider that returns `null` or throws an `AuthenticationException` is skipped in favour of the next one; an `AccountStatusException` is rethrown. If none succeeds, an optional `parent` manager is consulted. A manager with an empty provider list and no parent throws `IllegalArgumentException`.

```dart title="lib/security_config.dart"
import 'dart:io';

@Configuration()
class SecurityConfig {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  UserDetailsService userDetailsService(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager([
        SecurityUser.withRoles(
          username: 'alice',
          password: encoder.encode('correct horse battery staple'),
          roles: ['ADMIN'],
        ),
        SecurityUser.withRoles(
          username: 'bob',
          password: encoder.encode('hunter2'),
          roles: ['USER'],
        ),
      ]);

  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: Platform.environment['JWT_SECRET']!,
        issuer: 'https://auth.example.com',
        audience: 'orders-api',
      );

  @Pod()
  AuthenticationManager authenticationManager(
    UserDetailsService users,
    PasswordEncoder encoder,
    JwtTokenProvider jwt,
    AuthenticationEventPublisher events,
  ) =>
      ProviderManager(
        [
          DaoAuthenticationProvider(
            userDetailsService: users,
            passwordEncoder: encoder,
          ),
          jwt,
        ],
        eventPublisher: events,
      );
}
```

Built-in providers:

| Provider | Handles |
| --- | --- |
| `DaoAuthenticationProvider` | `UsernamePasswordAuthenticationToken` using a `UserDetailsService` and `PasswordEncoder`. |
| `JwtTokenProvider` | Bearer JWTs when added to the manager; also issues tokens. |
| `OAuth2ResourceServer` | Bearer JWTs verified against a JWK set or a supplied decoder. |
| Custom `AuthenticationProvider` | Any token type you define. |

## Custom authentication

Implement `AuthenticationProvider`, define `supports(Authentication)` with a Dart `is` check, and perform verification in `authenticate(Authentication)`:

```dart title="lib/api_key_authentication_token.dart"
final class ApiKeyAuthenticationToken implements Authentication {
  ApiKeyAuthenticationToken.unauthenticated(this.credentials, {this.details})
      : principal = null,
        authorities = const {},
        _isAuthenticated = false;

  ApiKeyAuthenticationToken.authenticated({
    required this.principal,
    required this.authorities,
    this.details,
  })  : credentials = null,
        _isAuthenticated = true;

  @override
  final Object? principal;
  @override
  Object? credentials;
  @override
  final Set<GrantedAuthority> authorities;
  @override
  final Object? details;
  bool _isAuthenticated;

  @override
  bool get isAuthenticated => _isAuthenticated;

  @override
  set isAuthenticated(bool value) {
    checkAuthenticationRevocation(value);
    _isAuthenticated = false;
  }

  @override
  String get name => principal?.toString() ?? 'api-key-client';

  @override
  void eraseCredentials() => credentials = null;
}
```

```dart title="lib/api_key_authentication_provider.dart"
final class ApiKeyAuthenticationProvider implements AuthenticationProvider {
  ApiKeyAuthenticationProvider(this._keys);

  final Map<String, String> _keys;

  @override
  bool supports(Authentication authentication) =>
      authentication is ApiKeyAuthenticationToken;

  @override
  Future<Authentication> authenticate(Authentication authentication) async {
    final token = authentication as ApiKeyAuthenticationToken;
    final owner = _keys[token.credentials];

    if (owner == null) {
      throw BadCredentialsException('Unknown API key');
    }

    final user = SecurityUser.withRoles(
      username: owner,
      roles: const ['SERVICE'],
    );

    return ApiKeyAuthenticationToken.authenticated(
      principal: user,
      authorities: user.authorities,
    );
  }
}
```

For custom credentials loaded from your own database, implement `UserDetailsService` and return a `UserDetails` built with `SecurityUser.withRoles(...)`.

## Loading users from data access

```dart title="lib/database_user_details_service.dart"
final class DatabaseUserDetailsService implements UserDetailsService {
  DatabaseUserDetailsService(this._users);

  final UserRepository _users;

  @override
  Future<UserDetails> loadUserByUsername(String username) async {
    final row = await _users.findByUsername(username);
    if (row == null) throw UsernameNotFoundException(username);

    return SecurityUser.withRoles(
      username: row.username,
      password: row.passwordHash,
      roles: row.roles,
    );
  }
}
```

## Events and auditing

`BusAuthenticationEventPublisher` publishes authentication outcomes to Jetleaf's event bus. It is available as a pod, but `ProviderManager` defaults to a no-op publisher, so inject it explicitly, then listen from any pod:

```dart title="lib/login_audit.dart"
@Component()
class LoginAudit {
  final _log = Log('LoginAudit');

  @EventListener()
  void onSuccess(AuthenticationSuccessEvent event) {
    _log.info('login: ${event.authentication.name}');
  }

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) {
    _log.warn('login failed: ${event.exception.message}');
  }
}
```

Never log raw credentials, passwords, or complete tokens from events.

## Tokens

Every credential is an `Authentication`. The package ships these token types:

| Token | Factories | Notes |
| --- | --- | --- |
| `UsernamePasswordAuthenticationToken` | `.unauthenticated(principal:, credentials:, details:)`, `.authenticated(principal:, credentials:, authorities:, details:)` | The `authenticated` form has unmodifiable authorities. `name` prefers `UserDetails.username`. `eraseCredentials()` nulls the credentials. |
| `JwtAuthenticationToken` | `.unauthenticated(token, {details})`, `.authenticated({claims, principal, token, authorities, details})` | The principal is the claims map. `eraseCredentials()` clears the raw token. |
| `AnonymousAuthenticationToken` | constructor | Defaults to principal `anonymousUser`, authority `ROLE_ANONYMOUS` and empty credentials. It reports `isAuthenticated == true`; the trust resolver, not that flag, classifies it as anonymous. |
| `OAuth2AuthenticationToken` | constructor `{user, authorizedClientRegistrationId, idToken, accessToken, authorities, details, isAuthenticated}` | Produced by the OAuth2 provider verifiers. |

The `isAuthenticated` setter only allows revocation: setting it to `false` works, setting it back to `true` throws.

## Users and authorities

`UserDetails` is the stored-user contract: `username`, nullable `password`, `authorities`, and the four account flags (`isAccountNonExpired`, `isAccountNonLocked`, `isCredentialsNonExpired`, `isEnabled`). `UserDetailsService.loadUserByUsername(String)` returns one or throws `UsernameNotFoundException`.

`SecurityUser` is the built-in implementation:

- `SecurityUser(username:, password:, authorities:, ...flags)`.
- `SecurityUser.withRoles(username:, password:, roles:, authorities:, ...flags)` prefixes each role with `ROLE_` unless it already has it, and adds `authorities` entries verbatim.
- `copyWith({password})` returns a copy; equality ignores the mutable password.

`InMemoryUserDetailsManager` stores users for development and tests: `createUser`, `updateUser`, `deleteUser`, `userExists` and `loadUserByUsername`. User names are case-insensitive, and creating a duplicate throws.

Authorities come from four places: `SecurityUser` roles and authorities, a JWT `roles` claim (configurable through `authoritiesClaimName`), an OAuth2 `scope`/`scp`/`roles` claim, and role-hierarchy expansion at authorization time.

## The manager's options

`ProviderManager(providers, {parent, eraseCredentialsAfterAuthentication = true, eventPublisher})`:

- `parent` is consulted when no local provider succeeds.
- `eraseCredentialsAfterAuthentication` calls `eraseCredentials()` on the winning token before it is returned; keep it on unless you need the raw credential later.
- `eventPublisher` receives success and failure events; the default is a no-op.

`DaoAuthenticationProvider(userDetailsService:, passwordEncoder:, hideUserNotFoundExceptions = true, ...)` loads the user, checks the account status (locked, disabled, expired, credentials expired), and only then calls `PasswordEncoder.matches`. It returns an authenticated token with `credentials: null`. With `hideUserNotFoundExceptions: false`, an unknown user surfaces as `UsernameNotFoundException` instead of `BadCredentialsException`.

## The request pipeline

For a bearer or Basic request in a filter chain:

1. `FilterChainProxy` selects the first chain whose matcher accepts the request, by order.
2. `SecurityContextHolderFilter` loads a context from the repository and binds it to the current zone.
3. `AuthenticationFilter` tries its converters in order: Bearer first, then Basic, unless you configured others.
4. The first token produced is passed to `AuthenticationManager.authenticate`.
5. On success the token is stored in the context, and the session strategy runs.
6. `AnonymousAuthenticationFilter` installs an anonymous token if nothing was authenticated.
7. `AuthorizationFilter` decides. An anonymous or absent caller gets `InsufficientAuthenticationException` (401); an authenticated but denied caller gets `AccessDeniedException` (403).
8. `ExceptionTranslationFilter` renders the response through the entry point or access-denied handler.
9. The context is saved and cleared in `finally`.

## Sessions and context

The session policy chooses the context repository: `stateless` uses `NullSecurityContextRepository`, every other policy uses `HttpSessionSecurityContextRepository` (with `allowSessionCreation` false for `never`). The repository reads the session only when a `JSESSIONID` cookie is present, and does not persist anonymous authentication.

`SecurityContextHolder` is zone-local. Outside a request, bind a context explicitly:

```dart
await SecurityContextHolder.runWithContext(() async {
  SecurityContextHolder.setContext(SecurityContext(auth));
  await doWork();
});
```

Work started inside the scope inherits it across `await`; `getContext()` outside any scope returns a fresh empty context rather than `null`, and `setContext` throws outside a scope.

## When authentication fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| `401` with the right password | The stored hash does not match the encoder's output | Check the `{id}` prefix and call `matches` |
| `500` with the right password | Unknown `{id}` prefix or a malformed hash, which makes the encoder throw | Migrate the stored value, or handle the exception |
| The user store leaks which user names exist | Different messages for unknown user and wrong password | Return one generic failure |
| Bearer requests are never authenticated | The JWT provider is not in the manager | Add it to `ProviderManager` |
| Authorities are empty | The principal was built without roles | Use `SecurityUser.withRoles` |
| A custom provider is never called | `supports` returns false | Check the token type with `is` |
| Login is slow under load | Password derivation on the request isolate | `DaoAuthenticationProvider` calls `matches` synchronously; use a provider that calls `matchesAsync`, or isolate the work yourself |
| No success or failure events | No event publisher injected | Pass `eventPublisher` to the manager |

For hashing and upgrades see [Passwords](./passwords.md). For token contents see [JWT](./jwt.md).
