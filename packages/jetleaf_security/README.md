<div align="center">

# jetleaf_security

**Authentication, authorization, JWT, and web security for Jetleaf applications.**

[![pub package](https://img.shields.io/pub/v/jetleaf_security.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_security)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_security` adds a security layer to a Jetleaf web application: authentication providers, authorization rules, an ordered filter chain, JWT and JWK handling, password hashing, session policies, CORS/CSRF/header/rate-limit filters, and method-level guards. It builds on Jetleaf pods and the `jetleaf_web` filter pipeline. The current principal is carried in a forked Dart zone rather than a thread-local.

## Features

- **Authentication** — `ProviderManager`, `DaoAuthenticationProvider`, `InMemoryUserDetailsManager`, `SecurityUser`, bearer/basic/form converters, form login, HTTP Basic, logout, remember-me, and `AuthenticationEventPublisher` events.
- **Authorization** — `HttpSecurity` with a fluent `authorizeHttpRequests` DSL, typed `AuthorizationManager<T>` decisions (grant, deny, or abstain), role hierarchy, and `@PreAuthorize` / `@PostAuthorize` / `@Secured` / `@RolesAllowed` / `@PreFilter` / `@PostFilter` / `@AuthorizeReturnObject` method guards.
- **Filter chain** — `FilterChainProxy` validates the request target with a firewall, selects the first matching `SecurityFilterChain`, and denies unmatched requests by default; chains are ordered with `order(int)` and scoped with `securityMatcher(RequestMatcher)`.
- **JWT and JWK** — `JwtTokenProvider` issues access and refresh tokens; `DartJwtDecoder`, a composable `OAuth2TokenValidator` chain, `JwkSet`/`JwkSource` lookup, JWE support, and `OAuth2ResourceServer` verify external tokens.
- **Password hashing** — delegating encoder with `{id}` prefixes; Argon2id, BCrypt, PBKDF2, SCrypt, SHA-256, MD5, LDAP SHA and no-op encoders, each with async variants.
- **Sessions** — `SessionCreationPolicy` (`always`, `ifRequired`, `never`, `stateless`), context repositories, and session-fixation protection (`ChangeSessionIdAuthenticationStrategy`).
- **Protection filters** — CORS, CSRF (cookie or session repository, XOR-masked tokens), security headers (HSTS, CSP with a per-request nonce), and bounded token-bucket rate limiting.
- **OAuth2 / OIDC** — resource-server bearer verification, opaque-token introspection, an OAuth2 client engine, and provider verifiers for Google, Apple, and GitHub.
- **Security context** — `SecurityContextHolder` with zone-scoped `runWithContext`.

## Installation

```yaml
dependencies:
  jetleaf_core: ^2.1.0
  jetleaf_web: ^2.1.2
  jetleaf_security: ^1.0.3

dev_dependencies:
  jetleaf_tools: ^1.1.3
```

```sh
dart pub get
```

Import the barrels you need, or the unified `package:jetleaf_security/jetleaf_security.dart`:

```dart
import 'package:jetleaf_security/config.dart';         // HttpSecurity, auto-configuration
import 'package:jetleaf_security/authentication.dart'; // managers, providers, tokens
import 'package:jetleaf_security/authorization.dart';  // authorization managers, expressions
import 'package:jetleaf_security/annotation.dart';     // @PreAuthorize, @EnableMethodSecurity
import 'package:jetleaf_security/core.dart';           // context, user details, exceptions
import 'package:jetleaf_security/crypto.dart';         // password encoders
import 'package:jetleaf_security/filter.dart';         // filters, matchers, chains
import 'package:jetleaf_security/jwt.dart';            // JWT/JWK API
import 'package:jetleaf_security/oauth2.dart';         // OAuth2/OIDC support
```

## Quick Start

### 1. Configure security pods

`SecurityAutoConfiguration` installs overridable defaults. Declare a pod of the same type to replace a default.

```dart
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
@EnableWebSecurity()
@EnableMethodSecurity()
final class SecurityConfig {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  UserDetailsService userDetailsService(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager([
        SecurityUser.withRoles(
          username: 'alice',
          password: encoder.encode('s3cret'),
          roles: ['ADMIN'],
        ),
        SecurityUser.withRoles(
          username: 'bob',
          password: encoder.encode('hunter2'),
          roles: ['USER'],
        ),
      ]);

  @Pod()
  JwtTokenProvider jwtProvider() => JwtTokenProvider.hmac(
        secret: 'a-long-random-signing-secret-change-me',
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
      ProviderManager([
        DaoAuthenticationProvider(
          userDetailsService: users,
          passwordEncoder: encoder,
        ),
        jwt,
      ], eventPublisher: events);

  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..csrf((csrf) => csrf.disable())
            ..cors((cors) => cors.configuration(const CorsConfiguration(
                  allowedOrigins: ['https://app.example.com'],
                )))
            ..sessionManagement((session) =>
                session.sessionCreationPolicy(SessionCreationPolicy.stateless))
            ..authenticationManager(manager)
            ..authorizeHttpRequests((auth) {
              auth.requestMatchers(['/api/auth/**']).permitAll();
              auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
              auth.anyRequest().authenticated();
            }))
        .build();
}
```

Contribute one or more `SecurityFilterChain` pods. `FilterChainProxy` discovers them and dispatches to the first matching chain; set `order()` when chains can overlap.

### 2. Guard controller methods

```dart
@RestController('/api/reports')
class ReportController {
  @PreAuthorize("hasRole('ADMIN') or #orgId == principal.organizationId")
  Future<Report> getReport(String orgId) async => ...;

  @PostAuthorize('returnObject.ownerId == authentication.name')
  Future<AuditLog> getAuditLog(String orgId) async => ...;
}
```

### 3. Issue and verify a JWT

```dart
import 'package:jetleaf_security/jwt.dart';

final provider = JwtTokenProvider.hmac(
  secret: 'a-long-random-signing-secret',
  issuer: 'https://auth.example.com',
  audience: 'orders-api',
);

final token = provider.generateAccessToken(
  subject: 'alice',
  roles: ['ADMIN'],
);

final claims = await provider.verifyToken(token);
print(claims.subject); // alice
```

`JwtTokenProvider` also issues refresh tokens with `generateRefreshToken` and implements `AuthenticationProvider`, so adding it to a `ProviderManager` lets `Authorization: Bearer <token>` requests authenticate.

### 4. Hash and upgrade passwords

```dart
import 'package:jetleaf_security/crypto.dart';

final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();

final hash = encoder.encode('correct horse battery staple');
print(encoder.matches('correct horse battery staple', hash)); // true

if (encoder.upgradeEncoding(hash)) {
  final upgraded = encoder.encode('correct horse battery staple');
  // Persist the new hash.
}
```

Hashes carry their algorithm id (for example `{argon2id}`), so stored passwords can be migrated gradually. Every encoder exposes `encodeAsync` and `matchesAsync`: Argon2id, BCrypt, PBKDF2 and SCrypt run the derivation in an isolate, while the cheap encoders simply delegate to their synchronous form.

## Core Concepts

### Filter chains

`HttpSecurity` builds an immutable `SecurityFilterChain`. Filters are added in a fixed order; `addFilterBefore(filter, Type)` and `addFilterAfter(filter, Type)` position custom filters relative to built-ins. CSRF, exception translation, context binding, and the authorization gate are always part of a chain; CORS, headers, rate limiting, and the authentication/login/logout/remember-me filters are added only when configured. `FilterChainProxy` runs a request firewall before chain matching and denies a request that matches no chain.

### Authorization rules

`authorizeHttpRequests` registers rules evaluated first-match-wins:

```dart
..authorizeHttpRequests((auth) {
  auth.requestMatchers(['/health', '/api/auth/**']).permitAll();
  auth.requestMatcher('/api/admin/**', method: 'GET').hasRole('ADMIN');
  auth.requestMatchers(['/api/manager/**']).hasAnyRole(['ADMIN', 'MANAGER']);
  auth.requestMatcher('/api/reports/**').hasAuthority('REPORT_READ');
  auth.anyRequest().authenticated();
})
```

Terminals are `permitAll()`, `denyAll()`, `authenticated()`, `hasRole()`, `hasAnyRole()`, `hasAuthority()`, `hasAnyAuthority()`, and `access(...)`. `hasRole` prepends `ROLE_`; `hasAuthority` uses the value verbatim. Rules are typed managers, so a role name is never spliced into an expression. The first matching rule wins, and a request that matches none is denied unless the filter is constructed with `defaultPermit: true`; that flag requires a terminal `anyRequest()` rule, which must be the last rule.

### Method security

`@PreAuthorize` and `@PostAuthorize` are enabled by `@EnableMethodSecurity()`; `@Secured` and `@RolesAllowed` require `securedEnabled: true` and `jsr250Enabled: true`. `@PreFilter`/`@PostFilter` additionally require `filterEnabled: true`, and `@AuthorizeReturnObject` requires `authorizeReturnObjectEnabled: true`. Annotations are resolved from the method, an inherited or interface method, the declaring class and its supertypes, and meta-annotations, with a method-level declaration winning over a class-level one. The expression grammar supports `hasRole`, `hasAnyRole`, `hasAuthority`, `hasPermission(target, permission)`, `isAuthenticated`, `#methodParameter`, `principal.*`, `authentication.*`, `returnObject.*`, `in`, `matches`, `between`, the ternary operator, `@bean` references, `T(Type)` references, and selection/projection on collections.

### Security context

```dart
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

await SecurityContextHolder.runWithContext(() async {
  final token = UsernamePasswordAuthenticationToken.authenticated(principal: 'alice');
  SecurityContextHolder.setContext(SecurityContext(token));

  final auth = SecurityContextHolder.getContext().authentication;
  if (auth == null || !auth.isAuthenticated) {
    throw InsufficientAuthenticationException();
  }
  print('Welcome, ${auth.name}');
});
```

Outside a `runWithContext` scope, `getContext()` returns a read-only empty context and `setContext` throws `IllegalStateException`; nested scopes inherit the outer binding unless an explicit context is passed.

`SecurityContextHolderFilter` loads, binds, saves, and clears the context for each request.

## Examples

### Multiple chains

```dart
@Pod()
SecurityFilterChain healthChain() => (HttpSecurity()
      ..securityMatcher(PathPatternMatcher('/health/**'))
      ..order(-1)
      ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
    .build();

@Pod()
SecurityFilterChain apiChain(AuthenticationManager manager) => (HttpSecurity()
      ..securityMatcher(PathPatternMatcher('/api/**'))
      ..order(0)
      ..csrf((csrf) => csrf.disable())
      ..authenticationManager(manager)
      ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
    .build();
```

### Form login, logout, remember-me and resource server

Every configurer is a DSL method on `HttpSecurity`. Configure with a callback; the configurer methods themselves return `void`, so call them inside a block:

```dart
@Pod()
SecurityFilterChain appChain(AuthenticationManager manager) => (HttpSecurity()
      ..securityMatcher(PathPatternMatcher('/**'))
      ..authenticationManager(manager)
      ..formLogin((form) {
        form.loginPage('/login');
        form.loginProcessingUrl('/login');
        form.defaultSuccessUrl('/home');
        form.permitAll();
      })
      ..httpBasic((basic) => basic.realm('orders'))
      ..logout((logout) {
        logout.logoutUrl('/logout');
        logout.logoutSuccessUrl('/login');
        logout.deleteCookies(['JSESSIONID']);
      })
      ..rememberMe((remember) {
        remember.key('a-long-random-remember-me-key');
        remember.tokenValidity(const Duration(days: 14));
      })
      ..requestCache((cache) => cache.requestCache(HttpSessionRequestCache()))
      ..anonymous((anonymous) => anonymous.key('anonymous-key'))
      ..authorizeHttpRequests((auth) {
        auth.requestMatchers(['/login', '/assets/**']).permitAll();
        auth.anyRequest().authenticated();
      }))
    .build();
```

For bearer tokens, configure the resource server on the same chain. `jwkSetUri` verifies signed JWTs against a remote key set; `opaqueToken` verifies opaque tokens by introspection:

```dart
..oauth2ResourceServer((rs) {
  rs.jwkSetUri(
    Uri.parse('https://issuer.example.com/jwks'),
    issuer: 'https://issuer.example.com',
    audience: 'orders-api',
  );
  // Or, for opaque tokens:
  // rs.opaqueToken(introspector);
})
```

### Verify tokens from an external issuer

```dart
final server = OAuth2ResourceServer.withJwkSetUri(
  Uri.parse('https://issuer.example.com/jwks'),
  expectedIssuer: 'https://issuer.example.com',
  expectedAudience: 'orders-api',
);
final principal = await server.authenticateBearer(compactJwt);
```

```dart
final decoder = DartJwtDecoder.withKey(
  key,
  validator: JwtValidator(
    expectedIssuer: 'https://issuer.example.com',
    expectedAudience: 'orders-api',
    clockSkew: Duration(seconds: 30),
  ),
);
final claims = await decoder.decode(compactJwt);
```

Signatures are verified before claims; algorithms come from a closed allowlist and keys are filtered by use and type.

### Protection filters

```dart
(HttpSecurity()
  ..csrf((csrf) => csrf.disable()) // or configure double-submit cookie/header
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
  ..rateLimit(const RateLimitConfig(
    capacity: 120,
    refillTokens: 120,
    refillPeriod: Duration(minutes: 1),
    trustedProxies: {'127.0.0.1'},
  )))
  .build();
```

### Role hierarchy

```dart
@Pod()
RoleHierarchy roleHierarchy() =>
    RoleHierarchy('ROLE_ADMIN > ROLE_MODERATOR > ROLE_USER');

// In the chain:
..roleHierarchy(hierarchy)
```

An `ADMIN` then satisfies rules that require `MODERATOR` or `USER`.

### Session policies

```dart
..sessionManagement((session) =>
    session.sessionCreationPolicy(SessionCreationPolicy.ifRequired))
```

| Policy | Context storage | Behaviour |
|:---|:---|:---|
| `stateless` | `NullSecurityContextRepository` | Never reads or writes a session; an inbound session cookie is ignored |
| `never` | `HttpSessionSecurityContextRepository` (no creation) | Reads an existing session only |
| `ifRequired` | `HttpSessionSecurityContextRepository` | Creates a session when the context is saved |
| `always` | `HttpSessionSecurityContextRepository` | Adds a session-creation filter so a session always exists |

On successful authentication in a stateful policy, `ChangeSessionIdAuthenticationStrategy` runs. It invalidates the old session, asks the transport for a fresh one, and restores the attributes when the identifier actually changed. When the transport cannot issue a new identifier, it expires the `JSESSIONID` cookie instead of claiming the id was rotated.

### Authentication events

```dart
@Component()
class LoginAudit {
  @EventListener()
  void onSuccess(AuthenticationSuccessEvent event) {
    print('login: ${event.authentication.name}');
  }

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) {
    print('failed login: ${event.exception.message}');
  }
}
```

### Load users from a database

```dart
class DatabaseUserDetailsService implements UserDetailsService {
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

For a custom credential shape, implement `AuthenticationProvider`, define `supports(Authentication)`, and add it to `ProviderManager`. Providers are tried in order and the first trusted token wins.

## Caveats and Limitations

- **Method security needs generated proxies.** Secured classes must be non-`final`, carry a stereotype (`@RestController`, `@Service`, `@Component`, `@Configuration`, `@Pod`, …), and be built with `jl build` (or `jl proxy`). Otherwise interception silently does not happen and the annotations are inert. `final`, `sealed`, and `mixin class` targets cannot be proxied.
- **No authentication filter means 401.** Pass an `AuthenticationManager` to the chain and include a provider for the token type you send.
- **`hasRole` adds a prefix.** `hasRole('ADMIN')` checks `ROLE_ADMIN`; use `hasAuthority('ADMIN')` for an exact string.
- **Stateless chains lose sessions.** Under `SessionCreationPolicy.stateless` the context repository is `NullSecurityContextRepository`; switch to `ifRequired` or `always` if you need session-backed authentication.
- **CSRF is on by default.** A bearer-token API should call `csrf((csrf) => csrf.disable())`; a cookie-authenticated browser app should keep CSRF and send the token header.
- **Missing AOT registrar.** When `dart run` binds no port or pod lookups fail, the generated registrar is missing; use `jl dev` + `jl run`, or pass `registerGeneratedArtifacts` in the entrypoint.
- **JWT validation is strict.** A mismatch in issuer, audience, expiry, or clock skew fails verification; align `JwtValidator` with the issuer. A token is never accepted only because its signature is valid.
- **HSTS is HTTPS-only.** `Strict-Transport-Security` is written only when the request URI scheme is `https`. Behind a TLS-terminating proxy that sees `http`, terminate TLS in the server or expose the original scheme.
- **Opaque tokens need an introspector.** `opaqueToken(...)` only works when you supply an `OpaqueTokenIntrospector`; otherwise the resource server configurer is a no-op.
- **Unknown requests are denied.** With no matching chain `FilterChainProxy` returns 403; add a fallback `AnyRequestMatcher` chain if you want different handling.

## Testing

```sh
dart analyze
dart test
```

The suite covers known-answer vectors for Argon2id, BCrypt, PBKDF2, and RFC 7515 JWS, JWT clock-skew and algorithm-confusion cases, JWKS handling, filter-chain behaviour, and method-security interception. Interception is tested with constructed invocation contexts; there is no generated-proxy integration test yet. The example application under `example/` runs an end-to-end web server with multiple security chains.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Security documentation | [jetleaf.hapnium.com/docs/security](https://jetleaf.hapnium.com/docs/security) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
