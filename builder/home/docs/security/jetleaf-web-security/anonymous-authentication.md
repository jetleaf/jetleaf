---
title: Anonymous authentication
description: Why an anonymous principal is installed, how the trust resolver classifies it, and how to configure or disable it.
---

# Anonymous authentication

Anonymous authentication gives every request an `Authentication`, even when
the caller sent no credentials. This page explains why the principal exists,
how `AnonymousAuthenticationFilter` installs it, why the token reports itself
as authenticated, how the trust resolver keeps it out of protected decisions,
and how to configure or disable it. It is for developers who write a filter
chain, an authorization rule, or application code that reads the current
principal.

## Why an anonymous principal

Downstream security code is written against a non-null `Authentication`. A
rule decides whether to grant access, an audit hook records the caller, and an
ACL check resolves the caller's identities. Each of those would otherwise need
a null branch for "nobody is logged in".

The anonymous principal supplies that object without claiming an identity:

- It is installed only when `SecurityContextHolder.obtainContext().authentication`
  is `null`. An existing authentication is never replaced.
- It carries the principal `'anonymousUser'` and the single authority
  `ROLE_ANONYMOUS` by default.
- It is a real token type, `AnonymousAuthenticationToken`, so trust-aware code
  can recognize it instead of comparing principal strings.

A public endpoint can therefore stay open while a protected one still fails
closed: the request has a principal, and the authorization rule decides what
that principal may do.

```dart title="lib/support/greeting_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class GreetingService {
  const GreetingService();

  String greet() {
    final authentication =
        SecurityContextHolder.obtainContext().authentication;
    // Downstream of the anonymous filter this is never null.
    return 'Hello, ${authentication?.obtainName() ?? 'stranger'}';
  }
}
```

Inside a request handled by a chain with anonymous support, `greet` returns
`Hello, anonymousUser` for a caller without credentials. With anonymous
authentication disabled and no credentials, the same read is `null` and the
fallback is used.

## AnonymousAuthenticationFilter

`AnonymousAuthenticationFilter` is a `SecurityFilter` in the
`SecurityFilterOrders.ANONYMOUS` slot, which is `-40`. It runs after real
authentication has had its chance (`AUTHENTICATION` is `-50`, `REMEMBER_ME` is
`-44`) and before the authorization gate (`AUTHORIZATION` is `0`).

Its constructor has three settings:

| Parameter | Purpose | Default |
| --- | --- | --- |
| `key` | Identifies the issuer of the anonymous token | `jetleafAnonymousAuthenticationToken` |
| `principal` | The principal name on the token | `anonymousUser` |
| `authorities` | Authorities granted to the token | `ROLE_ANONYMOUS` |

`doFilter` performs one assignment and then continues:

```text
context.authentication ??= AnonymousAuthenticationToken(
  principal: principal,
  authorities: authorities,
  details: key,
);
chain.next(request, response);
```

The filter never terminates a request and never throws on its own. It also
never overwrites a principal: if an earlier filter authenticated the request,
the anonymous filter leaves it alone.

The `HttpSecurity` chain contributes the filter by default. Customize it
through the `anonymous` DSL:

