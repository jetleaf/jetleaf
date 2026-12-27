---
title: Authentication, tokens and trust
description: The Authentication contract, the shipped token types, and how the trust resolver classifies them.
---

# Authentication, tokens and trust

An `Authentication` is the object that answers who is calling. It carries the
principal, the credential that was presented, the authorities the principal may
use, request details, and a trust flag. Authentication providers read an
unverified token, check it, and return a trusted one.

This page covers the `Authentication` contract, the token classes that ship with
`jetleaf_security`, the authority types, and the resolver that decides whether a
token is anonymous, remembered, or fully authenticated. It is for application code
that reads a token and for anyone writing a provider or a filter. Where the token
lives in the security context is covered in
[Security context and SecurityContextHolder](./security-context.md); the wider
credential model is in
[Credentials and factors](../concepts/credentials-and-factors.md).

## The Authentication contract

`Authentication` is an interface in
`package:jetleaf_security/core.dart`. It has no fields, only accessors, so a
token can be a record-like class, a subclass with extra protocol data, or an
implementation of your own.

| Member | Returns | Meaning |
| --- | --- | --- |
| `obtainPrincipal()` | `Object?` | The identity being authenticated, such as a username, a `UserDetails`, or a claims map. |
| `obtainCredentials()` | `Object?` | The proof presented with the request, such as a password or bearer token. |
| `obtainAuthorities()` | `Set<GrantedAuthority>` | The authorities granted to the principal; never `null`. |
| `obtainDetails()` | `Object?` | Request-scoped context, such as an address or session id. |
| `obtainName()` | `String` | A display name; a default method on the interface. |
| `isAuthenticated()` | `bool` | Whether the token was produced by a trusted construction path. |
| `updateAuthenticated(bool)` | `void` | Revokes trust; it cannot grant it. |
| `eraseCredentials()` | `void` | Drops the secret after verification. |

### principal

The principal is the identity itself, not its name. A username/password provider
usually stores the loaded `UserDetails` there, while a JWT provider stores the
subject or the claims map. Code that needs a stable human-readable string calls
`obtainName()` instead of assuming the principal is a string.

### credentials

Credentials are whatever proved the principal: a password, a compact JWT, an
access token, a service ticket, a certificate encoding. They are mutable on most
tokens because `eraseCredentials()` clears them after the provider is done.
Treat the value as a secret: pass it to a verifier, never log it.

### authorities

Authorities are the permissions attached to the token. The set is non-null and
callers must not mutate it. Authenticated constructors copy the caller's set into
an unmodifiable one, so a token can be shared across request zones. A token that
was never verified usually has an empty set, except for the anonymous token,
which carries `ROLE_ANONYMOUS` by default.

### details

Details hold context that is not identity: the remote address, a session id, or a
certificate chain summary. Providers may copy details from the request token to
the result. Nothing in the contract requires them, and most tokens return `null`
unless you pass a value.

### name

`obtainName()` is the only member with a default body:
`String obtainName() => obtainPrincipal()?.toString() ?? '';`.

Tokens override it when the principal's `toString()` is not the name a user
should see. `UsernamePasswordAuthenticationToken` prefers
`UserDetails.obtainUsername()`, `JwtAuthenticationToken` prefers the `sub` claim,
and `OAuth2AuthenticationToken` returns the provider user's name.

The following service reads every part of the contract and prints the credential
as a presence flag rather than its value:

```dart title="lib/caller_inspector.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class CallerInspector {
  const CallerInspector();

  String describe(Authentication authentication) {
    final authorities = authentication
        .obtainAuthorities()
        .map((authority) => authority.obtainAuthority())
        .toList()
      ..sort();

    return 'name=${authentication.obtainName()} '
        'principal=${authentication.obtainPrincipal()} '
        'credentials='
        '${authentication.obtainCredentials() == null ? 'none' : 'present'} '
        'details=${authentication.obtainDetails() ?? 'none'} '
        'authorities=$authorities';
  }
}
```

## isAuthenticated is revoke-only

Trust is granted when a token is constructed, never afterwards. The flag is read
with `isAuthenticated()` and changed with `updateAuthenticated(bool)`. That
method accepts only `false`:

