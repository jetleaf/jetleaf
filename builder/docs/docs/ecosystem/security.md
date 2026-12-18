---
title: Security
description: Authenticate users, authorize requests and methods, issue JWTs, encode passwords, and wire filter chains with jetleaf_security.
---

# Security

`jetleaf_security` adds authentication, authorization, session handling, JWT and OAuth2 verification, password hashing, and a full filter chain to Jetleaf web applications. It follows the mental model of Spring Security: a `SecurityFilterChain` per application surface, an `AuthenticationManager` that delegates to providers, and method security for business operations.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_web: ^2.1.2
  jetleaf_security: ^1.0.2
```

```dart
import 'package:jetleaf_security/jetleaf_security.dart';
```

The package also publishes focused barrels:

| Import | Contents |
| --- | --- |
| `package:jetleaf_security/config.dart` | `HttpSecurity`, `SecurityFilterChain`, session policies, auto-configuration. |
| `package:jetleaf_security/authentication.dart` | `AuthenticationManager`, `ProviderManager`, `DaoAuthenticationProvider`, tokens. |
| `package:jetleaf_security/authorization.dart` | Authorization managers, expressions, role hierarchy. |
| `package:jetleaf_security/annotation.dart` | `@EnableWebSecurity`, `@EnableMethodSecurity`, `@PreAuthorize`, `@PostAuthorize`, `@Secured`, `@RolesAllowed`. |
| `package:jetleaf_security/core.dart` | `SecurityContextHolder`, `UserDetails`, `SecurityUser`, exceptions. |
| `package:jetleaf_security/crypto.dart` | Password encoders and factories. |
| `package:jetleaf_security/filter.dart` | Built-in filters, `SecurityFilter`, `FilterChainProxy`. |
| `package:jetleaf_security/jwt.dart` | Encoders, decoders, validators, keys, claims. |
| `package:jetleaf_security/oauth2.dart` | Resource server and OAuth2/OIDC provider verifiers. |

import 'package:jetleaf_security/annotation.dart';
```

Enable the web and method security features on your application class:

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

@EnableWebSecurity()
@EnableMethodSecurity(
  prePostEnabled: true,
  securedEnabled: true,
  jsr250Enabled: true,
)
@JetleafApplicationStarter()
class Application {}
```

- `@EnableWebSecurity({debug = false})` installs the web filter chain support.
- `@EnableMethodSecurity({prePostEnabled = true, securedEnabled = false, jsr250Enabled = false})` turns on `@PreAuthorize`/`@PostAuthorize`, `@Secured`, and `@RolesAllowed` respectively.
- Run `jl build` after adding or changing security annotations so generated proxies and metadata are up to date.

## Authentication

### Providers and the authentication manager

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

### Custom authentication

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

### Loading users from data access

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

### Passwords

Passwords are stored as `{id}`-prefixed hashes so the algorithm can be upgraded without a flag day:

```dart
final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();

final hash = encoder.encode('correct horse battery staple');

if (encoder.matches('correct horse battery staple', hash)) {
  // authenticated
}

