---
title: Authorization managers and decisions
description: The AuthorizationManager contract, decision types, the built-in managers and how they compose.
---

# Authorization managers and decisions

An authorization manager turns the current identity and the thing being
accessed into one decision. This page covers the contract, the tri-state
decision, the built-in managers, how they compose, and how to write your own.
It is for application code that makes access decisions outside the URL DSL,
and for anyone adding a custom rule to a filter chain or a method check.

## AuthorizationManager<T>

`AuthorizationManager<T>` is the decision contract. It has one method:

```dart
AuthorizationDecision check(AuthenticationSupplier authentication, T context);
```

`AuthenticationSupplier` is `Authentication? Function()`: a callback, not a
value. The manager calls it only when the rule needs the identity, so a rule
that never reads the principal costs nothing. The callback returns `null` for
an anonymous or unauthenticated request, and every manager handles that case
explicitly.

`check` always returns a decision; it never returns `null`. Implementations
must be deterministic for a given authentication and context, safe to call
concurrently, and should not mutate the context or the authentication they
receive.

The `T` is the context type. `RequestAuthorizationContext` is the web context,
and method security uses its own invocation context. A manager that ignores the
context can be reused with several context types by choosing a wide `T`.

```dart title="lib/report_guard.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';

@Configuration()
class ReportAccessConfiguration {
  @Pod()
  RoleHierarchy roleHierarchy() =>
      RoleHierarchy('ROLE_REPORTER > ROLE_READER');
}

@Service()
class ReportGuard {
  ReportGuard(this._hierarchy);

  final RoleHierarchy _hierarchy;

  bool canReadReport() => AuthorityAuthorizationManager<Object?>.hasRole(
        'READER',
        roleHierarchy: _hierarchy,
      )
          .check(
            () => SecurityContextHolder.obtainContext().authentication,
            null,
          )
          .isGranted();
}
```

The supplier reads the zone-bound authentication at call time. Binding it as
a closure keeps the manager independent of `SecurityContextHolder`, which is
why the same manager works in a request, a background job, or a test.

## AuthorizationDecision

`AuthorizationDecision` is an immutable record with a tri-state `outcome`:
`true` grants, `false` denies, and `null` abstains. Use `isGranted()`,
`isDenied()` or `isAbstained()` to ask one question, or read `outcome` when you
need to forward the exact state.

The class provides three shared constants: `AuthorizationDecision.GRANTED`,
`AuthorizationDecision.DENIED` and `AuthorizationDecision.ABSTAINED`. The
constructor accepts the tri-state directly, and
`AuthorizationDecision.abstain()` is the named form of `null`.

```dart title="lib/decision_log.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class DecisionLog {
  const DecisionLog();

  String describe(AuthorizationDecision decision) =>
      switch (decision.outcome) {
        true => 'granted',
        false => 'denied',
        null => 'abstained',
      };

  bool permits(AuthorizationDecision decision) => decision.isGranted();
}
```

### granted

A granted decision is an explicit yes. `isGranted()` is `true` only for it.
Combinators stop looking once a delegate grants in an any-of rule.

### denied

A denied decision is an explicit no. `isDenied()` is `true` only for it. An
all-of rule stops at the first denial.

### abstain

Abstention means the manager has no opinion. It is not a denial and not a
grant: `isGranted()` and `isDenied()` are both `false`, and `isAbstained()` is
`true`.

Abstention exists so combinators can distinguish "not my concern" from an
explicit no. `anyOf` keeps looking for a grant, and `allOf` keeps looking for a
denial. A boundary that must answer yes or no treats abstention as a denial,
so an undecided request never passes. The `permits` method above shows that
boundary behavior: it returns `false` for an abstention.

:::caution
If you return `AuthorizationDecision.ABSTAINED` from the only rule guarding an
endpoint, the endpoint is denied. Use abstention when another manager in a
composition will decide, not as a way to defer the final answer.
:::

## RequestAuthorizationContext

