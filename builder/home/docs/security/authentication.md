---
title: Authentication
description: Providers, the authentication manager, custom authentication, loading users and authentication events.
---

# Authentication

Authentication establishes who is calling. In Jetleaf it is a chain: a token carries credentials, an `AuthenticationManager` delegates to providers, a provider verifies them against a user store and a password encoder, and the result is an `Authentication` with a principal and authorities.

It answers "who", not "may they". The authorization decision happens later, in the filter chain or in method security. See [Authorization](./authorization.md).

## How an authentication attempt flows

1. A filter builds an `Authentication` token from the request: a user name and password, a bearer JWT, or a custom credential.
2. `ProviderManager` asks each registered provider `supports(token)`.
3. The first provider that supports it validates the credentials.
4. On success the provider returns an authenticated token with a principal and authorities.
5. On failure it throws an authentication exception. The entry point turns that into a `401`.
6. Success and failure events are published if an event publisher is configured.

The distinction between "not authenticated" and "authenticated but not allowed" is the `401` versus `403` response.

## Providers and the authentication manager

`ProviderManager` delegates each `Authentication` request to registered `AuthenticationProvider`s in order. The first provider that supports the token type and returns a trusted result wins.

```dart title="lib/security_config.dart"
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
| Custom `AuthenticationProvider` | Any token type you define. |

## Custom authentication

Implement `AuthenticationProvider`, define `supports(Authentication)` with a Dart `is` check, and perform verification in `authenticate(Authentication)`:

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

    return ApiKeyAuthenticationToken.authenticated(
      credentials: token.credentials,
      principal: SecurityUser.withRoles(
        username: owner,
        roles: const ['SERVICE'],
      ),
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

`BusAuthenticationEventPublisher` publishes authentication outcomes to Jetleaf's event bus. Inject it into `ProviderManager`, then listen from any pod:

```dart title="lib/login_audit.dart"
@Component()
class LoginAudit {
  @EventListener()
  void onSuccess(AuthenticationSuccessEvent event) {
    Log.info('login: ${event.authentication.name}');
  }

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) {
    Log.warn('login failed: ${event.exception.message}');
  }
}
```

Never log raw credentials, passwords, or complete tokens from events.

## When authentication fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| `401` with the right password | Stored value is not a hash the encoder understands | Check the `{id}` prefix and `matches` |
| The user store leaks which user names exist | Different messages for unknown user and wrong password | Return one generic failure |
| Bearer requests are never authenticated | The JWT provider is not in the manager | Add it to `ProviderManager` |
| Authorities are empty | The principal was built without roles | Use `SecurityUser.withRoles` |
| A custom provider is never called | `supports` returns false | Check the token type with `is` |
| Login is slow under load | Password derivation on the request isolate | Use the async encoder methods |
| No success or failure events | No event publisher injected | Pass `eventPublisher` to the manager |

For hashing and upgrades see [Passwords](./passwords.md). For token contents see [JWT](./jwt.md).