- `updateAuthenticated(false)` sets the flag to `false`, permanently.
- `updateAuthenticated(true)` throws an `IllegalArgumentException` from
  `checkAuthenticationRevocation`, the shared guard every token calls.

The guard is what makes the rule uniform across token types. Even a token that is
already trusted cannot be re-granted through the method; the call throws rather
than returning silently. A provider that needs a trusted token constructs a new
one with an authenticated constructor.

```dart title="lib/token_revoker.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class TokenRevoker {
  const TokenRevoker();

  /// Revokes trust. Passing `true` throws an IllegalArgumentException.
  void revoke(Authentication authentication) {
    authentication.updateAuthenticated(false);
  }

  bool isTrusted(Authentication authentication) =>
      authentication.isAuthenticated();
}
```

:::caution
`isAuthenticated()` is not an authorization decision. The anonymous token
returns `true`, and a remembered token returns `true` as well. Ask
`AuthenticationTrustResolver` when the question is whether the caller is fully
authenticated.
:::

## eraseCredentials

`eraseCredentials()` is the hook for dropping a secret once verification has
finished. The interface's default implementation does nothing, so tokens that
carry no secret can ignore it.

| Token | What `eraseCredentials()` clears |
| --- | --- |
| `UsernamePasswordAuthenticationToken` | The password. |
| `JwtAuthenticationToken` | The raw compact JWT; claims remain. |
| `OAuth2AuthenticationToken` | The access token; the user and ID token remain. |
| `OpaqueTokenAuthenticationToken` | The raw token; introspection remains. |
| `X509AuthenticationToken` | The encoded certificate; the certificate object remains. |
| `CasServiceTicketAuthenticationToken` | The ticket. |
| `LdapAuthenticationToken` | The password. |
| `Saml2AuthenticationToken` | The raw SAML response. |
| `AnonymousAuthenticationToken`, `RememberMeAuthenticationToken` | Nothing; they hold no erasable secret. |

Call it after the provider has produced the authenticated result and before the
token is stored in the security context for application code:

```dart title="lib/login_completion.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class LoginCompletion {
  const LoginCompletion();

  void complete(Authentication authentication) {
    // Keep the identity and authorities, drop the secret.
    authentication.eraseCredentials();
  }

  bool stillHasSecret(Authentication authentication) =>
      authentication.obtainCredentials() != null;
}
```

## The shipped tokens

Every token class on this page is exported by `jetleaf_security`. The web
security package supplies request-bound pieces such as `RememberMeServices` and
the anonymous filter, but the token types themselves live in the security
package, so import them from `package:jetleaf_security/authentication.dart`,
`package:jetleaf_security/jwt.dart`, or `package:jetleaf_security/oauth2.dart`.

| Token | Barrel | Trusted construction | Credential |
| --- | --- | --- | --- |
| `UsernamePasswordAuthenticationToken` | `authentication.dart` | `.authenticated(...)` | Password |
| `AnonymousAuthenticationToken` | `authentication.dart` | Primary constructor (always trusted) | Empty string |
| `RememberMeAuthenticationToken` | `authentication.dart` | `.authenticated(...)` | None |
| `JwtAuthenticationToken` | `jwt.dart` | `.authenticated(...)` | Compact JWT |
| `OAuth2AuthenticationToken` | `oauth2.dart` | Primary constructor (`isAuthenticated` defaults to `true`) | Access or ID token |
| `OpaqueTokenAuthenticationToken` | `oauth2.dart` | `.authenticated(...)` | Raw opaque token |
| `X509AuthenticationToken` | `authentication.dart` | `.authenticated(...)` | Certificate encoding |
| `CasServiceTicketAuthenticationToken` | `authentication.dart` | `.authenticated(...)` | Service ticket |
| `LdapAuthenticationToken` | `authentication.dart` | `.authenticated(...)` | Password |
| `Saml2AuthenticationToken` | `authentication.dart` | `.authenticated(...)` | Raw SAML response |

### UsernamePasswordAuthenticationToken

The token for a username and password form or a Dao provider result.
`.unauthenticated({principal, credentials, details})` keeps the raw password and
an empty authority set. `.authenticated({principal, credentials, authorities,
details})` copies the authorities into an unmodifiable set and sets the flag;
omit `credentials` to avoid retaining the password.