`RequestAuthorizationContext` is the context for request-level rules. It lives
in `jetleaf_web_security`, not in `jetleaf_security`, and is exported by
`package:jetleaf_web_security/jetleaf_web_security.dart`. The decision contract
and the principal-based managers stay in `jetleaf_security`.

The context wraps a `ServerHttpRequest` and exposes it two ways:

- `obtainRequest()` returns the transport-neutral `SecurityRequest`.
- `obtainVariables()` returns the URI template variables as an unmodifiable
  map, read from the request's path variables unless you supplied them.

Construct it with `RequestAuthorizationContext(request)`, or pass a variables
map as the named `variables` argument. A supplied map is copied, and variables
are resolved on each access rather than cached, so the context is safe to pass
to several managers in sequence.

```dart title="lib/report_request_access.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

final class TenantAuthorizationManager
    implements AuthorizationManager<RequestAuthorizationContext> {
  const TenantAuthorizationManager();

  @override
  AuthorizationDecision check(
    AuthenticationSupplier supplier,
    RequestAuthorizationContext context,
  ) {
    final authentication = supplier();
    if (authentication == null || !authentication.isAuthenticated()) {
      return AuthorizationDecision.DENIED;
    }

    final tenant = context.obtainVariables()['tenant'];
    if (tenant == null) return AuthorizationDecision.ABSTAINED;

    final required = 'tenant:$tenant';
    final granted = authentication
        .obtainAuthorities()
        .any((authority) => authority.obtainAuthority() == required);
    return AuthorizationDecision(granted);
  }
}

@Configuration()
class ReportRequestAccessConfiguration {
  @Pod()
  TenantAuthorizationManager tenantAuthorizationManager() =>
      const TenantAuthorizationManager();
}

@Service()
class ReportRequestGuard {
  ReportRequestGuard(this._manager);

  final TenantAuthorizationManager _manager;

  AuthorizationDecision decide(ServerHttpRequest request) =>
      _manager.check(
        () => SecurityContextHolder.obtainContext().authentication,
        RequestAuthorizationContext(request),
      );
}
```

## Authority-based managers

`AuthorityAuthorizationManager` compares the required authority against the
authorities on the current `Authentication`. The main constructor matches the
string verbatim, including any `ROLE_` prefix. The named factories cover the
common shapes:

- `hasRole(role)` adds `ROLE_` when the name does not already start with it.
- `hasAnyRole(roles)` normalizes every name the same way.
- `hasAnyAuthority(authorities)` matches the strings verbatim.

A `null` authentication, or one whose `isAuthenticated()` is `false`, is
denied. An empty any-of list matches nothing and always denies.

```dart title="lib/report_authority_rules.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class ReportAuthorityRules {
  @Pod()
  AuthorityAuthorizationManager<Object?> analyst() =>
      AuthorityAuthorizationManager<Object?>.hasRole('ANALYST');

  @Pod()
  AuthorityAuthorizationManager<Object?> staff() =>
      AuthorityAuthorizationManager<Object?>.hasAnyRole(['ADMIN', 'ANALYST']);

  @Pod()
  AuthorityAuthorizationManager<Object?> billing() =>
      AuthorityAuthorizationManager<Object?>.hasAnyAuthority(
        ['billing:read', 'billing:admin'],
      );
}
```

