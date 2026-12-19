---
title: Authentication
description: Providers, the authentication manager, custom authentication, loading users and authentication events.
---

# Authentication

## Providers and the authentication manager

`ProviderManager` delegates each `Authentication` request to registered `AuthenticationProvider`s in order. The first provider that supports the token type and returns a trusted result wins.

```dart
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

```dart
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

```dart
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

```dart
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
