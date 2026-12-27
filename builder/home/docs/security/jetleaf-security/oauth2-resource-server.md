---
title: OAuth2 resource server
description: Verify bearer JWTs from an external issuer, map scopes to authorities, and introspect opaque tokens.
---

# OAuth2 resource server

A resource server is the part of your application that accepts access tokens
issued somewhere else. `OAuth2ResourceServer` verifies a bearer JWT, turns its
claims into a principal with authorities, and hands the result to the rest of
the security pipeline. It never signs or issues tokens; the authorization server
does that.

This page is for developers who protect an API with tokens minted by an external
identity provider, and for anyone who needs to know exactly what is checked
before a request is trusted.

## The role

`OAuth2ResourceServer` is an `AuthenticationProvider`. It supports only
`JwtAuthenticationToken` requests, verifies the compact JWT, extracts
authorities, and returns an authenticated token. A request it does not
recognize is declined with `null` so another provider can handle it.

A JWT is not trusted because it parses. The header and payload are base64url
JSON that any client can write, so a successful decode proves nothing. Trust
comes from two separate steps:

1. The signature verifies against a key you chose.
2. The claims describe a token meant for you: the issuer you expect, the
   audience you serve, and a time window that includes now.

`OAuth2ResourceServer` delegates both steps to a `JwtDecoder`. The decoder
enforces the algorithm allowlist, key filtering, signature check, and claim
policy before any authority is produced.

The provider plugs into a `ProviderManager` like any other authentication
provider, so a service can depend on the `AuthenticationManager` contract:

```dart title="lib/bearer_authentication.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class BearerAuthentication {
  BearerAuthentication(this._manager);

  final AuthenticationManager _manager;

  Future<Authentication> authenticate(String bearerToken) {
    return _manager.authenticate(
      JwtAuthenticationToken.unauthenticated(bearerToken),
    );
  }
}
```

The manager returns the authenticated token or throws an
`AuthenticationException`. See
[Managers and providers](./managers-and-providers.md) for how a
`ProviderManager` selects a provider.

## Constructing a server

You build a server either from a JWKS URI or from a decoder you configured
yourself. Both forms produce an `OAuth2ResourceServer` holding a `JwtDecoder`
and a scope prefix. Register it as a pod so the rest of the application can
inject it.

### withJwkSetUri

`OAuth2ResourceServer.withJwkSetUri` is the shortest correct setup for an
external issuer. It builds a `RemoteJwkSetSource` for the JWKS document, a
`DartJwtDecoder` whose allowlist is the asymmetric algorithm families, and a
`JwtValidator` that enforces issuer, audience, and expiry. The asymmetric
allowlist means a public JWKS document can never be used as an HMAC secret.

The factory defaults `requireIssuer` and `requireAudience` to `true`, so a token
missing `iss` or `aud` is rejected even when you pass no expected value. Pass
the expected issuer and audience whenever you know them.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
class ResourceServerConfig {
  @Pod()
  OAuth2ResourceServer resourceServer() {
    return OAuth2ResourceServer.withJwkSetUri(
      Uri.parse('https://issuer.example.com/.well-known/jwks.json'),
      expectedIssuer: 'https://issuer.example.com',
      expectedAudience: 'orders-api',
      cacheTtl: const Duration(minutes: 15),
    );
  }

  @Pod()
  AuthenticationManager authenticationManager(
    OAuth2ResourceServer resourceServer,
  ) {
    return ProviderManager([resourceServer]);
  }
}
```

### jwtDecoder

The constructor takes any `JwtDecoder`, so use it when the factory's choices do
not fit: a pinned key, a custom key source, a different clock skew, or extra
claim policy. The `jwtDecoder` field is public, but injecting a decoder pod is
usually clearer than reading it back.

`DartJwtDecoder.withJwkSet` accepts a `JwkSetSource` and an optional
`OAuth2TokenValidator`. `RemoteJwkSetSource` implements `JwkSetSource`, so the
two compose directly. The `withJwkSetUri` factory builds its own validator;
when you construct a decoder yourself, the validator you pass is the whole
policy, so set every option you rely on.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
class ResourceServerConfig {
  @Pod()
  JwtDecoder jwtDecoder() {
    return DartJwtDecoder.withJwkSet(
      RemoteJwkSetSource(
        Uri.parse('https://issuer.example.com/.well-known/jwks.json'),
        cacheTtl: const Duration(minutes: 15),
      ),
      validator: JwtValidator(
        expectedIssuer: 'https://issuer.example.com',
        expectedAudience: 'orders-api',
        clockSkew: const Duration(seconds: 30),
      ),
    );
  }

  @Pod()
  OAuth2ResourceServer resourceServer(JwtDecoder jwtDecoder) {
    return OAuth2ResourceServer(jwtDecoder: jwtDecoder);
  }
}
```