Each factory also accepts an optional `roleHierarchy`, and an existing manager
can be copied with one through `withHierarchy(hierarchy)`. The next section on
[RoleHierarchy](#rolehierarchy) explains what that changes.

## Authenticated-based managers

`AuthenticatedAuthorizationManager` answers one question: does the current
authentication represent a real, signed-in principal? It classifies the token
with an `AuthenticationTrustResolver`, then applies two flags,
`allowFullyAuthenticated` and `allowRememberMe`. Both flags and the resolver
are constructor parameters; the resolver defaults to
`AuthenticationTrustResolverImpl`.

A `null` authentication, or one that is not authenticated, is denied. An
anonymous authentication is denied regardless of the flags.

```dart title="lib/account_rules.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class AccountRules {
  @Pod()
  AuthenticatedAuthorizationManager<Object?> signedIn() =>
      AuthenticatedAuthorizationManager<Object?>.authenticated();

  @Pod()
  AuthenticatedAuthorizationManager<Object?> directSignIn() =>
      AuthenticatedAuthorizationManager<Object?>.fullyAuthenticated();

  @Pod()
  AuthenticatedAuthorizationManager<Object?> remembered() =>
      AuthenticatedAuthorizationManager<Object?>.rememberMe();
}
```

### authenticated

`authenticated()` accepts any non-anonymous authentication. It sets
`allowRememberMe` to `true`, and `allowFullyAuthenticated` keeps its `true`
default, so a direct sign-in and a remember-me session both pass.

### fullyAuthenticated

`fullyAuthenticated()` requires a principal that signed in directly. It sets
`allowRememberMe` to `false`, so anonymous and remember-me principals are
denied while a fully authenticated one passes.

### rememberMe

`rememberMe()` accepts only principals restored from a remember-me token. It
sets `allowFullyAuthenticated` to `false` and `allowRememberMe` to `true`, so a
direct sign-in is denied and an anonymous request is denied. Use
`authenticated()` when both kinds should pass.

## Permit-all and deny-all

The two terminal managers ignore both arguments:

- `PermitAllAuthorizationManager` always returns
  `AuthorizationDecision.GRANTED`. It never reads the supplier, so it is the
  cheapest rule for public endpoints.
- `DenyAllAuthorizationManager` always returns `AuthorizationDecision.DENIED`.
  Use it for a permanently disabled endpoint or as an explicit fallback inside
  a composed rule.

Both are stateless and have `const` constructors.

```dart title="lib/terminal_rules.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class TerminalRules {
  @Pod()
  PermitAllAuthorizationManager<Object?> openEndpoint() =>
      const PermitAllAuthorizationManager<Object?>();

  @Pod()
  DenyAllAuthorizationManager<Object?> closedEndpoint() =>
      const DenyAllAuthorizationManager<Object?>();
}
```

## Composition

`AuthorizationManagers` builds new managers from a list of delegates. Both
helpers copy the list into an unmodifiable list, so changing your list later
does not affect the manager.

```dart title="lib/report_access_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class ReportAccessPolicy {
  const ReportAccessPolicy();

  AuthorizationManager<Object?> readReport() =>
      AuthorizationManagers.allOf<Object?>([
        AuthenticatedAuthorizationManager<Object?>.fullyAuthenticated(),
        AuthorityAuthorizationManager<Object?>.hasAnyRole(
          ['ADMIN', 'ANALYST'],
        ),
      ]);

  AuthorizationManager<Object?> administerReport() =>
      AuthorizationManagers.anyOf<Object?>([
        AuthorityAuthorizationManager<Object?>.hasRole('ADMIN'),
        AuthorityAuthorizationManager<Object?>.hasRole('OWNER'),
      ]);

  AuthorizationManager<Object?> authoritiesOnly(
    List<AuthorizationManager<Object?>> rules,
  ) =>
      AuthorizationManagers.anyOf<Object?>(
        rules,
        (candidate) => candidate is AuthorityAuthorizationManager<Object?>,
      );
}
```

The optional second argument of `anyOf` is a predicate. Only delegates for
which it returns `true` take part, which lets you filter a mixed rule list
before it is evaluated.

### anyOf

`anyOf` grants when at least one delegate grants, and it stops at the first
grant. If no delegate grants, it denies when any delegate denied, and it
abstains only when at least one abstained and none denied. An empty delegate
list denies.

### allOf

`allOf` grants only when every delegate grants, and it stops at the first
denial. If none denied, it abstains when at least one delegate abstained, and
grants otherwise. An empty delegate list grants.

| Delegates | `anyOf` | `allOf` |
| --- | --- | --- |
| empty | denied | granted |
| all abstain | abstained | abstained |
| one grants, rest abstain | granted | abstained |
| one denies, rest abstain | denied | denied |
| one grants, one denies | granted | denied |

The empty-list row is the one to remember: an empty `anyOf` denies and an empty
`allOf` grants, because each is the identity of its operation.

## RoleHierarchy

A `RoleHierarchy` records which roles imply which others, so holding a senior
role also satisfies a check for a subordinate one. Rules use `>` and can be
separated by newlines, semicolons or commas. Several names on one side are
siblings, and chains are transitive:

```text
ROLE_ADMIN > ROLE_MODERATOR
ROLE_MODERATOR > ROLE_USER
```

A hierarchy rewrites how checks are performed: it does not add authorities to
the principal or change the `Authentication`. When a manager has a hierarchy, it
expands the authorities it was given with
`obtainReachableGrantedAuthorities` before comparing them. The expansion
contains the original authorities plus everything reachable from them, so
`ROLE_ADMIN` becomes `ROLE_ADMIN`, `ROLE_MODERATOR` and `ROLE_USER`.

```dart title="lib/role_hierarchy_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class RoleHierarchyConfiguration {
  @Pod()
  RoleHierarchy roleHierarchy() => RoleHierarchy('''
    ROLE_ADMIN > ROLE_MODERATOR
    ROLE_MODERATOR > ROLE_USER
  ''');
}

@Service()
class RoleAwareReportPolicy {
  RoleAwareReportPolicy(this._hierarchy);

  final RoleHierarchy _hierarchy;

  AuthorizationManager<Object?> userReader() =>
      AuthorityAuthorizationManager<Object?>.hasRole(
        'USER',
        roleHierarchy: _hierarchy,
      );
}
```

The hierarchy is passed to each manager that should use it. A composed manager
does not inherit it from its delegates, so pass it to the delegates that need
it, or copy one with `withHierarchy`. A malformed rule throws
`IllegalArgumentException`. `updateHierarchy` mutates the instance, so configure
it at startup and do not call it while requests are being authorized.

## Writing a custom manager

Implement `AuthorizationManager<T>` when the built-in managers do not express
your rule. Keep the contract in mind:

- Return a decision on every path. Never return `null`.
- Handle a `null` authentication explicitly.
- Do not mutate the context or the authentication.
- Make the decision depend only on the arguments, so it is safe to call
  concurrently.
- Return `ABSTAINED` only when a surrounding composition should decide.

The following manager delegates to an admin rule first, then falls back to
checking whether the caller owns the route's `owner` variable.

```dart title="lib/owner_or_admin_authorization_manager.dart"
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

final class OwnerOrAdminAuthorizationManager
    implements AuthorizationManager<RequestAuthorizationContext> {
  const OwnerOrAdminAuthorizationManager(this._admin);

  final AuthorizationManager<RequestAuthorizationContext> _admin;

  @override
  AuthorizationDecision check(
    AuthenticationSupplier supplier,
    RequestAuthorizationContext context,
  ) {
    final adminDecision = _admin.check(supplier, context);
    if (adminDecision.isGranted() || adminDecision.isDenied()) {
      return adminDecision;
    }

    final authentication = supplier();
    final owner = context.obtainVariables()['owner'];
    if (authentication == null || owner == null) {
      return AuthorizationDecision.DENIED;
    }
    return AuthorizationDecision(authentication.obtainName() == owner);
  }
}
```

Register it like any other pod and give it the delegate it needs:

```dart title="lib/report_authorization_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import 'package:my_app/owner_or_admin_authorization_manager.dart';

@Configuration()
class ReportAuthorizationConfiguration {
  @Pod()
  OwnerOrAdminAuthorizationManager reportOwnerOrAdmin() =>
      OwnerOrAdminAuthorizationManager(
        AuthorityAuthorizationManager<RequestAuthorizationContext>.hasRole(
          'ADMIN',
        ),
      );
}
```

Test a custom manager by calling `check` with a fixed supplier such as
`() => null` or a real authentication, and assert each branch separately:
grant, explicit deny, abstain, and the fallback path.

The role and authority model behind these rules is covered in
[Access control models](../concepts/access-control-models.md). For how the
current identity is stored and bound, see
[Security context and SecurityContextHolder](./security-context.md).
