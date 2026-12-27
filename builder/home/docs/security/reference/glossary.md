---
title: Security glossary
description: Short definitions of the security terms used across this section.
---

# Security glossary

This page is a lookup for the security vocabulary used across this section. It
covers the protocol and browser terms first, then the names that are specific to
Jetleaf Security. Each definition is short on purpose; the page that explains a
term in full is linked where one exists.

## A-M

**Access denied.** The outcome when a caller is authenticated but the policy
does not grant the action. It is a `403 Forbidden`, written by an
`AccessDeniedHandler`. For an anonymous or remember-me caller the same exception
is treated as an authentication failure and becomes a `401` challenge instead.

**ACL (access control list).** A per-object record of who may do what to one
domain object. In Jetleaf, an ACL is attached to an object identity, not to a
URL, and carries entries that map a SID and a permission to a grant or a deny.
See [Domain-object ACLs](../jetleaf-security/acl.md).

**Anonymous.** A first-class principal installed when no authentication exists.
`AnonymousAuthenticationFilter` creates an `AnonymousAuthenticationToken` with
the principal `anonymousUser` and the authority `ROLE_ANONYMOUS`. The trust
resolver treats it as not authenticated, so protected rules still fail closed.

**Audience.** The `aud` claim: the recipient or recipients a token was issued
for. A resource server accepts only the audiences it expects, because a token
minted for another service is otherwise valid everywhere.

**Authentication.** The process of verifying a claim of identity. It answers
"who is this?" and produces an `Authentication` carrying a principal,
credentials, authorities and an `isAuthenticated` flag. It does not answer what
the caller may do.

**Authority.** A granted permission string on a principal, such as `ROLE_ADMIN`
or `REPORT_READ`. An authority can come from a role, an OAuth2 scope, a group
membership or a direct grant; not every authority is a role.

**Authorization.** The process of deciding what an authenticated caller may do.
It evaluates a policy over the principal, the action, the resource and any extra
context, and returns allow or deny. It answers "may they do this?" after
authentication has answered "who are they?".

**Claim.** A name and value statement inside a token payload, such as `sub`,
`iss`, `aud`, `exp`, `nbf` or `iat`. A verifier trusts a claim only after it has
checked the signature and the claim's own rules.

**Clock skew.** The tolerance for clock differences between the party that issued
a token and the party that verifies it. Jetleaf shares one `clockSkew` across the
`exp`, `nbf` and `iat` comparisons; the default is 30 seconds.

**CORS (cross-origin resource sharing).** The browser mechanism by which one
origin opts in to letting a page from another origin read its responses. It
relaxes the same-origin policy deliberately. Jetleaf's CORS support is off until
you configure it.

**Credential.** The evidence behind an identity claim: a password, a bearer
token, a certificate, a one-time code. A provider checks it before it produces
an authenticated principal.

**CSRF (cross-site request forgery).** An attack that makes a browser send a
state-changing request with credentials it attaches automatically, such as
cookies. Defenses bind the request to something the attacker cannot read, such
as a synchronizer token. Jetleaf enables CSRF protection by default.

**Defense in depth.** Layering independent controls so that one failure does not
by itself grant access: a firewall, authentication, URL rules, method rules and
object checks each cover a different mistake.

**Entry point.** An `AuthenticationEntryPoint`: the component that starts
authentication by writing the `401` challenge, including `WWW-Authenticate`.
Jetleaf's default is `BearerAuthenticationEntryPoint` with the realm `Jetleaf`.

**Fail closed.** When a security decision cannot be made, the result is deny.
An unmatched route is denied, a failed token check is treated as no token, and
an exception in a security filter ends the request instead of continuing to the
handler. The [security fundamentals](../concepts/security-fundamentals.md) page
explains the reasoning.

**Firewall.** `SecurityRequestFirewall`, the path validation that runs before
chain matching. It rejects ambiguous request targets, such as a raw backslash, a
semicolon, a double slash, a control character or a `.`/`..` segment, with `400
Bad Request`. It neither authenticates nor authorizes. See
[The request firewall](../jetleaf-web-security/request-firewall.md).