Key fetching and filtering are covered in
[Keys, JWK and JWKS](./keys-and-jwk.md); the validator chain is covered in
[Claims and validation](./claims-and-validation.md).

## Authenticating a bearer token

`authenticateBearer(token, details:)` is the direct entry point. It rejects an
empty token with `BadCredentialsException`, decodes and validates the token, maps
authorities, and returns an authenticated `JwtAuthenticationToken`. The
principal is the claims map, so `principal.<claim>` paths resolve in
authorization expressions, and `obtainName()` returns the `sub` claim.

`authenticate(authentication)` adapts this to the `AuthenticationProvider`
contract. It returns `null` for anything that is not a `JwtAuthenticationToken`
and for a token with no credentials, then delegates to `authenticateBearer`.
A supported token that fails verification throws rather than returning `null`,
so a failure is never confused with "not applicable".

```dart title="lib/orders_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class OrdersService {
  OrdersService(this._resourceServer);

  final OAuth2ResourceServer _resourceServer;

  Future<String> callerOf(String bearerToken) async {
    final authentication = await _resourceServer.authenticateBearer(
      bearerToken,
      details: 'GET /orders',
    );
    return authentication.obtainName();
  }
}
```

The returned token is authenticated: `isAuthenticated()` is `true`, and
`updateAuthenticated(true)` is still rejected because trust is only granted by
the authenticated factory.

## Authority mapping

`extractAuthorities(claims)` reads `scope`, `scp`, and `roles` from verified
claims. Run it only on claims that passed validation; it performs no
verification itself.

### scope and scp

`scope` is preferred over `scp`, but an empty or unusable `scope` does not
shadow a populated `scp`. The first claim that yields at least one value wins.

Each claim may be a whitespace-separated string or a list of strings. A string
is split on whitespace; list entries that are not strings are ignored. An empty
string, an empty list, or a list with no string entries counts as absent.

| Claim value | Result |
| --- | --- |
| `'read write'` | `read`, `write` |
| `['read', 'write']` | `read`, `write` |
| `['read', 1, null]` | `read` |
| `''` with `scp: ['admin']` | `admin` from `scp` |
| `'read'` with `scp: ['admin']` | `read` only |

### roles

`roles` must be a list. Every entry is added verbatim, with no prefix, through
`toString()`. A `roles` value that is not a list is ignored. This matches the
introspection path, which reads the same claim.

### The scope prefix

Every scope becomes `scopeAuthorityPrefix + scope`. The prefix defaults to
`SCOPE_` and can be set on the constructor, on `withJwkSetUri`, or per call to
`OAuth2TokenIntrospection.authorities`.

A scope is not an application role. `SCOPE_orders.read` says what the token was
allowed to do at the authorization server; it does not say what your application
should let the caller do. Map scopes to your own permissions explicitly, and
keep role checks separate from scope checks.

:::caution
Do not treat the presence of a scope as proof of a role. Decide which scopes
imply which application permissions in one place, and test that mapping.
:::

```dart title="lib/order_authorization.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Component()
class OrderAuthorization {
  bool canRead(Authentication authentication) {
    final granted = authentication
        .obtainAuthorities()
        .map((authority) => authority.obtainAuthority());
    return granted.contains('SCOPE_orders.read') ||
        granted.contains('ROLE_ADMIN');
  }
}
```

To use a different prefix, set it where the server is built:

```dart title="lib/security_config.dart"
@Pod()
OAuth2ResourceServer resourceServer(JwtDecoder jwtDecoder) {
  return OAuth2ResourceServer(
    jwtDecoder: jwtDecoder,
    scopeAuthorityPrefix: 'PERM_',
  );
}
```

## Opaque tokens

An opaque token carries no readable claims. You cannot verify it locally, so
every decision depends on an answer from the authorization server, obtained
through RFC 7662 token introspection.