if (encoder.upgradeEncoding(hash)) {
  final upgraded = encoder.encode(rawPassword);
  // persist upgraded hash
}
```

Supported algorithms are Argon2id, BCrypt, and PBKDF2. `encodeAsync` and `matchesAsync` run the expensive derivation on a separate isolate, keeping request processing non-blocking.

## Filter chains

A `SecurityFilterChain` defines which URLs it secures, the filters it contains, and the authorization rules. Declare each chain as a `@Pod`; the framework's `FilterChainProxy` discovers all of them and selects the first matching chain by order.

```dart
@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain publicChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/health/**'))
        ..order(-1)
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();

  @Pod()
  SecurityFilterChain apiChain(
    AuthenticationManager manager,
    RoleHierarchy hierarchy,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..order(0)
            ..csrf((csrf) => csrf.disable())
            ..cors((cors) => cors.configuration(const CorsConfiguration(
                  allowedOrigins: ['https://app.example.com'],
                  allowedMethods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
                  allowedHeaders: ['Authorization', 'Content-Type'],
                  allowCredentials: true,
                  maxAgeSeconds: 3600,
                )))
            ..headers(const SecurityHeadersConfig(
              strictTransportSecurity: 'max-age=31536000; includeSubDomains',
              contentSecurityPolicy: "default-src 'self'",
            ))
            ..sessionManagement(
              (session) => session
                  .sessionCreationPolicy(SessionCreationPolicy.stateless),
            )
            ..roleHierarchy(hierarchy)
            ..authenticationManager(manager)
            ..addFilterBefore(AuditFilter(), AuthenticationFilter)
            ..authorizeHttpRequests((auth) => auth
                .requestMatchers(['/api/public/**']).permitAll()
                .requestMatcher('/api/admin/**').hasRole('ADMIN')
                .anyRequest().authenticated()))
          .build();
}
```

### Authorization rules

Rules are evaluated first-match-wins. Terminals include:

| Terminal | Allows the request when |
| --- | --- |
| `permitAll()` | Always. |
| `denyAll()` | Never. |
| `authenticated()` | The caller is authenticated. |
| `hasRole('ADMIN')` | The caller has `ROLE_ADMIN`. `hasRole` adds the `ROLE_` prefix. |
| `hasAnyRole([...])` | The caller has any of the prefixed roles. |
| `hasAuthority('REPORT_READ')` | The caller has the exact authority string. |
| `hasAnyAuthority([...])` | The caller has any of the exact authority strings. |
| `access('...')` | An expression evaluates to true. |

Scope rules with `requestMatcher(path, {method: 'GET'})` or `requestMatchers([...])`. Configure `..roleHierarchy(RoleHierarchy('ROLE_ADMIN > ROLE_MODERATOR > ROLE_USER'))` to let higher roles satisfy lower-role checks.

### Protection filters

- **CSRF** is enabled on stateful browser chains. Keep it on for cookie authentication; disable it only on token-only APIs with `csrf((csrf) => csrf.disable())`. With double-submit cookies, clients must send the CSRF cookie value in the configured header.
- **CORS** is added when configured through `cors(...)` with a `CorsConfiguration`.
- **Security headers** are set with `headers(SecurityHeadersConfig(...))`.
- **Rate limiting** for filter-chain requests uses `RateLimitConfig(capacity, refillTokens, refillPeriod, trustedProxies)`. For per-method quotas, see [Caching and rate limiting](../ecosystem/resource.md).

### Sessions

```dart
..sessionManagement((session) =>
    session.sessionCreationPolicy(SessionCreationPolicy.ifRequired))
```

| Policy | Context storage | Behavior |
| --- | --- | --- |
| `stateless` | `NullSecurityContextRepository` | Never reads or writes a session. Use for bearer-token APIs. |
| `never` | Session-backed, no creation | Reads an existing session only. |
| `ifRequired` | Session-backed | Creates a session when the security context changes. |
| `always` | Session-backed | Always creates a session. |

Stateful policies add session-fixation protection: successful login migrates attributes to a fresh session, invalidates the old one, and issues a new `JSESSIONID` cookie.

### Custom filters

Extend `SecurityFilter` and override `order` and `doFilter`, then place it with `addFilterBefore`/`addFilterAfter`:

```dart
final class ApiKeyAuthenticationFilter extends SecurityFilter {
  ApiKeyAuthenticationFilter(this.authenticationManager);

  final AuthenticationManager authenticationManager;

  @override
  int get order => -55;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final key = request.getHeaders().getFirst('X-Api-Key');
    if (key != null && key.isNotEmpty) {
      final result = await authenticationManager.authenticate(
        ApiKeyAuthenticationToken.unauthenticated(
          key,
          details: request.getOrigin(),
        ),
      );
      SecurityContextHolder.getContext().authentication = result;
    }
    await chain.next(request, response);
  }
}
```

Place it before `AuthenticationFilter`:

```dart
..addFilterBefore(ApiKeyAuthenticationFilter(manager), AuthenticationFilter)
```

### Entry points and access denied handling

Customize error responses per chain:

```dart
..exceptionHandling((exceptions) {
  exceptions.authenticationEntryPoint(
    const BearerAuthenticationEntryPoint(realm: 'orders-api'),
  );
  exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
})
```

The default web error handling is described in [Error handling](../web/error-handling.md).

## Security context

The active identity lives in a zone-local context accessible through `SecurityContextHolder`:

```dart
final auth = SecurityContextHolder.getContext().authentication;
if (auth == null || !auth.isAuthenticated) {
  throw InsufficientAuthenticationException();
}

final username = auth.name;
final authorities = auth.authorities;
```

`SecurityContextHolderFilter` loads, binds, saves, and clears the context for each request. In background work started outside a request, bind the context explicitly with `SecurityContextHolder.runWithContext(...)`.

## Method security

With `@EnableMethodSecurity()` on the application class, annotate pod methods that need authorization:

```dart
@Service()
class ReportService {
  @PreAuthorize("hasRole('ADMIN')")
  Future<void> deleteReport(String id) async { ... }

  @PreAuthorize("hasAuthority('REPORT_READ') and #id.startsWith('rep_')")
  Future<Report> load(String id) async { ... }

  @PostAuthorize("returnObject.owner == authentication.name")
  Future<Report> loadOwn(String id) async { ... }

  @RolesAllowed(['ADMIN', 'AUDITOR'])
  Future<AuditSummary> summary() async { ... }

  @Secured(['REPORT_WRITE'])
  Future<void> publish(String id) async { ... }
}
```

- `@PreAuthorize(expression)` runs before the method. Expressions support `hasRole`, `hasAnyRole`, `hasAuthority`, `isAuthenticated`, `#parameterName`, `principal`, `authentication`, and boolean `and`/`or`/`not`.
- `@PostAuthorize(expression)` runs after the method and can read `returnObject`.
- `@Secured([...])` requires one of the exact authority strings; `@RolesAllowed([...])` receives role names.

Interception requires a generated proxy for the target class. Annotate the class with a pod stereotype, do not make it `final`, `sealed`, or `mixin class`, and rebuild with `jl build`.

## JWT

Create a provider with a shared HMAC secret (or configure a key pair):

```dart
final provider = JwtTokenProvider.hmac(
  secret: Platform.environment['JWT_SECRET']!,
  issuer: 'https://auth.example.com',
  audience: 'orders-api',
  accessTokenExpiration: const Duration(minutes: 15),
  refreshTokenExpiration: const Duration(days: 7),
);

final accessToken = provider.generateAccessToken(
  subject: 'alice',
  roles: ['ADMIN'],
);

final refreshToken = provider.generateRefreshToken(subject: 'alice');

final claims = await provider.verifyToken(accessToken);
print(claims.subject);
```

- Signatures are verified before claims, algorithms come from a closed allowlist, and keys are filtered by use and type.
- Configure `JwtValidator(expectedIssuer: ..., expectedAudience: ..., clockSkew: Duration(seconds: 30))` so issuer, audience, and expiry match between issuer and verifier.
- Because `JwtTokenProvider` implements `AuthenticationProvider`, adding it to `ProviderManager` allows `Authorization: Bearer <token>` requests to authenticate automatically.
- Use environment configuration for secrets. Never commit signing secrets or reuse them across environments.
- Store refresh tokens securely on the client and rotate them on use if your threat model requires revocation.

## OAuth2 and OIDC

Use `OAuth2ResourceServer.withJwkSetUri` to verify tokens issued by an external identity provider:

```dart
final server = OAuth2ResourceServer.withJwkSetUri(
  Uri.parse('https://issuer.example.com/.well-known/jwks.json'),
  expectedIssuer: 'https://issuer.example.com',
  expectedAudience: 'orders-api',
);

final principal = await server.authenticateBearer(compactJwt);
```

With a locally configured key, use a decoder and validator directly:

```dart
final decoder = DartJwtDecoder.withKey(
  key,
  validator: JwtValidator(
    expectedIssuer: 'https://issuer.example.com',
    expectedAudience: 'orders-api',
    clockSkew: const Duration(seconds: 30),
  ),
);
final claims = decoder.decode(compactJwt);
```

Google, Apple, and GitHub provider verifiers (`GoogleOAuth2Provider`, `AppleOAuth2Provider`, `GitHubOAuth2Provider`) help verify OIDC identity tokens from those providers.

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

## Common pitfalls

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `@PreAuthorize` has no effect | No generated proxy for the target class | Run `jl build`; remove `final`/`sealed`/`mixin class`; add a pod stereotype. |
| Every request returns `401` | No authentication filter or no provider supporting the token | Attach an `AuthenticationManager` and add a matching provider; for bearer JWTs, include `JwtTokenProvider` in `ProviderManager`. |
| Every request returns `403` | Missing role or authority | Remember `hasRole` adds `ROLE_`; use `hasAuthority` for exact values. |
| Session context is lost | `stateless` policy uses the null repository | Use `ifRequired` or `always` for session-backed authentication. |
| CSRF rejects a valid request | Missing double-submit cookie/header | Send the CSRF cookie value in the configured header, or disable CSRF only for pure bearer-token APIs. |
| Password checks always fail | Hash produced by another algorithm | Use the delegating encoder and keep `{id}` prefixes. |
| JWT verification fails | Issuer, audience, or clock skew mismatch | Match `JwtValidator` settings to the token issuer. |

## Next steps

- [Authentication guide](../guides/authentication.md)
- [Error handling](../web/error-handling.md)
- [Middleware and filters](../web/middleware.md)
- [Caching and rate limiting](../ecosystem/resource.md)