**Hash.** A one-way digest of input. Password storage uses a deliberately slow,
salted hash, not encryption, because a password never needs to be recovered, only
verified by hashing the candidate again.

**IDOR (insecure direct object reference).** A flaw where a caller reaches an
object belonging to someone else by changing an identifier in a request. It is
prevented by a fine-grained object check, not by a route rule.

**Introspection.** The OAuth2 process (RFC 7662) in which a resource server asks
the authorization server whether a token is active and what it allows. It suits
opaque tokens and cases that must see a revocation immediately.

**Issuer.** The `iss` claim: the authority that created a token. A verifier
compares it with an expected issuer when one is configured, so a token from a
different authority is not accepted.

**JWE (JSON Web Encryption).** A JOSE structure whose payload is encrypted, so it
provides confidentiality as well as integrity. A compact JWE has five parts, not
the three of a signed token.

**JWK (JSON Web Key).** A JSON representation of a cryptographic key: its type,
parameters and, for a public key, the public part.

**JWKS (JSON Web Key Set).** A document served by an issuer that holds several
JWKs. A verifier fetches it and selects a key by the `kid` in the token header.

**JWS (JSON Web Signature).** A JOSE structure that signs a payload. A compact
JWS is the familiar three-part token. It proves who issued the bytes and that
they were not changed, but it does not hide them.

**MFA (multi-factor authentication).** Authentication with two or more
independent factor shapes, such as knowledge plus possession. Two passwords are
not two factors; they are two instances of the same one.

## N-Z

**Nonce.** A one-time value that binds a request to a response. In OIDC it is
sent with the authorization request and checked inside the ID token. In content
security policy it is a fresh value that allows one inline script for one
response.

**OIDC (OpenID Connect).** An identity layer on top of OAuth2 that adds an ID
token and a user-info endpoint, so a client learns who the user is, not only what
access was delegated. OAuth2 alone answers an authorization question.

**Pepper.** A secret value mixed into password hashing and kept outside the
database. It raises the cost of offline cracking after a database leak, at the
price of key management and rotation.

**PKCE (Proof Key for Code Exchange).** The OAuth2 extension (RFC 7636) that
binds an authorization code to the client that asked for it. The client sends a
hashed `code_challenge` and later the original `code_verifier`, so a stolen code
is useless. Jetleaf offers `S256` only.

**Principal.** The identity being authenticated: usually a user name or a token
subject. It is one part of an `Authentication`, alongside credentials and
authorities.

**Remember-me.** A mechanism that restores an identity from a cookie issued at an
earlier login when the request carries no authentication. It runs after the
interactive filters and before anonymous authentication, so a real login always
wins. Rules should treat a remembered caller as not fully authenticated.

**Role.** A responsibility or job function in the domain model, such as `ADMIN`
or `SUPPORT`. It is usually expressed as an authority with a prefix, so
`hasRole('ADMIN')` matches `ROLE_ADMIN`.

**Salt.** A random value, unique per password, stored beside the digest and fed
into the hash. It defeats precomputed tables and makes identical passwords hash
differently. It is not secret.

**Scope.** A string that limits what an OAuth2 client or token may do, such as
`orders:read`. Jetleaf maps `scope` (or `scp`) to `SCOPE_<value>` authorities.

**Session.** A server-side record that a client refers to with an opaque
identifier, usually a cookie. Deleting the record ends the session. In Jetleaf the
session policy is per chain: `stateless`, `never`, `ifRequired` or `always`.

**SID (security identity).** The value an ACL entry applies to. `PrincipalSid`
names one person or service, and `AuthoritySid` names everyone holding an
authority. A `SidResolver` derives the set a caller presents.

**SSRF (server-side request forgery).** A flaw where an attacker makes the server
issue requests to destinations it should not reach. It is controlled by
allowlisting outbound targets, not by trusting the URL the caller supplied.

**Token.** A value that carries identity or authority across a request. An opaque
token is looked up or introspected; a self-describing signed token, such as a JWT,
is verified from its own bytes and claims.