### OpaqueTokenIntrospector

`OpaqueTokenIntrospector` is the contract:

```dart
Future<OAuth2TokenIntrospection> introspect(String token);
```

An implementation must never treat a transport failure or a malformed reply as
an active token, and must not log the raw token because it is a credential. An
empty token is rejected with `BadCredentialsException`; a failed or malformed
response is reported as `OAuth2AuthorizationException`.

### DefaultOpaqueTokenIntrospector

`DefaultOpaqueTokenIntrospector` is the HTTP implementation. It sends a
form-encoded `POST` with `token` and `Accept: application/json` to
`introspectionUri`. When `clientSecret` is non-empty it authenticates with HTTP
Basic; otherwise it sends `client_id` in the body. A non-2xx status or an
unreadable body becomes an `OAuth2AuthorizationException`. An inactive token is
returned as `active == false`, not thrown, because the caller decides how to
report it.

`DefaultOpaqueTokenIntrospector.fromRegistration(registration)` derives the
endpoint and credentials from an `OAuth2ClientRegistration`. It throws
`IllegalArgumentException` when the provider has no introspection endpoint.

### OAuth2TokenIntrospection

`OAuth2TokenIntrospection` is the parsed answer. `active` is the only reliable
verdict: an inactive response may omit every other member, so check `active`
before reading them. The registered members are typed (`scopes`, `clientId`,
`username`, `subject`, `audience`, `issuer`, `tokenType`, `expiresAt`,
`issuedAt`, `notBefore`, `tokenId`) and the full `claims` map keeps vendor
extensions.

`OAuth2TokenIntrospection.fromJson` defaults `active` to `false` when it is
absent or not a boolean. It accepts `scope` as a string or list, `aud` as a
string or list, and time claims as numbers or numeric strings. Wrongly typed
optional members are treated as absent instead of throwing.

`isExpired({now, clockSkew})` reports expiry from `exp`. A token without
`expiresAt` is never reported expired, so `active` remains the primary check.
`authorities({scopeAuthorityPrefix})` maps `scopes` and the `roles` claim exactly
like the resource server.

### The authentication provider and token

`OpaqueTokenAuthenticationProvider` turns an introspection answer into an
`Authentication`. It supports only `OpaqueTokenAuthenticationToken`, so a JWT
request still reaches the JWT provider and vice versa. It rejects an inactive
answer and an expired answer with `BadCredentialsException`, then returns
`OpaqueTokenAuthenticationToken.authenticated` with authorities from
`introspection.authorities`.

`OpaqueTokenAuthenticationToken` has an unauthenticated form carrying only the
raw token and an authenticated form carrying the introspection as principal and
its authorities. `obtainName()` resolves the subject, then the username, then
the client id, then `'opaque'`. As with the JWT token, `updateAuthenticated` is
revoke-only.

```dart title="lib/opaque_token_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
class OpaqueTokenConfig {
  @Pod()
  OpaqueTokenIntrospector introspector() {
    return DefaultOpaqueTokenIntrospector(
      introspectionUri:
          Uri.parse('https://issuer.example.com/oauth2/introspect'),
      clientId: 'orders-api',
      clientSecret: 'change-me',
    );
  }

  @Pod()
  OpaqueTokenAuthenticationProvider opaqueTokenProvider(
    OpaqueTokenIntrospector introspector,
  ) {
    return OpaqueTokenAuthenticationProvider(introspector: introspector);
  }
}
```

A service can use the introspector directly when it needs the parsed answer
rather than an `Authentication`:

```dart title="lib/opaque_token_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class OpaqueTokenService {
  OpaqueTokenService(this._introspector);

  final OpaqueTokenIntrospector _introspector;

  Future<bool> isUsable(String token) async {
    final introspection = await _introspector.introspect(token);
    return introspection.active && !introspection.isExpired();
  }
}
```

:::warning
Introspection is a network dependency. `DefaultOpaqueTokenIntrospector` makes a
request on every call, so cache answers yourself if volume matters: key by
token, keep an entry no longer than the token's `exp` and no longer than the
server considers it active, and never cache a failure as active. When the
endpoint is unreachable, fail closed.
:::

## Validation rules

A decoder returns claims only after the signature and the claim policy both
pass. The rules below describe the defaults you get from
`OAuth2ResourceServer.withJwkSetUri` and `JwtValidator`.