```dart title="lib/password_login.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class PasswordLogin {
  const PasswordLogin();

  UsernamePasswordAuthenticationToken attempt({
    required String username,
    required String password,
  }) =>
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: username,
        credentials: password,
      );

  UsernamePasswordAuthenticationToken grant(UserDetails user) =>
      UsernamePasswordAuthenticationToken.authenticated(
        principal: user,
        authorities: user.obtainAuthorities(),
      );
}
```

### AnonymousAuthenticationToken

The placeholder identity for a request that presented no credentials. Its
defaults are the principal `'anonymousUser'` and the authority `ROLE_ANONYMOUS`,
and the authority set is always unmodifiable. It is authenticated from
construction: the anonymous state is an established state, not a verified
identity.

The constructor also hashes a `key` into `keyHash`. `AnonymousAuthenticationProvider`
compares that hash with its own key and throws `BadCredentialsException` on a
mismatch, so a token built outside the filter cannot borrow trust by claiming
elevated authorities.

```dart title="lib/anonymous_identity.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class AnonymousIdentity {
  const AnonymousIdentity();

  AnonymousAuthenticationToken create() => AnonymousAuthenticationToken(
        principal: 'guest',
        authorities: {const SimpleGrantedAuthority('ROLE_GUEST')},
        key: 'public-site',
      );
}
```

### RememberMeAuthenticationToken

The token produced from a remember-me cookie rather than an interactive login.
It implements the `RememberMeAuthentication` marker, which is how the trust
resolver recognizes it without matching an exact runtime type.
`.authenticated({key, principal, authorities, details})` is the only constructor.
`key` identifies the remember-me configuration, and a provider must reject a
token issued under a different one. `obtainCredentials()` is always `null`,
because a cookie is not a password.

```dart title="lib/remembered_login.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class RememberedLogin {
  const RememberedLogin();

  RememberMeAuthenticationToken remembered(UserDetails user) =>
      RememberMeAuthenticationToken.authenticated(
        key: 'remember-me',
        principal: user,
        authorities: user.obtainAuthorities(),
      );
}
```

### JwtAuthenticationToken

The bearer JWT token, exported by `package:jetleaf_security/jwt.dart`.
`.unauthenticated(tokenString, {details})` holds the compact string and no
claims. `.authenticated({claims, principal, token, authorities, details})`
requires a verified `JwtClaimsSet`. `eraseCredentials()` clears only the raw
string, so claims and authorities remain available to authorization.

```dart title="lib/jwt_login.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class JwtLogin {
  const JwtLogin();

  JwtAuthenticationToken bearer(String compact) =>
      JwtAuthenticationToken.unauthenticated(compact);

  JwtAuthenticationToken verified(JwtClaimsSet claims) =>
      JwtAuthenticationToken.authenticated(
        claims: claims,
        principal: claims.obtainSubject(),
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );
}
```

Verify the signature and the claims before calling the authenticated
constructor. An unverified claims set in an authenticated token is trusted for
its authorities.

### OAuth2AuthenticationToken

The token for an OAuth2 or OIDC login, exported by
`package:jetleaf_security/oauth2.dart`. The `OAuth2User` is the principal, and
`authorizedClientRegistrationId` records which provider produced it. The
constructor copies the user's authorities by default and accepts an optional
`idToken` and `accessToken`.

```dart title="lib/provider_login.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class ProviderLogin {
  const ProviderLogin();

  OAuth2User demoUser() => OAuth2User(
        id: '1234567890',
        name: 'alice',
        email: 'alice@example.com',
        emailVerified: true,
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );

  OAuth2AuthenticationToken fromUser(
    OAuth2User user, {
    String? accessToken,
  }) =>
      OAuth2AuthenticationToken(
        user: user,
        authorizedClientRegistrationId: 'google',
        accessToken: accessToken,
      );
}
```

### OpaqueTokenAuthenticationToken

The token for a bearer token that is verified by introspection rather than by
decoding, exported by `package:jetleaf_security/oauth2.dart`.
`.unauthenticated(token, {details})` carries the raw string.
`.authenticated({introspection, principal, authorities, token, details})`
requires an `OAuth2TokenIntrospection` and uses it as the principal when none is
given. `obtainName()` reads the subject, then the username, then the client id.