```dart title="lib/security/guest_access_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class GuestAccessConfig {
  @Pod()
  SecurityFilterChain guestChain() => (HttpSecurity()
        ..anonymous((anonymous) => anonymous.principal('guest'))
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/public/**').permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

A request to `/public/status` without credentials reaches the controller with
`authentication.obtainName()` equal to `guest`. A request to any other path is
denied at authorization, because `guest` is still anonymous.

## The token is "authenticated"

`AnonymousAuthenticationToken.isAuthenticated()` returns `true`. The flag
means "the anonymous state has been established", not "this caller is
trusted". The token starts with the flag set, and `updateAuthenticated` is
revoke-only:

- Passing `false` permanently clears the flag.
- Passing `true` throws `IllegalArgumentException`; trust cannot be granted
  through this method.

The token also keeps its authority set unmodifiable, returns an empty string as
its credentials, and makes `eraseCredentials` a no-op.

The consequence is that `isAuthenticated()` alone is not an access check:

```dart title="lib/reports/naive_report_access.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class NaiveReportAccess {
  const NaiveReportAccess();

  // Wrong: the anonymous token reports isAuthenticated() == true.
  bool canReadReports(Authentication? authentication) =>
      authentication?.isAuthenticated() ?? false;
}
```

For a caller with no credentials, `canReadReports` returns `true`, because the
anonymous filter has already installed a token. The method cannot tell that
caller apart from a signed-in user.

:::caution
Never decide access from `isAuthenticated()` alone. It is `true` for the
anonymous token by design, so the check admits every anonymous request.
:::

Use the token type or, better, the trust resolver when the question is "is
this a real identity?".

## The trust resolver

`AuthenticationTrustResolver` is the classifier for that question. It has
three methods:

| Method | Returns `true` when |
| --- | --- |
| `isAnonymous(authentication)` | The value is `null` or an `AnonymousAuthenticationToken` |
| `isRememberMe(authentication)` | The token came from a remember-me mechanism |
| `isFullyAuthenticated(authentication)` | The token is non-null, authenticated, not anonymous and not remember-me |

`AuthenticationTrustResolverImpl` is the default implementation. It recognizes
anonymous tokens with an `is` check against `AnonymousAuthenticationToken`, so
subclasses are classified correctly. Remember-me detection checks the
`RememberMeAuthentication` marker first, then registered predicates, then exact
token types.

`SecurityAutoConfiguration` registers the resolver as a pod when the
application does not provide one, and the chain builder uses a shared resolver
or falls back to `AuthenticationTrustResolverImpl`. Inject the interface and
the container supplies the configured instance:

```dart title="lib/reports/report_access.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class ReportAccess {
  ReportAccess(this._trustResolver);

  final AuthenticationTrustResolver _trustResolver;

  bool canReadReports(Authentication? authentication) =>
      _trustResolver.isFullyAuthenticated(authentication);

  bool isAnonymous(Authentication? authentication) =>
      _trustResolver.isAnonymous(authentication);
}
```

For the same credential-less request, `canReadReports` now returns `false`
while `isAnonymous` returns `true`. A remember-me caller is also rejected by
`isFullyAuthenticated`; use `isAnonymous` when remember-me should pass.

## Configuring

`HttpSecurity.anonymous([configure])` replaces the current
`AnonymousConfigurer` with a fresh one and runs your callback on it. Because
the configurer is replaced, settings from an earlier `anonymous` call do not
carry over.

The configurer starts enabled with the filter defaults. Its methods are:

| Method | Effect |
| --- | --- |
| `key(String)` | Sets the issuer key passed to the filter |
| `principal(Object)` | Sets the principal name on the token |
| `authorities(Set<GrantedAuthority>)` | Replaces the default `ROLE_ANONYMOUS` set |
| `disable()` | Removes the filter from the chain |
| `enable()` | Restores the filter |

### key

The key is stored as the token's `details` and hashed into `keyHash`. An
`AnonymousAuthenticationProvider` configured with the same key compares that
hash and rejects a token minted with a different one. Change the key only when
you also configure the provider with the same value.

### principal

`principal` is the object returned by `obtainName` through `toString`. The
default is `'anonymousUser'`. The earlier guest example sets it to `'guest'`;
downstream code should still treat that caller as anonymous, because the token
type has not changed.

### authorities

The default authority set contains only `ROLE_ANONYMOUS`. Supplying a set
replaces it entirely. Anonymous tokens keep the set unmodifiable, but a rule
such as `hasRole` matches whatever you put there.

```dart title="lib/security/anonymous_authorities_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class AnonymousAuthoritiesConfig {
  @Pod()
  SecurityFilterChain readerChain() => (HttpSecurity()
        ..anonymous((anonymous) {
          anonymous.key('catalog-anonymous');
          anonymous.authorities(
            {const SimpleGrantedAuthority('ROLE_ANONYMOUS')},
          );
        })
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/catalog/**').hasRole('ANONYMOUS');
          auth.anyRequest().denyAll();
        }))
      .build();
}
```

With this chain, an anonymous caller may read `/catalog/**` and nothing else.

### disable

`disable()` removes the anonymous contributor, so no filter installs a
principal:

```dart title="lib/security/closed_access_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class ClosedAccessConfig {
  @Pod()
  SecurityFilterChain closedChain() => (HttpSecurity()
        ..anonymous((anonymous) => anonymous.disable())
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Because no principal exists, a credential-less request fails at the
authorization gate with an authentication failure rather than being treated as
an anonymous principal. `permitAll` rules still pass, since they never read the
authentication.

## Rules that treat anonymous differently

Authorization terminals do not all read the principal the same way:

| Terminal | Anonymous caller |
| --- | --- |
| `permitAll()` | Granted; the authentication is not read |
| `denyAll()` | Denied; the authentication is not read |
| `authenticated()` | Always denied, whatever the acceptance flags |
| `hasRole(...)` / `hasAuthority(...)` | Granted only if the anonymous authority set contains the required authority |
| `access('isAnonymous()')` | Granted, because the expression asks for exactly that |

`authenticated()` installs `AuthenticatedAuthorizationManager.authenticated()`.
That manager consults the trust resolver and denies an anonymous principal
before considering `allowFullyAuthenticated` or `allowRememberMe`.

The expression language exposes `isAuthenticated()`, `isAnonymous()`,
`isFullyAuthenticated()` and `isRememberMe()`. Note that `isAuthenticated()`
in an expression is stricter than the token method: it also excludes
`AnonymousAuthenticationToken`.

ACL checks also exclude anonymous callers. `AuthenticationSidResolver`
returns no SIDs for a `null`, unauthenticated or anonymous authentication, so
an ACL entry that grants `ROLE_ANONYMOUS` still does not admit the anonymous
token.

Finally, exception translation distinguishes the two outcomes. An access
denial for a caller that is anonymous, unauthenticated or remember-me is routed
to the authentication entry point and becomes a `401` challenge. A denial for a
trusted principal goes to the access-denied handler and becomes a `403`.

```dart title="lib/security/public_and_private_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class PublicAndPrivateConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/health').permitAll();
          auth.requestMatcher('/profile/**').authenticated();
          auth.requestMatcher('/admin/**').hasRole('ADMIN');
          auth.requestMatcher('/debug/**').access('isAnonymous()');
          auth.anyRequest().denyAll();
        }))
      .build();
}
```

Do not widen the anonymous authority set to make protected rules match.
`ROLE_ANONYMOUS` is the only authority the token needs; granting more turns
every anonymous caller into a holder of those authorities.

For the chain model see [Filter chain](./filter-chain.md) and the
[HTTP security DSL](./http-security-dsl.md). For rule semantics see
[URL authorization rules](./authorization-rules.md). The context that holds the
token is described in [Security context and SecurityContextHolder](../jetleaf-security/security-context.md),
and the identity contracts in [Authentication model](../jetleaf-security/authentication-model.md).
