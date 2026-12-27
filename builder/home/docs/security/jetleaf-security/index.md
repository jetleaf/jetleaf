---
title: The jetleaf_security package
description: What the generic security package owns, how its barrels are layered, and how to read this group.
---

# The jetleaf_security package

`jetleaf_security` is the generic security engine for Jetleaf. It defines what
an identity is, how the current identity is carried, how credentials are
checked, how access decisions are made, and how tokens and passwords are
encoded, without assuming that a request arrives over HTTP. This page maps the
package and the pages that document it. It is for you when you add security to a
Jetleaf application, or when you need to know which page covers which part.

## What the package owns

The package owns the engine-level model:

| Area | What it provides |
| --- | --- |
| Identity | `Authentication`, `GrantedAuthority`, `UserDetails`, `SecurityUser` |
| Context | `SecurityContext` and the zone-bound `SecurityContextHolder` |
| Authentication | Tokens, providers, managers, events, session registry, external mechanisms |
| Authorization | `AuthorizationManager`, decisions, expressions, method interception, ACLs |
| Tokens | JWT/JOSE codecs, keys and JWKS, OAuth2/OIDC resource server and client pieces |
| Cryptography | Password encoders and the delegating, `{id}`-prefixed scheme |
| Cross-cutting | The exception hierarchy and the auto-configuration classes |