```dart title="lib/introspection_login.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class IntrospectionLogin {
  const IntrospectionLogin();

  OpaqueTokenAuthenticationToken verified(
    OAuth2TokenIntrospection introspection,
  ) =>
      OpaqueTokenAuthenticationToken.authenticated(
        introspection: introspection,
        authorities: introspection.authorities(),
      );
}
```

Check `introspection.active` before treating the answer as a login. The provider
rejects an inactive or expired introspection with `BadCredentialsException`.

### X509AuthenticationToken, CasServiceTicketAuthenticationToken, LdapAuthenticationToken, Saml2AuthenticationToken

These tokens carry identities from external protocols. They share the same
shape: an unverified form with the raw credential, and an authenticated form with
a verified principal and authorities.

| Token | Unverified form | Verified form |
| --- | --- | --- |
| `X509AuthenticationToken` | `.unauthenticated(certificate, {details})` | `.authenticated({certificate, principal, authorities, details})` |
| `CasServiceTicketAuthenticationToken` | `CasServiceTicketAuthenticationToken({ticket, serviceUrl, targetService, proxyGrantingTicket, details})` | `.authenticated({assertion, authorities, ticket, serviceUrl, targetService, proxyGrantingTicket, details})` |
| `LdapAuthenticationToken` | `.unauthenticated({username, password, details})` | `.authenticated({username, principal, authorities, details})` |
| `Saml2AuthenticationToken` | `Saml2AuthenticationToken({samlResponse, registrationId, relayState, details})` | `.authenticated({assertion, registrationId, authorities, samlResponse, relayState, details})` |

`CasServiceTicketAuthenticationToken.isProxy()` reports whether
`targetService` is set. `X509AuthenticationToken.obtainName()` renders the
certificate's common name when the principal is a distinguished name.

```dart title="lib/external_login.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class ExternalLogin {
  const ExternalLogin();

  LdapAuthenticationToken directory(String username, String password) =>
      LdapAuthenticationToken.unauthenticated(
        username: username,
        password: password,
      );

  Saml2AuthenticationToken saml(String response) =>
      Saml2AuthenticationToken(
        samlResponse: response,
        registrationId: 'corporate-idp',
      );

  String summarize(Authentication authentication) {
    if (authentication is X509AuthenticationToken) {
      return 'x509 ${authentication.obtainName()}';
    }
    if (authentication is CasServiceTicketAuthenticationToken) {
      return authentication.isProxy()
          ? 'cas proxy ${authentication.obtainName()}'
          : 'cas ${authentication.obtainName()}';
    }
    return authentication.obtainName();
  }
}
```

## GrantedAuthority and SimpleGrantedAuthority

`GrantedAuthority` is a single permission held by a principal. It has one
method, `obtainAuthority()`, which returns the string used in authorization
checks. The spelling is the application's convention: `ROLE_ADMIN`,
`reports:read`, or `SCOPE_orders` all work as long as the authorization rules
agree.

`SimpleGrantedAuthority` is the built-in implementation. It is immutable, holds
one string, and compares by value, so two instances with the same text are equal
and can be used as set members across requests.

```dart title="lib/authority_check.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class AuthorityCheck {
  const AuthorityCheck();

  bool canWrite(Set<GrantedAuthority> authorities) => authorities.any(
        (authority) => authority.obtainAuthority() == 'articles:write',
      );

  Set<GrantedAuthority> admin() =>
      {const SimpleGrantedAuthority('ROLE_ADMIN')};
}
```

See [Access control models](../concepts/access-control-models.md) for how roles,
authorities and permissions relate.

## The trust resolver

`AuthenticationTrustResolver` answers three questions about a token, and
`AuthenticationTrustResolverImpl` is the default implementation. The resolver is
the authority on trust; the `isAuthenticated()` flag is only one of its inputs.
An unbound resolver is auto-configured as a pod named
`jetleaf.security.authenticationTrustResolver`, and your own
`AuthenticationTrustResolver` pod replaces it.

