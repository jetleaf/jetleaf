<div align="center">

# jetleaf_security

**Authentication, authorization, method security, JWT/OAuth2, ACL and password hashing for Jetleaf applications.**

[![pub package](https://img.shields.io/pub/v/jetleaf_security.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_security)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_security` is the generic security layer of a Jetleaf application. It
establishes an identity (authentication), decides what that identity may do
(authorization), and provides the supporting pieces: the security context, user
details, password hashing, JWT/JOSE, OAuth2/OIDC, ACLs and method-level guards.
It does not depend on `jetleaf_web`. Request-bound filters, the `HttpSecurity`
DSL and the CSRF/CORS/session handling live in `jetleaf_web_security`.

The current principal is carried in a forked Dart zone rather than a
thread-local, so concurrent requests on one isolate never share mutable security
state.

## Features

- **Authentication** — `AuthenticationManager` and `ProviderManager` drive
  ordered `AuthenticationProvider`s; `DaoAuthenticationProvider` verifies
  username/password tokens against a user store and a password encoder.
  `UsernamePasswordAuthenticationToken` and `AnonymousAuthenticationToken` carry
  requests and results, and `AuthenticationEventPublisher` reports outcomes.
- **User details** — `UserDetails`, `SecurityUser`, `UserDetailsService` and
  `InMemoryUserDetailsManager`.
- **Security context** — `SecurityContext` and the zone-scoped
  `SecurityContextHolder`.
- **Authorization** — typed `AuthorizationManager<T>` decisions (grant, deny or
  abstain), `AuthorityAuthorizationManager`, `AuthenticatedAuthorizationManager`,
  `ExpressionAuthorizationManager`, the `AuthorizationManagers` combinators and
  `RoleHierarchy`.
- **Expression engine** — `SecurityExpressionParser`, `SecurityExpressionContext`,
  `SecurityExpressionHandler` and custom property resolvers.
- **Method security** — `@EnableMethodSecurity` with `@PreAuthorize`,
  `@PostAuthorize`, `@Secured`, `@RolesAllowed`, `@PreFilter`, `@PostFilter` and
  `@AuthorizeReturnObject`, enforced by method interceptors.
- **Password encoding** — a delegating encoder with `{id}` prefixes and
  Argon2id, BCrypt, PBKDF2, SCrypt, SHA-256, MD5, LDAP SHA and no-op encoders,
  each with asynchronous variants.
- **JWT/JOSE** — `JwtEncoder`/`JwtDecoder`, `JweEncoder`/`JweDecoder`, claim
  validation with clock skew, JWK/JWKS lookup, a closed algorithm set and the
  high-level `JwtTokenProvider`.
- **OAuth2/OIDC** — `OAuth2ResourceServer` bearer verification, opaque-token
  introspection, the OAuth2 client pieces, and Google, Apple and GitHub provider
  verifiers.
- **ACL** — `Acl`, `AclService`, `AclAdminService`, `AclPermissionEvaluator`,
  entries, SIDs, permissions and object identities.
- **Extended authentication mechanisms** — CAS, SAML 2.0, LDAP, X.509 and JAAS
  providers.
- **Session tracking** — `SessionRegistry` and `SessionInformation` track
  sessions per principal for concurrency control.

## Installation

`jetleaf_security` depends on `jetleaf_core` for the pod container, annotations
and shared language types.

```yaml
dependencies:
  jetleaf_core: ^2.1.0
  jetleaf_security: ^1.0.3

dev_dependencies:
  jetleaf_tools: ^1.3.0
```

```sh
dart pub get
```

Import the barrels you need, or the aggregate
`package:jetleaf_security/jetleaf_security.dart`:

```dart
import 'package:jetleaf_security/annotation.dart';     // @EnableMethodSecurity, @PreAuthorize, @Secured
import 'package:jetleaf_security/authentication.dart'; // managers, providers, tokens, events
import 'package:jetleaf_security/authorization.dart';  // authorization managers, expressions, ACL, method security
import 'package:jetleaf_security/config.dart';         // auto-configuration and pod overrides
import 'package:jetleaf_security/core.dart';           // context, user details, exceptions
import 'package:jetleaf_security/crypto.dart';         // password encoders
import 'package:jetleaf_security/jwt.dart';            // JWT/JWE/JWK API
import 'package:jetleaf_security/oauth2.dart';         // OAuth2/OIDC support
```

## Quick Start

A complete application declares the security pods it needs, injects them into a
service, and starts the container.

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
@EnableMethodSecurity(securedEnabled: true, jsr250Enabled: true)
final class SecurityConfiguration {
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
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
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

@Service()
final class LoginService {
  LoginService({required AuthenticationManager authenticationManager})
      : _authenticationManager = authenticationManager;

  final AuthenticationManager _authenticationManager;

  Future<Authentication> login(String username, String password) =>
      _authenticationManager.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: username,
          credentials: password,
        ),
      );
}

@Configuration()
@JetleafApplicationStarter()
final class SecurityApplication {
  const SecurityApplication();
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(const SecurityApplication(), args);
  if (context != null) await context.close();
}
```

`SecurityAutoConfiguration` installs overridable defaults for the trust
resolver, password encoder, role hierarchy, event publisher and ACL pods.
Declare a pod of the same type to replace a default; the
`SecurityPodOverridePostProcessor` reads `PodOverride` entries and removes a
default when the application provides the same contract.
`MethodSecurityAutoConfiguration` registers the method interceptors, and
`MethodSecurityEnablementPostProcessor` enables them only when
`@EnableMethodSecurity` is present.

## Core Concepts

### Authentication managers and providers

`ProviderManager` iterates its `AuthenticationProvider`s in order and returns the
first trusted result. A provider answers `supports(Authentication)` and
`authenticate(Authentication)`; returning `null` means "not mine, try the next".
The manager throws when no provider can verify the token, and publishes a
success or failure event without changing the outcome.

### User details

`UserDetailsService` maps a username to `UserDetails`; `SecurityUser` is the
ready-made implementation with account-state flags. `InMemoryUserDetailsManager`
serves a fixed list; implement `UserDetailsService` to load from a database.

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

### Security context

`SecurityContextHolder` binds a mutable `SecurityContext` to the current zone.
Outside a bound zone, `obtainContext()` returns a read-only empty context and
`updateContext` throws `IllegalStateException`.

```dart
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

void main() {
  SecurityContextHolder.runWithContext(() {
    final token = UsernamePasswordAuthenticationToken.authenticated(
      principal: 'alice',
      authorities: {SimpleGrantedAuthority('ROLE_USER')},
    );
    SecurityContextHolder.updateContext(SecurityContext(token));

    final auth = SecurityContextHolder.obtainContext().authentication;
    if (auth == null || !auth.isAuthenticated()) {
      throw InsufficientAuthenticationException();
    }
    print('Welcome, ${auth.obtainName()}');
  });
}
```

### Authorization managers

Every rule is an `AuthorizationManager<T>` that turns a lazy authentication
supplier and a context into an `AuthorizationDecision`.

```dart
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

void main() {
  final authentication = UsernamePasswordAuthenticationToken.authenticated(
    principal: 'alice',
    authorities: {SimpleGrantedAuthority('ROLE_ADMIN')},
  );

  final manager = AuthorityAuthorizationManager<Object?>.hasRole('ADMIN');
  final decision = manager.check(() => authentication, null);

  print(decision.isGranted()); // true
}
```

Compose managers with `AuthorizationManagers.anyOf` and
`AuthorizationManagers.allOf`, or combine authorities with `RoleHierarchy`.

### Expression engine

```dart
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

void main() {
  final authentication = UsernamePasswordAuthenticationToken.authenticated(
    principal: 'alice',
    authorities: {SimpleGrantedAuthority('ROLE_ADMIN')},
  );

  const parser = SecurityExpressionParser();
  final context = SecurityExpressionContext(authentication: authentication);

  print(parser.evaluate("hasRole('ADMIN')", context)); // true
  print(parser.evaluate("hasAuthority('ROLE_USER')", context)); // false
}
```

The grammar supports `hasRole`, `hasAnyRole`, `hasAuthority`, `hasPermission`,
`isAuthenticated`, `#methodParameter`, `principal.*`, `authentication.*`,
`returnObject.*`, `in`, `matches`, `between`, the ternary operator, `@pod`
references, `T(Type)` references and selection/projection on collections.

### Method security

```dart
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/annotation.dart';

@Configuration()
@EnableMethodSecurity(securedEnabled: true, jsr250Enabled: true)
final class MethodSecurityConfiguration {}

@Service()
class ReportService {
  @PreAuthorize("hasRole('ADMIN') or #owner == authentication.name")
  List<String> reportsFor(String owner) => ['report for $owner'];

  @Secured(['ROLE_AUDITOR'])
  List<String> auditTrail() => [];

  @RolesAllowed(['ADMIN'])
  List<String> adminSummary() => [];
}
```

`@PreAuthorize` and `@PostAuthorize` are controlled by `prePostEnabled`, which
is on by default. `@Secured` and `@RolesAllowed` need `securedEnabled: true` and
`jsr250Enabled: true`. `@PreFilter`/`@PostFilter` need both `filterEnabled` and
`prePostEnabled` (both on by default), and `@AuthorizeReturnObject` needs
`authorizeReturnObjectEnabled` (on by default).

### Password encoding

```dart
import 'package:jetleaf_security/crypto.dart';

Future<void> main() async {
  final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();

  final hash = await encoder.encodeAsync('correct horse battery staple');
  print(await encoder.matchesAsync('correct horse battery staple', hash)); // true

  if (encoder.upgradeEncoding(hash)) {
    final upgraded = await encoder.encodeAsync('correct horse battery staple');
    // Persist the new hash.
  }
}
```

Hashes carry their algorithm id (for example `{argon2id}`), so stored passwords
can be migrated gradually. Argon2id, BCrypt, PBKDF2 and SCrypt run their
derivation in an isolate for the async variants; the cheaper encoders delegate to
their synchronous form.

### JWT and JOSE

```dart
import 'package:jetleaf_security/jwt.dart';

Future<void> main() async {
  final provider = JwtTokenProvider.hmac(
    secret: 'a-long-random-signing-secret',
    issuer: 'https://auth.example.com',
    audience: 'orders-api',
  );

  final accessToken = provider.generateAccessToken(
    subject: 'alice',
    roles: ['ADMIN'],
  );
  final refreshToken = provider.generateRefreshToken(subject: 'alice');

  final claims = await provider.verifyToken(accessToken);
  print(claims.obtainSubject()); // alice
  print(provider.extractAuthorities(claims).map((a) => a.obtainAuthority()));
  print(refreshToken.isNotEmpty);
}
```

For lower-level work, `DartJwtEncoder` and `DartJwtDecoder` sign and verify compact
tokens, `DartJweEncoder`/`DartJweDecoder` handle encryption, `JwtValidator` holds
the claim policy, and `JwkSetSource` implementations resolve keys by `kid`.
`JwtTokenProvider` implements `AuthenticationProvider`, so it can be added to a
`ProviderManager` directly.

### OAuth2 and OIDC

```dart
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
final class OAuth2Configuration {
  @Pod()
  OAuth2ResourceServer resourceServer() => OAuth2ResourceServer.withJwkSetUri(
        Uri.parse('https://issuer.example.com/jwks'),
        expectedIssuer: 'https://issuer.example.com',
        expectedAudience: 'orders-api',
      );
}
```

`OpaqueTokenIntrospector` handles opaque tokens through introspection, the
OAuth2 client types cover the authorization-code flow, and
`GoogleOAuth2Provider`, `AppleOAuth2Provider` and `GitHubOAuth2Provider` verify
provider identity tokens.

### ACL

```dart
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

void main() {
  final aclService = InMemoryAclService();
  const identity = SimpleObjectIdentity(type: 'report', identifier: 7);

  aclService.createAcl(identity, const PrincipalSid('alice'));
  aclService.insertEntry(
    identity,
    AclEntry.grant(
      sid: const AuthoritySid('ROLE_USER'),
      permission: const BasicPermission('read'),
    ),
  );

  final evaluator = AclPermissionEvaluator(aclService: aclService);
  final authentication = UsernamePasswordAuthenticationToken.authenticated(
    principal: 'alice',
    authorities: {SimpleGrantedAuthority('ROLE_USER')},
  );

  print(evaluator.hasPermission(authentication, identity, 'read')); // true
}
```

`AclService` exposes read/write operations, `AclAdminService` adds grant/revoke
intent, and `AclPermissionEvaluator` bridges ACLs into the expression
language's `hasPermission`.

### Extended authentication mechanisms

Each family is a self-contained provider exported from
`package:jetleaf_security/authentication.dart`:

| Mechanism | Main types |
|:---|:---|
| CAS | `CasAuthenticationProvider`, `CasServiceTicketAuthenticationToken`, `CasTicketValidator`, `CasResponseParser`, `CasAssertion` |
| SAML 2.0 | `Saml2AuthenticationProvider`, `Saml2Assertion`, `Saml2AssertionValidator`, `Saml2RelyingPartyRegistration`, `Saml2ReplayCache` |
| LDAP | `LdapAuthenticationProvider`, `LdapConnection`, `LdapFilter`, the BER codec, `LdapException` |
| X.509 | `X509AuthenticationProvider`, `X509AuthenticationToken`, `X509Certificate`, `X509CertificateDecoder`, `X509AuthorityMapper`, `X509DistinguishedName`, `X509RevocationChecker` |
| JAAS | `JaasAuthenticationProvider`, `JaasLoginModule` |

Add a provider to a `ProviderManager` like any other provider; the manager's
ordered list decides which one handles a token.

## Caveats and Limitations

- **Method security needs generated proxies.** Secured classes must be
  non-`final`, carry a stereotype (`@Service`, `@Component`, `@Configuration`,
  `@Pod`, …) and be built with `jl build` (or `jl proxy`). Otherwise interception
  does not happen and the annotations are inert. `final`, `sealed` and
  `mixin class` targets cannot be proxied.
- **`hasRole` adds a prefix.** `hasRole('ADMIN')` checks `ROLE_ADMIN`; use
  `hasAuthority('ADMIN')` for an exact string.
- **JWT validation is strict.** A mismatch in issuer, audience, expiry or clock
  skew fails verification; align `JwtValidator` with the issuer. A token is never
  accepted only because its signature is valid.
- **Opaque tokens need an introspector.** The opaque-token path only works when
  an `OpaqueTokenIntrospector` is supplied.
- **Unbound context is read-only.** `SecurityContextHolder.obtainContext()`
  outside `runWithContext` cannot be mutated.

## Testing

```sh
dart analyze
dart test
```

The suite covers password-hash vectors and encoder families, JWT/JWS edge
cases, JWK handling, expression evaluation, ACL decisions and method-security
interception. The example under `example/` is a non-web application that
exercises the container, the authentication pipeline, JWT, the expression engine,
ACLs and the session registry.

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