- **Algorithm allowlist.** The untrusted `alg` header can only narrow an
  allowlist you set. `withJwkSetUri` uses the asymmetric families, so an `oct`
  key in a public document is never used for an asymmetric token. HMAC is only
  available when you build a decoder around a secret key deliberately.
- **Issuer.** When `expectedIssuer` is set, `iss` must match exactly. With
  `requireIssuer`, a token without `iss` is rejected even when no expected value
  is configured.
- **Audience.** A token must carry at least one expected audience when
  `expectedAudiences` is non-empty. With `requireAudience`, a token without
  `aud` is rejected. `aud` may be a string or a list.
- **Expiry.** `exp` is required unless `requireExpiration` is `false`. `nbf` and
  `iat` are also checked. One `clockSkew` (30 seconds by default) applies to all
  three comparisons, so keep it to seconds, not minutes.
- **Custom policy.** `customValidator` runs last with the validated claims and
  rejects the token when it returns `false`.
- **Key freshness.** `RemoteJwkSetSource` reuses a fetched document for
  `cacheTtl` (15 minutes by default, shortened by `Cache-Control: max-age`). It
  coalesces concurrent refreshes, applies an unknown-`kid` cooldown (30 seconds),
  times out a fetch after 10 seconds, and backs off 30 seconds after a failure.
  Stale keys are served only within `maxStaleness`, four times `cacheTtl` by
  default.
- **Opaque tokens.** Only `active == true` starts the check; expiry is applied
  after it. There is no local signature to verify.

A custom predicate keeps application policy in the validator rather than in
every caller:

```dart title="lib/security_config.dart"
@Pod()
JwtDecoder jwtDecoder() {
  return DartJwtDecoder.withJwkSet(
    RemoteJwkSetSource(
      Uri.parse('https://issuer.example.com/.well-known/jwks.json'),
    ),
    validator: JwtValidator(
      expectedIssuer: 'https://issuer.example.com',
      expectedAudiences: ['orders-api', 'billing-api'],
      requireIssuer: true,
      requireAudience: true,
      customValidator: (claims) => claims.getClaim<String>('tenant') == 'acme',
    ),
  );
}
```

## Failure table

| Symptom | Cause | Fix |
| --- | --- | --- |
| `BadCredentialsException: Bearer token must not be empty` | The credential had no token | Reject the request before calling the server |
| `AuthenticationException: Invalid JWT issuer` | `iss` does not match `expectedIssuer` | Align the configured issuer with the token issuer |
| `AuthenticationException: JWT token has no issuer` | `iss` absent while `requireIssuer` is true | Require an issuer only when the issuer sets one |
| `AuthenticationException: Invalid JWT audience` | `aud` contains none of the expected audiences | Include this API in the token audience |
| `AuthenticationException: JWT token has no audience` | `aud` absent while `requireAudience` is true | Ask the issuer for an audience-scoped token |
| `AuthenticationException: JWT token has expired` | `exp` is in the past | Refresh the token |
| `AuthenticationException: JWT token is missing the exp claim` | `requireExpiration` is true and `exp` is absent | Issue `exp`, or disable the check deliberately |
| `BadCredentialsException: No suitable JWK found` | Unknown `kid`, or the key was filtered by `use`/`kty`/algorithm | Check the JWKS document and the algorithm allowlist |
| `BadCredentialsException: JWKS cache is stale and refresh is backing off` | The JWKS endpoint is failing and cached keys are too old | Restore the endpoint; stale keys are only served within `maxStaleness` |
| `OAuth2AuthorizationException: network_error` | The introspection endpoint was unreachable | Retry or fail closed; never treat it as active |
| `BadCredentialsException: Opaque token is not active` | The server answered `active: false` | Reject the token |
| `BadCredentialsException: Opaque token has expired` | The introspection `exp` has passed | Reject the token |
| `IllegalArgumentException: ... has no introspection endpoint` | `fromRegistration` was given a provider without one | Configure an introspection endpoint |

Related reading: [OAuth2 and OIDC](../concepts/oauth2-and-oidc.md) for the
background concepts, [OAuth2 and OIDC](../oauth2-oidc.md) for the client side,
[JWT](../jwt.md) for token issuing and verification, and
[Exceptions](./exceptions.md) for the failure hierarchy.