**XSS (cross-site scripting).** A flaw where attacker-supplied script runs
inside your page. It bypasses CSRF tokens because the script reads them as the
page does. It is mitigated by output encoding and a content security policy, not
by authorization alone.

## Jetleaf-specific terms

**AOT.** Ahead-of-time compilation: Dart is compiled to a native executable, so
metadata is generated at build time instead of read reflectively at runtime.
Generated proxies and registries depend on it.

**Context.** The `ApplicationContext`, the runtime that owns the container,
environment, events and lifecycle. In security code it is also the
`SecurityContext` that holds the current `Authentication`, so read the word from
its surroundings.

**DaoAuthenticationProvider.** The `AuthenticationProvider` for a user name and
password. It loads a user through a `UserDetailsService`, checks the account's
status, calls `PasswordEncoder.matches`, and returns an authenticated token with
`credentials: null`. By default it reports an unknown user as
`BadCredentialsException`, not `UsernameNotFoundException`.

**FilterChainProxy.** The single web `Filter` that governs the security chains.
It validates the raw request target with `SecurityRequestFirewall`, selects the
first matching `SecurityFilterChain` by ascending order, records it in
`PROXY_ATTRIBUTE` and runs it. When no chain matches it writes `403 Forbidden`.
It also clears the security context when the request ends. Its own order is
`SecurityFilterOrders.CHAIN_PROXY`. See
[The security filter chain](../jetleaf-web-security/filter-chain.md).

**HttpSecurity.** The fluent builder for a `SecurityFilterChain`. It implements
`SecurityBuilder<SecurityFilterChain>` and holds a `SecurityFilterChainBuilder`,
a `SharedObjects` bag and a list of
`SecurityConfigurer<SecurityFilterChainBuilder>` instances. Each DSL method returns the same mutable instance, and `build()`
returns an immutable snapshot. See
[The HttpSecurity DSL](../jetleaf-web-security/http-security-dsl.md).

**ObjectPostProcessor.** A hook that receives every security object the chain
builder constructs immediately after construction, once per build. It may return
the same object, a decorator or another implementation of the same contract. The
default `ObjectPostProcessorImpl<Object>` returns every object unchanged.

**Pod.** An object managed by the Jetleaf container. Jetleaf never calls it a
"bean". A `SecurityFilterChain` is normally published as a `@Pod()` method on a
`@Configuration` class.

**ProviderDao.** Not a type in the current security source. The provider layer is
a set of `AuthenticationProvider` implementations driven by `ProviderManager`;
`DaoAuthenticationProvider` is the one that checks a user store and a password
encoder.

**Proxy.** The generated wrapper that applies method advice around a call. Method
security, transactions, caching and retry all depend on it. A class must be
proxyable, and `jl build` must run after its annotations change, or the advice
silently does not apply.

**SecurityConfigurer.** One unit of chain configuration:
`SecurityConfigurer<O>` with `obtainOrder()` (default `0`), `init(SharedObjects)`
(nothing by default) and `configure(O)` (required). `HttpSecurity` registers
fifteen built-in configurers, and a custom one uses the same contract.

**SecurityContextHolder.** The ambient access point for the current
`SecurityContext`. It stores the context under a private `Symbol` in the current
`Zone`, so identity follows asynchronous work across `await` boundaries instead
of a thread. `obtainContext()`, `hasContext()`, `runWithContext()`,
`updateContext()`, `clearContext()` and `createEmptyContext()` are static. See
[Security context and SecurityContextHolder](../jetleaf-security/security-context.md).

**SecurityFilterChain.** An ordered, unmodifiable list of `SecurityFilter`
instances guarded by a `RequestMatcher`, plus a selection order. The first chain
whose matcher accepts a request handles it. You build one with `HttpSecurity` or
register it directly.

**SharedObjects.** A type-keyed bag of collaborators that every configurer can
read. Lookup is by contract, and a value stored under a subtype is still found.
`put`, `get`, `require`, `contains` and `obtainEntries` are its members, and a
shared value can outrank one set through the DSL.
