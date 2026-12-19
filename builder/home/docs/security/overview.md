---
title: Security overview
description: "The architecture of Jetleaf Security: authentication and authorization, filter chains, providers, the security context, method interception, password storage and token verification."
---

# Security overview

Jetleaf Security is the subsystem that decides who is making a request and what they are allowed to do. It is a package, `jetleaf_security`, and it plugs into the same application context as the rest of the framework.

It answers two different questions, at two different layers:

- **Authentication:** who is this? A provider checks a credential and produces an authenticated principal.
- **Authorization:** may they do this? A rule checks the principal's authorities against a URL or a method call.

Getting that separation right is the difference between a 401 (not authenticated) and a 403 (authenticated, not allowed).

## Core concepts

| Concept | Meaning |
| --- | --- |
| Principal | The identity being authenticated, usually a user name or a token subject. |
| Credential | The evidence: a password, a bearer token, a certificate. |
| Authority | A granted permission string, such as `ROLE_ADMIN` or `REPORT_READ`. |
| `Authentication` | The result of authentication: principal, credentials, authorities, and whether it is authenticated. |
| `AuthenticationManager` | The entry point that delegates an authentication attempt to providers. |
| `AuthenticationProvider` | A component that supports particular token types and performs the check. |
| `SecurityContext` | Holds the current `Authentication` for the request. |
| `SecurityContextHolder` | The ambient access point for the current context. |
| `SecurityFilterChain` | A pod that matches requests and applies authentication, session, CSRF and authorization rules. |
| `UserDetailsService` | Loads a stored user by user name. |
| `PasswordEncoder` | Hashes and verifies passwords. |

## Architecture

The subsystem has two enforcement points.

**The web filter chain.** `SecurityFilterChain` pods are built with `HttpSecurity` and collected into `FilterChainProxy`. Each chain declares a `securityMatcher` and an `order` (both optional; the defaults are any request and `0`), and the first matching chain handles the request. If no chain matches, the request passes through unsecured. Inside a chain, authentication filters populate the security context, authorization rules decide whether the request may proceed, and entry points and access-denied handlers shape the 401 and 403 responses.

**Method interception.** `@EnableMethodSecurity` activates generated proxies around annotated service methods. `@PreAuthorize`, `@PostAuthorize`, `@Secured` and `@RolesAllowed` are evaluated when the method is invoked, after the web layer has already produced a principal.

Between them sits the context: `SecurityContextHolder` holds the current authentication in a `Zone`, so both layers see the same identity across `await` boundaries.

## A request, in order

1. The request enters the filter chain proxy.
2. The first chain whose matcher accepts it applies its filters.
3. Authentication filters read credentials and call the `AuthenticationManager`.
4. A supporting provider validates them and returns an `Authentication`.
5. The security context is populated and stored according to the session policy.
6. URL authorization rules from `authorizeHttpRequests` are evaluated.
7. The handler runs. Method interceptors may check again before a service call.
8. The context is cleared when the request ends.

If step 4 fails, the entry point writes a `401`. When step 6 denies an anonymous or remember-me caller, that is also a `401` through the entry point; an authenticated caller gets a `403` from the access-denied handler. Method-security denials (step 7) go through `SecurityExceptionResolver` with the same 401/403 split.

## Enabling it

```dart title="lib/app.dart"
import 'package:jetleaf_security/annotation.dart';

@EnableWebSecurity()
@EnableMethodSecurity()
@JetleafApplicationStarter()
class App {}
```

`@EnableWebSecurity()` marks the application as web-security enabled (`debug: true` requests verbose filter-chain diagnostics). The filter-chain infrastructure itself comes from security auto-configuration. `@EnableMethodSecurity()` activates method annotations, with `prePostEnabled: true` by default and `securedEnabled` / `jsr250Enabled` available for the other styles.

You still write the chain:

```dart title="lib/security_config.dart"
@Pod()
SecurityFilterChain apiChain(AuthenticationManager manager) =>
    (HttpSecurity()
          ..securityMatcher(PathPatternMatcher('/api/**'))
          ..order(0)
          ..authenticationManager(manager)
          ..authorizeHttpRequests(
            (auth) => auth
                .requestMatchers(['/api/public/**']).permitAll()
                .anyRequest().authenticated(),
          ))
        .build();
```

The DSL covers CSRF, CORS, headers, session management, role hierarchy, authentication manager, filters, exception handling and authorization rules. The terminals include `permitAll`, `denyAll`, `authenticated`, `hasRole`, `hasAnyRole`, `hasAuthority`, `hasAnyAuthority` and `access` for a custom expression.

## Authentication

`ProviderManager` delegates to a list of providers. `DaoAuthenticationProvider` checks a user name and password against a `UserDetailsService` and a `PasswordEncoder`. `JwtTokenProvider.hmac` is both a token source and an `AuthenticationProvider`, so a bearer-token request can be authenticated by the same manager.

Providers declare which authentication tokens they support. The manager tries each supporting provider in turn and keeps the first non-null result; a provider can decline with `null` or fail with an exception, and the next one is tried.

Read [Authentication](./authentication.md) for providers, custom authentication, user loading and events.

## Passwords

Never store plaintext. `PasswordEncoderFactories.createDelegatingPasswordEncoder()` produces `{id}`-prefixed hashes so algorithms can be upgraded over time. It supports Argon2id, BCrypt and PBKDF2, with synchronous and asynchronous variants.

Read [Passwords](./passwords.md) for the API and upgrade path.

## Sessions, CSRF and CORS

Session management is per chain: `stateless`, `never`, `ifRequired` or `always`.

- A bearer-token API is usually `stateless` with CSRF disabled.
- A browser app with cookie authentication needs a session policy that allows the session, CSRF enabled, and CORS configured for the client origin.

CORS is disabled until configured. CSRF protection, by contrast, is enabled by default on every chain, so token-only APIs usually disable it explicitly. Enabling either without configuring it is not protection.

Read [Authorization](./authorization.md) for chains, URL rules, protection filters, sessions, custom filters and entry points.

## Tokens

For JWT, `JwtTokenProvider` creates access and refresh tokens, extracts authorities from claims, and verifies tokens through its validator. For third-party identity, the OAuth2 resource server path validates JWK sets or a configured key, and provider-specific verifiers handle Google, Apple and GitHub flows.

Read [JWT](./jwt.md) and [OAuth2 and OIDC](./oauth2-oidc.md).

## AOT and generated proxies

Method security, transactional, caching and retry interception all depend on generated proxies. A class must be proxyable, and `jl build` must run after annotations change. A `@PreAuthorize` that appears to be ignored is usually a missing proxy or a stale build, not a bad expression. See [AOT compilation](../core-concepts/aot.md) and [proxy generation](/guides/guide/proxy-generation).

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Every request is 401 | No provider supports the token, or the token is invalid | Check the manager and the token source |
| A valid user gets 403 | The authority does not match the rule | `hasRole('ADMIN')` expects `ROLE_ADMIN`; use `hasAuthority` for an exact string |
| Login is blocked | The protected chain matches first | Give the public chain a lower `order` |
| `@PreAuthorize` is ignored | No proxy, or a stale build | Make the class proxyable and rebuild |
| 403 on a token API | CSRF is enabled | Disable CSRF or send the token |
| Browser CORS error | CORS is not configured | Configure allowed origins |
| Current user is null | Stateless policy with session-based login | Use bearer tokens or allow the session |