Authentication and authorization are both engine-level here. A provider checks
an `Authentication` token and returns a trusted one; a manager turns an identity
and an object into an `AuthorizationDecision`. Neither step needs a request
object. What a decision means for an HTTP response, such as a `401` or a `403`,
is decided by the web layer, which lives in `jetleaf_web_security`
([below](#relationship-to-jetleaf_web_security)).

The package does not own the filter chain, request matching, CSRF, CORS,
security headers, rate limiting, form login, logout, HTTP session context
repositories, entry points or denial handlers. Those are HTTP enforcement
concerns. The split is deliberate: this package can secure a CLI, a worker or a
test as well as a web request.

The general vocabulary behind the package, independent of any one type, is in
[Security fundamentals](../concepts/security-fundamentals.md) and
[Credentials and factors](../concepts/credentials-and-factors.md). The
[threat model](../concepts/threat-model.md) explains what the engine can and
cannot defend against.

## Barrels and what each exports

The public API is the set of barrels at the root of `lib/`. Files under
`lib/src/` are implementation: import a barrel, never a `src` path. The
`jetleaf_security.dart` barrel re-exports every other barrel, so an application
can use one import, but a library that needs one slice should import only that
slice.

| Barrel | Use it for |
| --- | --- |
| `core.dart` | Identity, context, user details and exceptions |
| `authentication.dart` | Credential checking, managers, providers, events, external mechanisms |
| `authorization.dart` | Decisions, expressions, ACLs and method interception |
| `annotation.dart` | Declarative guards and method-security enablement |
| `crypto.dart` | Password hashing |
| `jwt.dart` | JWS/JWE, keys, claims and the JWT service |
| `oauth2.dart` | Resource server, client engine and provider verifiers |
| `config.dart` | Auto-configuration classes |

The following block is a map, not a file to paste. Import only the barrels a
library needs: two barrels that export the same name make that name ambiguous.

```dart title="lib/security_imports.dart"
// Identity, context, user details and exceptions.
import 'package:jetleaf_security/core.dart';

// Credential checking: managers, providers, tokens and events.
import 'package:jetleaf_security/authentication.dart';

// Decisions, expressions, ACLs and method interception.
import 'package:jetleaf_security/authorization.dart';

// @PreAuthorize, @PostAuthorize, @Secured, @RolesAllowed, @EnableMethodSecurity.
import 'package:jetleaf_security/annotation.dart';

// Password encoders.
import 'package:jetleaf_security/crypto.dart';

// JWS/JWE codecs, keys, claims and JwtTokenProvider.
import 'package:jetleaf_security/jwt.dart';

// Resource server, client engine and provider verifiers.
import 'package:jetleaf_security/oauth2.dart';

// Auto-configuration classes.
import 'package:jetleaf_security/config.dart';
```

### core

`core.dart` is the identity and context foundation. It exports the
`Authentication` contract, `GrantedAuthority` and `SimpleGrantedAuthority`,
`SecurityContext` and `SecurityContextHolder`, `UserDetails`, `SecurityUser`,
`UserDetailsService` and `InMemoryUserDetailsManager`, the
`AuthenticationTrustResolver`, and the exception hierarchy. If you only read the
current principal or throw a typed security failure, this is the barrel you
need. See [Authentication, tokens and trust](./authentication-model.md),
[Security context and SecurityContextHolder](./security-context.md),
[Users, authorities and user services](./users-and-authorities.md), and
[Security exceptions](./exceptions.md).

### authentication

`authentication.dart` is the credential-checking pipeline. It exports token
types such as `UsernamePasswordAuthenticationToken` and
`AnonymousAuthenticationToken`; `AuthenticationProvider`,
`DaoAuthenticationProvider`, `AuthenticationManager` and `ProviderManager`;
authentication events; remember-me tokens and repositories; `SessionRegistry`;
and the external mechanism families for CAS, JAAS, LDAP, SAML 2.0 and X.509. See
[Authentication managers and providers](./managers-and-providers.md),
[Authentication events and auditing](./authentication-events.md),
[Custom authentication](./custom-authentication.md), [CAS and SAML 2.0](./cas-saml.md),
and [Certificate, directory and JAAS authentication](./x509-ldap-jaas.md).

### authorization

`authorization.dart` is the decision layer. It exports `AuthorizationManager`
and `AuthorizationDecision`, the combinators in `AuthorizationManagers`,
principal-based managers, `RoleHierarchy`, the expression engine
(`SecurityExpressionParser`, `SecurityExpressionContext`,
`SecurityExpressionHandler`), the ACL family, and the method-security managers
and interceptors. See
[Authorization managers and decisions](./authorization-managers.md),
[The security expression language](./expression-language.md),
[Domain-object ACLs](./acl.md), and
[How method security is intercepted](./method-security-interception.md).

### annotation

`annotation.dart` holds the declarative switches and guards:
`@EnableMethodSecurity`, `@PreAuthorize`, `@PostAuthorize`, `@Secured` and
`@RolesAllowed`. `@EnableWebSecurity` is not here; it belongs to
`jetleaf_web_security`. See
[Method security annotations](./method-security-annotations.md).

### crypto

`crypto.dart` holds `PasswordEncoder`, `PasswordEncoderFactories`,
`DelegatingPasswordEncoder`, and the encoders: Argon2id, BCrypt, PBKDF2,
SCrypt, SHA-256, MD5, LDAP SHA and NoOp. The delegating encoder reads the
`{id}` prefix of a stored hash, so hashes can move to a stronger algorithm
without resetting passwords. See [Password encoding](./password-encoding.md) and
[Password storage](../concepts/password-storage.md).

### jwt

`jwt.dart` is the JOSE toolkit: `JwtClaimsSet` and `JwtAuthenticationToken`;
key material in `JwtKey`, `JwtSecretKey`, `JwtRsaKey` and `JwtEcKey`; the
`JwsAlgorithms` and `JweAlgorithms` identifiers; `Jwk` and the
`JwkSetSource` implementations; the `JwtEncoder`/`JwtDecoder` and
`JweEncoder`/`JweDecoder` pairs; `JwtValidator`; and the high-level
`JwtTokenProvider`. See [JWT and JOSE in jetleaf_security](./jose-overview.md),
[Encoding and verifying JWTs](./encoding-and-decoding.md),
[Claims and validation](./claims-and-validation.md), [Keys, JWK and JWKS](./keys-and-jwk.md),
and [JwtTokenProvider](./token-provider.md). The background is in
[JWT and JOSE](../concepts/jwt-and-jose.md).

### oauth2

`oauth2.dart` covers OAuth2 and OpenID Connect: the principals `OAuth2User`,
`OidcIdToken` and `OAuth2AuthenticationToken`; the resource server
`OAuth2ResourceServer`, opaque-token introspection and its authentication
provider; the client engine (registrations, authorization requests with PKCE,
token responses, revocation and ID-token validation); and the Apple, Google and
GitHub provider verifiers. See [OAuth2 resource server](./oauth2-resource-server.md),
[OAuth2 client engine](./oauth2-client-engine.md), and
[Provider verifiers: Google, Apple, GitHub](./oauth2-provider-verifiers.md). The
background is in [OAuth2 and OIDC](../concepts/oauth2-and-oidc.md).

## The layered architecture

The barrels group into four layers. Each layer builds on the one before it.

### Identity

An `Authentication` answers who is calling. It carries a principal, the
credentials that were presented, the granted authorities, optional request
details, and a trust flag. Trust is constructed, not assigned: the authenticated
factory constructors grant it, and `updateAuthenticated` can only revoke it. A
`GrantedAuthority` is one permission string, such as `ROLE_ADMIN` or
`REPORT_READ`. `SecurityUser` is the `UserDetails` implementation for a stored
account. See [Authentication, tokens and trust](./authentication-model.md) and
[Users, authorities and user services](./users-and-authorities.md).

### Context

`SecurityContext` is a small mutable carrier for exactly one `Authentication`.
`SecurityContextHolder` binds it to the current asynchronous execution with a
forked `Zone`, not a thread-local, so concurrent requests on one isolate never
share identity. Outside a bound scope, `obtainContext()` returns a read-only
empty context and `updateContext` throws. See
[Security context and SecurityContextHolder](./security-context.md) and
[Sessions, cookies, and tokens](../concepts/sessions-cookies-and-tokens.md).

### Tokens

Tokens are how identity arrives. `UsernamePasswordAuthenticationToken` carries
a username and password, `JwtAuthenticationToken` carries a bearer JWT,
`OAuth2AuthenticationToken` carries an OAuth2 principal, and the X.509, CAS,
LDAP, SAML and JAAS families carry their own credentials. A provider verifies a
token and returns a trusted one; a manager tries providers in order.
`JwtTokenProvider` is both a token source and an `AuthenticationProvider`, so
the same object can issue a token and authenticate a request that presents it.
See [Authentication managers and providers](./managers-and-providers.md),
[JwtTokenProvider](./token-provider.md), and
[OAuth2 resource server](./oauth2-resource-server.md).

### Authorization

An `AuthorizationManager` turns the current identity and the thing being
accessed into an `AuthorizationDecision`: grant, deny or abstain. The same
contract serves URL rules and method guards, and the expression language is
shared by both. Method checks run in generated proxies, so an annotated method
must be proxyable and `jl build` must have run. ACLs add per-object decisions.
See [Authorization managers and decisions](./authorization-managers.md),
[The security expression language](./expression-language.md), and
[How method security is intercepted](./method-security-interception.md). The
access-control vocabulary is in
[Access control models](../concepts/access-control-models.md).

The following application ties the layers together. It issues an access token,
verifies it, builds an authenticated token from the verified claims, and binds
that identity to a zone before reading it back.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class SecurityConfig {
  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: 'a-long-random-signing-secret-change-me',
        issuer: 'https://auth.example.com',
        audience: 'orders-api',
      );
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';

import 'package:my_app/security_config.dart';

@JetleafApplicationStarter()
class TokenApplication implements CommandLineRunner {
  TokenApplication(this._tokens);

  final JwtTokenProvider _tokens;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final token = _tokens.generateAccessToken(
      subject: 'alice',
      roles: ['USER'],
    );
    final claims = await _tokens.verifyToken(token);

    final authentication = JwtAuthenticationToken.authenticated(
      claims: claims,
      principal: claims.obtainSubject(),
      token: token,
      authorities: _tokens.extractAuthorities(claims),
    );

    await SecurityContextHolder.runWithContext(() async {
      SecurityContextHolder.updateContext(SecurityContext(authentication));
      final current = SecurityContextHolder.obtainContext().authentication;
      print('bound ${current?.obtainName()}');
    });
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    TokenApplication(),
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

The `@Pod` method publishes the provider, the container injects it into the
starter's constructor, and `runWithContext` is the only way to make the context
mutable. The printed line is `bound alice`.

## Pods and auto-configuration

`SecurityAutoConfiguration` registers the generic defaults. Every default is
guarded by `@ConditionalOnMissingPod`, so a pod of the same type in your
application replaces it.

| Default pod | Type | What it supplies |
| --- | --- | --- |
| `jetleaf.security.authenticationTrustResolver` | `AuthenticationTrustResolver` | Classifies anonymous, remembered and fully authenticated tokens |
| `jetleaf.security.passwordEncoder` | `PasswordEncoder` | A `DelegatingPasswordEncoder` with `{id}` prefixes |
| `jetleaf.security.roleHierarchy` | `RoleHierarchy` | One hierarchy shared by request and method checks |
| `jetleaf.security.authenticationEventPublisher` | `AuthenticationEventPublisher` | Forwards authentication outcomes to the event bus |
| `jetleaf.security.aclRepository` | `AclRepository` | In-memory ACL storage |
| `jetleaf.security.aclService` | `AclService` | ACL read and write operations |
| `jetleaf.security.aclCache` | `AclCache` | A no-op cache until you install a real one |
| `jetleaf.security.aclAuditor` | `AclAuditor` | A no-op auditor, so auditing is opt-in |
| `jetleaf.security.podOverridePostProcessor` | `SecurityPodOverridePostProcessor` | Removes a framework default that your pod replaces |

`MethodSecurityAutoConfiguration` registers the metadata source, the expression
handler, the permission evaluator and the method interceptors. Method security
is active only when `@EnableMethodSecurity` applies to the entry application or
to a registered pod definition type, directly or through a meta-annotation.

One detail matters when you override a default. The generated AOT registry
writes every factory method eagerly, so `@ConditionalOnMissingPod` alone can
leave both the default and your definition present. `SecurityPodOverridePostProcessor`
compares definition types and drops only the framework default. Rebuild with
`jl build` after adding pods so the registry and the condition stay in sync.

The web security defaults, including the filter chain, its proxy, the context
repository, the entry point and the denial handler, are registered by
`WebSecurityAutoConfiguration` in the other package. See
[Web security auto-configuration](../jetleaf-web-security/auto-configuration.md).

## Relationship to jetleaf_web_security

The two packages divide one job. `jetleaf_security` decides who a caller is and
what they may do. `jetleaf_web_security` takes those decisions and enforces them
on HTTP requests, using `jetleaf_web` for the request and response model.

| Concern | `jetleaf_security` | `jetleaf_web_security` |
| --- | --- | --- |
| Identity, context, user details, exceptions | Owns | Consumes |
| Authentication providers and managers | Owns | Adds HTTP-bound filters and credential converters |
| Authorization managers and expressions | Owns | Adds the request context, URL DSL, entry points and denial handlers |
| Security context value | Owns | Binds one per request and persists it through session repositories |
| Filter chain, CSRF, CORS, headers, rate limiting | Not present | Owns |
| Form login, HTTP Basic, logout, remember-me filter | Not present | Owns |
| JWT, OAuth2 and password hashing | Owns | Configures them inside chains |

```mermaid
flowchart TD
  app["Your Jetleaf application"] --> web["jetleaf_web_security"]
  web --> engine["jetleaf_security"]
  web --> http["jetleaf_web"]
  engine --> core["jetleaf_core"]
  http --> core
```

*HTTP enforcement depends on the generic engine; both packages build on
`jetleaf_core`.*

In practice, an authentication filter in the web package reads a header,
delegates to the `AuthenticationManager` from this package, and stores the
result in `SecurityContextHolder`. The authorization filter then asks an
`AuthorizationManager` from this package for a decision and writes the response.
For the web side, read
[The security filter chain](../jetleaf-web-security/filter-chain.md) and
[The HttpSecurity DSL](../jetleaf-web-security/http-security-dsl.md). The
browser-specific concepts are in
[Browser security](../concepts/browser-security.md),
[Transport security](../concepts/transport-security.md) and
[Abuse prevention](../concepts/abuse-prevention.md).

## Installation and version alignment

```yaml title="pubspec.yaml"
environment:
  sdk: ^3.9.0

dependencies:
  jetleaf: ^2.1.2
  jetleaf_core: ^2.1.0
  jetleaf_security: ^1.0.3
  # Add these when the application enforces security over HTTP:
  # jetleaf_web: ^2.1.2
  # jetleaf_web_security: ^1.0.0

dev_dependencies:
  jetleaf_tools: ^1.1.3
```

```sh
dart pub get
```

Keep the framework packages on compatible versions:

| Package | Version | Why it is there |
| --- | --- | --- |
| `jetleaf_security` | `^1.0.3` | This package |
| `jetleaf_core` | `^2.1.0` | Required by this package |
| `jetleaf` | `^2.1.2` | Annotations and `JetleafApplication` |
| `jetleaf_web_security` | `^1.0.0` | Optional HTTP enforcement |
| `jetleaf_web` | `^2.1.2` | Pulled in by `jetleaf_web_security` |
| `jetleaf_tools` | `^1.1.3` | Dev dependency for `jl build` and `jl dev` |

`jetleaf_security` requires Dart `^3.9.0`. Method security and pod discovery depend
on generated code, so run `jl build` (or use `jl dev`) after changing
annotations or adding pods. Without the generated registrar, pods may not be
found at runtime. See
[Installation](../../getting-started/installation.md) and
[AOT compilation](../../core-concepts/aot.md).

## Reading order

The pages in this group follow the barrels: identity and authentication first,
then authorization and method security, then tokens and OAuth2, then passwords.

**Identity, context and authentication**

| Page | What it covers |
| --- | --- |
| [Authentication, tokens and trust](./authentication-model.md) | The `Authentication` contract, shipped token types, and the trust resolver |
| [Users, authorities and user services](./users-and-authorities.md) | `UserDetails`, `SecurityUser`, in-memory users, status checks and loading from a database |
| [Security context and SecurityContextHolder](./security-context.md) | Zone-local context storage and how to bind one |
| [Authentication managers and providers](./managers-and-providers.md) | `ProviderManager`, `DaoAuthenticationProvider` and failure handling |
| [Custom authentication](./custom-authentication.md) | Designing a token and a provider for a credential Jetleaf does not ship |
| [Authentication events and auditing](./authentication-events.md) | Publishing and listening to authentication outcomes |
| [Security exceptions](./exceptions.md) | The exception hierarchy and which failure maps to which response |
| [CAS and SAML 2.0](./cas-saml.md) | Validating a CAS ticket and consuming a SAML assertion |
| [Certificate, directory and JAAS authentication](./x509-ldap-jaas.md) | X.509, LDAP and JAAS providers and their limits |

**Authorization and method security**

| Page | What it covers |
| --- | --- |
| [Authorization managers and decisions](./authorization-managers.md) | The manager contract, the tri-state decision and composition |
| [The security expression language](./expression-language.md) | Roots, functions, operators and extension points |
| [Domain-object ACLs](./acl.md) | Object identities, SIDs, permissions, entries, cache and audit |
| [Method security annotations](./method-security-annotations.md) | Every guard, what it reads, and its enablement flag |
| [How method security is intercepted](./method-security-interception.md) | Metadata discovery, before/after interceptors, argument binding and proxy rules |

**Tokens and OAuth2**

| Page | What it covers |
| --- | --- |
| [JWT and JOSE in jetleaf_security](./jose-overview.md) | The JWS/JWE families, algorithms, primitives and unsupported cases |
| [Encoding and verifying JWTs](./encoding-and-decoding.md) | `JwtEncoder`, `JwtDecoder`, algorithm pinning and JWE |
| [Claims and validation](./claims-and-validation.md) | `JwtClaimsSet` accessors, validator order, OAuth2 validator chain and clock skew |
| [Keys, JWK and JWKS](./keys-and-jwk.md) | Key types, JWK parsing and filtering, local and remote key sets |
| [JwtTokenProvider](./token-provider.md) | Issuing, verifying, extracting authorities, and use as an `AuthenticationProvider` |
| [OAuth2 resource server](./oauth2-resource-server.md) | Verifying bearer JWTs, mapping scopes, introspecting opaque tokens |
| [OAuth2 client engine](./oauth2-client-engine.md) | Registration, PKCE, token exchange, ID-token validation and revocation |
| [Provider verifiers: Google, Apple, GitHub](./oauth2-provider-verifiers.md) | What each verifier checks and which principal it returns |

**Passwords**

| Page | What it covers |
| --- | --- |
| [Password encoding](./password-encoding.md) | The encoder contract, the delegating scheme, every algorithm and the upgrade path |

If you are new to the group, read
[Authentication, tokens and trust](./authentication-model.md),
[Security context and SecurityContextHolder](./security-context.md),
[JwtTokenProvider](./token-provider.md) and
[Authorization managers and decisions](./authorization-managers.md) first. For
the whole Security section, start at [Security overview](../overview.md); for
the vocabulary shared by every page, see
[Security fundamentals](../concepts/security-fundamentals.md).