| Method | Returns `true` when |
| --- | --- |
| `isAnonymous(authentication)` | The token is `null` or an `AnonymousAuthenticationToken` (including subclasses). |
| `isRememberMe(authentication)` | The token implements `RememberMeAuthentication`, matches a registered predicate, or has an exact registered type. |
| `isFullyAuthenticated(authentication)` | The token is non-null, `isAuthenticated()` is `true`, and it is neither anonymous nor remember-me. |

### anonymous

`isAnonymous` treats `null` as anonymous, because a missing token and an
anonymous token lead to the same decision: there is no real identity to trust.
A subclass of `AnonymousAuthenticationToken` is also anonymous, since the check
uses `is`.

### remember-me

`isRememberMe` checks three sources in order: the `RememberMeAuthentication`
marker, the registered `rememberMeTokenMatchers` predicates, and finally the
exact runtime types in `rememberMeTokenTypes`. Exact type matching cannot see a
subclass, so prefer the marker or a predicate when the token hierarchy may grow.

A configuration can register an exact type when an application token does not
implement the marker:

```dart title="lib/trust_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Configuration()
class TrustConfiguration {
  @Pod()
  AuthenticationTrustResolver authenticationTrustResolver() =>
      const AuthenticationTrustResolverImpl(
        rememberMeTokenTypes: [RememberMeAuthenticationToken],
      );
}
```

### fully authenticated

`isFullyAuthenticated` is the check to use before a sensitive operation. It
returns `false` for `null`, for anonymous tokens, for remembered tokens, and for
any token whose trust has been revoked.

```dart title="lib/trust_policy.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class TrustPolicy {
  TrustPolicy(this._resolver);

  final AuthenticationTrustResolver _resolver;

  String classify(Authentication? authentication) {
    if (_resolver.isAnonymous(authentication)) return 'anonymous';
    if (_resolver.isRememberMe(authentication)) return 'remember-me';
    if (_resolver.isFullyAuthenticated(authentication)) return 'full';
    return 'revoked';
  }

  bool canChangePassword(Authentication? authentication) =>
      _resolver.isFullyAuthenticated(authentication);
}
```

For the wider model behind anonymous and remembered callers, see
[Security fundamentals](../concepts/security-fundamentals.md).

## Token invariants and equality

Tokens follow a small set of rules that providers and application code can rely
on:

- Trust is established at construction. `updateAuthenticated` only revokes.
- Authenticated constructors copy authorities into an unmodifiable set.
- Credentials stay mutable so they can be erased, and they are excluded from
  equality.
- Tokens are intended to be value objects that can be shared across request
  zones without synchronization.

There are two exceptions to the construction rule. `AnonymousAuthenticationToken`
is trusted at construction by design, and `OAuth2AuthenticationToken` takes an
`isAuthenticated` parameter that defaults to `true`, so it can also create an
untrusted instance.

Equality comes from the `EqualsAndHashCode` mixin and each token's
`equalizedProperties()`. The trust flag is deliberately left out by most tokens,
so revoking trust does not change the hash of an object already stored in a set
or map. JWT, OAuth2 and opaque tokens include it, so their equality changes when
trust is revoked.

| Token | Trust flag in equality |
| --- | --- |
| `UsernamePasswordAuthenticationToken`, `AnonymousAuthenticationToken`, `RememberMeAuthenticationToken` | No |
| `X509AuthenticationToken`, `CasServiceTicketAuthenticationToken`, `LdapAuthenticationToken`, `Saml2AuthenticationToken` | No |
| `JwtAuthenticationToken`, `OAuth2AuthenticationToken`, `OpaqueTokenAuthenticationToken` | Yes |

This service makes the behavior visible for whichever token it receives:

```dart title="lib/token_audit.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class TokenAudit {
  const TokenAudit();

  String revokeAndCompare(Authentication authentication) {
    final before = authentication.hashCode;
    authentication.updateAuthenticated(false);
    final after = authentication.hashCode;

    return 'stable=${before == after} '
        'authenticated=${authentication.isAuthenticated()}';
  }
}
```

Do not use a token as a map key if you plan to revoke it and the token type
includes the trust flag in equality.

To continue, read how the current token is stored in
[Security context and SecurityContextHolder](./security-context.md), or how
identity crosses the network in
[Sessions, cookies, and tokens](../concepts/sessions-cookies-and-tokens.md).
