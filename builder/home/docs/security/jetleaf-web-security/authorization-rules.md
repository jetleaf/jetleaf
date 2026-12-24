---
title: URL authorization rules
description: requestMatchers, every terminal, first-match semantics, unmatched denial and role-hierarchy interaction.
---

# URL authorization rules

URL authorization rules decide whether a request may continue after identity
has been established. They live inside a `SecurityFilterChain`, are declared
through `authorizeHttpRequests`, and are enforced by `AuthorizationFilter`.
This page covers the matchers, every terminal method, the matching semantics,
and how a role hierarchy changes the decision. It is for developers who
configure a chain or write a rule that plugs into one.

## authorizeHttpRequests

`HttpSecurity.authorizeHttpRequests` receives the chain's
`AuthorizeHttpRequestsConfigurer`. Repeated calls mutate the same configurer,
so rules from several callbacks accumulate in the order you write them.

Each matcher call returns an `AuthorizedUrl`. A terminal method on it appends
one `AuthorizationRule` per stored matcher to a shared ordered list. The
terminal returns the configurer again, so matcher and terminal calls can be
chained on one cascade.

```dart title="lib/api_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiSecurityConfiguration {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/api/public/**').permitAll();
          auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

The chain above registers three rules in order: a public prefix, an admin
prefix, and a catch-all. A request to `/api/admin/users` is tested against the
public rule first, fails it, then matches the admin rule.

## Matchers

A matcher selects requests. It has no opinion about access; the terminal that
follows it supplies that opinion.

### requestMatcher

`requestMatcher(String pattern, {String? method})` registers one Ant-style
pattern. The optional `method` restricts the rule to one HTTP method, compared
case-insensitively; leaving it `null` matches every method.

### requestMatchers

`requestMatchers(List<String> patterns, {String? method})` registers every
pattern in the list. A terminal then creates one rule per pattern, in list
order. The patterns are not merged into a single alternative, so an earlier
pattern can shadow a later overlapping one.

Ant-style patterns are compiled into an anchored regular expression: `*`
matches inside one path segment, `**` spans segments, and `?` matches exactly
one character. The whole request path must match.

### anyRequest

`anyRequest()` registers `AnyRequestMatcher`, which accepts every request. It
is the catch-all matcher, not a terminal: you still choose a policy such as
`authenticated()` or `denyAll()`.

### Method-scoped rules

Both matcher methods accept `method`. Method scoping is part of the matcher,
so the rule applies only when the request method and path both match.

```dart title="lib/matcher_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class MatcherConfiguration {
  @Pod()
  SecurityFilterChain matcherChain() => (HttpSecurity()
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/api/orders/*').permitAll();
          auth.requestMatchers(['/api/health', '/api/status']).permitAll();
          auth
              .requestMatchers(['/api/reports/**', '/api/exports/**'],
                  method: 'GET')
              .hasAuthority('REPORT_READ');
          auth.anyRequest().denyAll();
        }))
      .build();
}
```

## Terminals

A terminal turns the preceding matcher or matchers into rules. The table lists
what each one decides.

| Terminal | Grants when |
| --- | --- |
| `permitAll()` | Always, even without authentication. |
| `denyAll()` | Never. |
| `authenticated()` | The principal is authenticated and not anonymous. |
| `hasRole(role)` | The principal holds `ROLE_<role>`. |
| `hasAnyRole(roles)` | The principal holds at least one normalized role. |
| `hasAuthority(authority)` | The principal holds that exact authority string. |
| `hasAnyAuthority(authorities)` | The principal holds at least one exact authority. |
| `access(expression)` | The security expression evaluates to `true`. |

### permitAll and denyAll

`permitAll()` installs `PermitAllAuthorizationManager`, which grants without
reading the authentication. `denyAll()` installs
`DenyAllAuthorizationManager`, which denies without reading it either. Use
`denyAll()` for a prefix that must stay closed even if a broader rule is added
later.

### authenticated

`authenticated()` installs
`AuthenticatedAuthorizationManager.authenticated()`. It denies a missing,
unauthenticated, or anonymous principal. It accepts a remember-me principal,
because the `authenticated` factory enables remember-me acceptance.

### hasRole and hasAnyRole

`hasRole('ADMIN')` installs `AuthorityAuthorizationManager.hasRole('ADMIN')`.
The manager normalizes the name by adding `ROLE_` when it is absent, so the
check is for `ROLE_ADMIN`. A name that already starts with `ROLE_` is left
unchanged.

`hasAnyRole(['ADMIN', 'STAFF'])` composes one `hasRole` manager per name with
`AuthorizationManagers.anyOf`. Any one grant is enough. Every name is
normalized the same way, and an empty list grants nothing.

### hasAuthority and hasAnyAuthority

`hasAuthority('BILLING_WRITE')` matches the authority string verbatim. No
prefix is added, so `hasAuthority('ADMIN')` requires exactly `ADMIN`, not
`ROLE_ADMIN`.

`hasAnyAuthority([...])` composes exact-match managers with `anyOf`. An empty
list grants nothing.

### access

`access(expression)` installs an `ExpressionAuthorizationManager`. The
expression is evaluated for each request and can use the expression language,
including `hasRole`, `hasAnyRole`, `hasAuthority`, `hasAnyAuthority`,
`isAuthenticated`, and request variables. A malformed expression or an unknown
identifier raises a parser error instead of silently denying. See
[Expression language](../jetleaf-security/expression-language.md) for the
grammar.

```dart title="lib/terminal_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class TerminalConfiguration {
  @Pod()
  SecurityFilterChain terminalChain() => (HttpSecurity()
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/assets/**').permitAll();
          auth.requestMatcher('/internal/**').denyAll();
          auth.requestMatcher('/profile/**').authenticated();
          auth.requestMatcher('/admin/**').hasRole('ADMIN');
          auth.requestMatcher('/staff/**').hasAnyRole(['ADMIN', 'STAFF']);
          auth.requestMatcher('/billing/**').hasAuthority('BILLING_WRITE');
          auth
              .requestMatcher('/reports/**')
              .hasAnyAuthority(['REPORT_READ', 'REPORT_WRITE']);
          auth.requestMatcher('/audit/**').access(
              "hasRole('AUDITOR') and hasAuthority('AUDIT_READ')");
          auth.anyRequest().denyAll();
        }))
      .build();
}
```

## Semantics

The rule list is ordered, and the first matching rule decides. Nothing after
that rule is consulted, even if it would have granted or denied differently.

### First match wins

A specific pattern must come before a broader one. In the next example,
`/api/admin/users` matches the admin rule first. If the two rules were
reversed, the `/api/**` rule would match every admin request and the admin rule
would never run.

```dart title="lib/ordered_rules_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class OrderedRulesConfiguration {
  @Pod()
  SecurityFilterChain orderedChain() => (HttpSecurity()
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
          auth.requestMatcher('/api/**').authenticated();
          auth.anyRequest().denyAll();
        }))
      .build();
}
```

:::warning
Order is policy. Moving a broad matcher above a narrow one silently changes
which terminal decides a request, and the narrow rule becomes unreachable.
:::

### Unmatched is denied

A request that matches no rule is denied. The chain builder appends an explicit
deny-all entry when the rules do not already end with `anyRequest()`, and
`RequestMatcherDelegatingAuthorizationManager` also fails closed when no entry
matches.

A chain that configures no rules therefore denies everything inside the scope
of its `securityMatcher`:

```dart title="lib/locked_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class LockedChainConfiguration {
  @Pod()
  SecurityFilterChain lockedChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/internal/**')))
      .build();
}
```

Every `/internal/**` request reaches `AuthorizationFilter`, matches the
appended deny-all entry, and is rejected. Requests outside the matcher are not
handled by this chain at all.

### anyRequest last

`anyRequest()` matches everything, so it must be the last rule. The
`AuthorizationFilter` constructor rejects a rule list where an
`AnyRequestMatcher` appears anywhere but the end. Put it last or omit it.

:::caution
Calling `anyRequest()` and then adding another matcher makes `build()` throw
`IllegalArgumentException` instead of quietly ignoring the later rule.
:::

### defaultPermit

`AuthorizationFilter` has a `defaultPermit` constructor option for the outcome
when no rule matches. It defaults to `false`, and it may be `true` only when the
rule list ends with an `anyRequest()` terminal.

The `authorizeHttpRequests` DSL does not expose `defaultPermit`. A chain built
through `HttpSecurity` leaves it at `false`, and the appended deny-all entry
already covers unmatched requests. You would set it only when constructing
`AuthorizationFilter` yourself.

## Role hierarchy

A `RoleHierarchy` states that holding one role implies holding others. The
specification uses `>` between levels:

```text
ROLE_ADMIN > ROLE_STAFF
ROLE_STAFF > ROLE_USER
```

Expansion is transitive and includes the original authorities, so
`ROLE_ADMIN` becomes `ROLE_ADMIN`, `ROLE_STAFF`, and `ROLE_USER`. Sibling
names on one side are allowed, and cycles are safe.

You opt a chain in with `HttpSecurity.roleHierarchy`. At build time the
hierarchy is applied to every rule manager:

- `AuthorityAuthorizationManager` is copied with `withHierarchy`.
- `ExpressionAuthorizationManager` is copied with `withRoleHierarchy`.
- Every other manager is wrapped so the authentication it receives has its
  authorities expanded first.

`hasAnyRole` and `hasAnyAuthority` build an `anyOf` composite, which falls into
the third case. The hierarchy does rewrite them: each nested manager sees the
expanded authority set. The wrapper forwards anonymous and remember-me
authentications unchanged so their token types stay recognizable.

```dart title="lib/role_hierarchy_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class RoleHierarchyConfiguration {
  @Pod()
  RoleHierarchy roleHierarchy() =>
      RoleHierarchy('ROLE_ADMIN > ROLE_STAFF\nROLE_STAFF > ROLE_USER');

  @Pod()
  SecurityFilterChain hierarchyChain(RoleHierarchy hierarchy) =>
      (HttpSecurity()
            ..roleHierarchy(hierarchy)
            ..authorizeHttpRequests((auth) {
              auth.requestMatcher('/reports/**').hasAnyRole(['USER']);
              auth.requestMatcher('/admin/**').hasRole('ADMIN');
              auth.anyRequest().denyAll();
            }))
          .build();
}
```

With this hierarchy, a principal holding `ROLE_ADMIN` satisfies
`hasAnyRole(['USER'])` and `hasRole('USER')`. Without `roleHierarchy` on the
chain, only the authorities actually granted are compared.

`SecurityAutoConfiguration` registers an empty `RoleHierarchy` pod by default.
The auto-configured chain receives it, but a chain you declare yourself must
call `roleHierarchy` to use it. Configure the hierarchy at startup; it is shared
by requests and is not safe to mutate while authorization is running. See
[Users and authorities](../jetleaf-security/users-and-authorities.md) for how
authorities reach the principal.

## The manager behind the DSL

`HttpSecurity` does not hand the raw rule list to the filter as its primary
path. The chain builder converts every rule into a
`RequestAuthorizationEntry` and assembles a
`RequestMatcherDelegatingAuthorizationManager`. When the rules do not end with
`anyRequest()`, it appends one final entry that always matches and always
denies.

That manager walks the entries in order, delegates to the first entry whose
predicate matches, and returns a denied decision when none matches. It is the
DSL's first-match and fail-closed behavior in one object.

You normally let `HttpSecurity` build it. Constructing it directly is useful
when you want to reuse the same ordered rule set outside the DSL:

```dart title="lib/request_rule_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class RequestRuleConfiguration {
  @Pod()
  RequestMatcherDelegatingAuthorizationManager requestRules() =>
      RequestMatcherDelegatingAuthorizationManager([
        RequestAuthorizationEntry(
          matches: PathPatternMatcher('/api/public/**').matches,
          manager: const PermitAllAuthorizationManager(),
        ),
        RequestAuthorizationEntry(
          matches: PathPatternMatcher('/api/admin/**').matches,
          manager: AuthorityAuthorizationManager.hasRole('ADMIN'),
        ),
        RequestAuthorizationEntry(
          matches: (_) => true,
          manager: const DenyAllAuthorizationManager(),
        ),
      ]);
}
```

The final entry is the explicit deny terminal the DSL would append for you.

## AuthorizationFilter

`AuthorizationFilter` is the last security gate. It occupies the
`SecurityFilterOrders.AUTHORIZATION` slot, so it runs after authentication and
context binding.

It has two evaluation paths:

1. If `delegatingManager` is set, the filter calls it. The `HttpSecurity` DSL
   always sets it.
2. Otherwise the filter walks its `rules` list with first-match semantics and
   falls back to `defaultPermit` when nothing matches.

A granted decision calls the next filter. A denied decision throws instead of
writing a response: `InsufficientAuthenticationException` for a missing,
anonymous, or unauthenticated caller, and `AccessDeniedException` for an
authenticated caller. A remember-me caller counts as authenticated, so a
denial becomes a 403 rather than a 401 challenge. `ExceptionTranslationFilter`
turns those exceptions into responses.

The filter can also be used directly in a hand-built chain:

```dart title="lib/report_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ReportChainConfiguration {
  @Pod()
  SecurityFilterChain reportChain() => SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/reports/**'),
        filters: [
          AuthorizationFilter(
            rules: [
              AuthorizationRule(
                matcher: PathPatternMatcher('/reports/public/**'),
                manager: const PermitAllAuthorizationManager(),
              ),
              AuthorizationRule(
                matcher: PathPatternMatcher('/reports/**'),
                manager:
                    AuthorityAuthorizationManager.hasAuthority('REPORT_READ'),
              ),
            ],
          ),
        ],
      );
}
```

Here `delegatingManager` is absent, so the filter uses its own rules. The
specific public rule comes first; the broader rule handles the rest of the
prefix. For the surrounding chain model, see [Authorization](../authorization.md)
and the [Security overview](../overview.md). For the managers themselves, see
[Authorization managers and decisions](../jetleaf-security/authorization-managers.md).
