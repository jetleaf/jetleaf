---
title: Security auto-configuration
description: The default pods, conditional overrides, shared objects and the default filter chain.
---

# Security auto-configuration

A Jetleaf application starts with a working security layer before you write any
security code. Two auto-configuration classes supply it: `SecurityAutoConfiguration`
in `jetleaf_security` registers the web-agnostic pods, and
`WebSecurityAutoConfiguration` in `jetleaf_web_security` registers the web pods.
This page explains what each default is, how your own pod replaces one, and how
to see which definition won.

## What SecurityAutoConfiguration provides

The generic class covers the pieces that are not tied to HTTP. Every factory
method is guarded by `@ConditionalOnMissingPod`, so a default is installed only
when no pod of the target type already exists.

| Pod | Default | Contract |
| --- | --- | --- |
| `jetleaf.security.authenticationTrustResolver` | `AuthenticationTrustResolverImpl` | `AuthenticationTrustResolver` |
| `jetleaf.security.passwordEncoder` | `PasswordEncoderFactories.createDelegatingPasswordEncoder()` | `PasswordEncoder` |
| `jetleaf.security.roleHierarchy` | an empty `RoleHierarchy` | `RoleHierarchy` |
| `jetleaf.security.authenticationEventPublisher` | `BusAuthenticationEventPublisher` | `AuthenticationEventPublisher` |
| `jetleaf.security.aclRepository` | `InMemoryAclRepository` | `AclRepository` |
| `jetleaf.security.aclService` | `InMemoryAclService` | `AclService` |
| `jetleaf.security.aclCache` | `NoOpAclCache` | `AclCache` |
| `jetleaf.security.aclAuditor` | `NoOpAclAuditor` | `AclAuditor` |

`WebSecurityAutoConfiguration` adds the request-side pods:

| Pod | Default | Contract |
| --- | --- | --- |
| `jetleaf.webSecurity.securityContextRepository` | `NullSecurityContextRepository` | `SecurityContextRepository` |
| `jetleaf.webSecurity.securityFilterChain` | a baseline `HttpSecurity` chain | `SecurityFilterChain` |
| `jetleaf.webSecurity.filterChainProxy` | `FilterChainProxy` over every chain | `FilterChainProxy` |
| `jetleaf.webSecurity.authenticationEntryPoint` | `DelegatingAuthenticationEntryPoint` | `AuthenticationEntryPoint` |
| `jetleaf.webSecurity.accessDeniedHandler` | `JsonAccessDeniedHandler` | `AccessDeniedHandler` |
| `jetleaf.webSecurity.exceptionResolver` | `SecurityExceptionResolver` | `SecurityExceptionResolver` |
| `jetleaf.webSecurity.podOverridePostProcessor` | `SecurityPodOverridePostProcessor` | `SecurityPodOverridePostProcessor` |

A pod you declare wins over the matching default. Declaring a
`RoleHierarchy` pod replaces the empty default, and every request rule and
method rule that consults the hierarchy sees your instance:

```dart title="lib/security/security_overrides.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class SecurityOverrides {
  @Pod()
  RoleHierarchy roleHierarchy() => RoleHierarchy('''
    ROLE_ADMIN > ROLE_MODERATOR
    ROLE_MODERATOR > ROLE_USER
  ''');
}
```

## The default filter chain

`WebSecurityAutoConfiguration.securityFilterChain` builds a fresh `HttpSecurity`
and returns `http.build()`. The result is a complete chain, not an empty
placeholder: `HttpSecurity` registers its built-in configurers (CSRF, CORS,
headers, rate limiting, request cache, remember-me, anonymous, session
management, authentication manager, OAuth2 resource server, form login, HTTP
Basic, logout, exception handling and authorization), and the factory then
applies form login, HTTP Basic, shared objects and one authorization rule.

The default is a baseline that keeps an application reachable. Applications
that care about their own URLs normally replace it, as described below.

### Form login and Basic

The factory calls `..formLogin()` and `..httpBasic()`, so both mechanisms are
configured with their defaults. The shared entry point decides the challenge per
request:

| Request | Challenge |
| --- | --- |
| `Accept` header contains `text/html` | Redirect to `/login`, saving the request in an `HttpSessionRequestCache` |
| `Authorization` header starts with `Basic` | `Basic` challenge with realm `Jetleaf` |
| Anything else | `Bearer` challenge |

The context repository default is `NullSecurityContextRepository`, which keeps
security context state request-scoped. Denials for an authenticated principal
are written by `JsonAccessDeniedHandler`, which returns `403` with a JSON body.

### Authenticated versus permit-all

The authorization rule depends on whether an `AuthenticationManager` pod is
available:

- With a manager, the chain sets the manager and `anyRequest().authenticated()`.
  The login page and Basic credentials can satisfy the rule.
- Without a manager, the chain uses `anyRequest().permitAll()`. No authentication
  mechanism could satisfy a stricter rule, so the chain does not pretend to
  enforce one.

Form login and Basic stay installed in both cases. Without a manager they are
inert for the parts that need one, and the chain still runs its other filters.

To replace the chain, declare a `SecurityFilterChain` pod. The default is
removed as a whole, so declare a fallback too if unmatched requests should not
be denied:

```dart title="lib/security/web_security.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurity {
  @Pod()
  SecurityFilterChain applicationChain() => HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/app/**'))
    ..formLogin()
    ..authorizeHttpRequests((auth) {
      auth.requestMatchers(['/app/public/**']).permitAll();
      auth.anyRequest().authenticated();
    })
    ..build();

  @Pod()
  SecurityFilterChain fallbackChain() => HttpSecurity()
    ..order(100)
    ..authorizeHttpRequests((auth) => auth.anyRequest().denyAll())
    ..build();
}
```

`FilterChainProxy` collects every `SecurityFilterChain` pod and sorts them by
order, so the fallback with order `100` is considered after the specific chain.
A request that matches no chain receives `403` from the proxy; see
[The security filter chain](./filter-chain.md) for selection rules.

## Conditional overrides

Two mechanisms keep your definition instead of the default: the pod condition at
registration time, and a post-processor that reconciles definitions afterwards.

### ConditionalOnMissingPod

Each auto-configuration factory method carries
`@ConditionalOnMissingPod(values: [...])` naming the contract it provides. For
example, the entry point factory is guarded on `AuthenticationEntryPoint` and the
chain factory on `SecurityFilterChain`. When the condition sees your definition,
the default is not registered.

A custom entry point is an ordinary pod:

```dart title="lib/security/api_security.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiSecurity {
  @Pod()
  AuthenticationEntryPoint authenticationEntryPoint() =>
      const BasicAuthenticationEntryPoint(realm: 'api');
}
```

The condition is necessary but not sufficient on its own. The generated AOT pod
registry writes every auto-configuration factory method eagerly, so depending on
registration order both the default definition and yours can be present.

### SecurityPodOverridePostProcessor

`SecurityPodOverridePostProcessor` closes that window. It is a
`PodFactoryPostProcessor`: it runs after every definition is loaded and before
any pod is instantiated. For each `PodOverride` it holds, it checks whether the
named default definition exists and whether a *different* definition is
assignable to the override's type. If so, it removes the default. It never
removes an application definition, and a missing default is not an error.

`PodOverride` is a value object with two fields: `defaultPodName` and `type`.

Each package declares a processor with its own list:

| Processor | Defaults it can remove |
| --- | --- |
| `SecurityAutoConfiguration.securityPodOverridePostProcessor` | trust resolver, password encoder, event publisher, ACL repository, ACL service, ACL cache, ACL auditor, method-security permission evaluator |
| `WebSecurityAutoConfiguration.webSecurityPodOverridePostProcessor` | filter chain, filter chain proxy, entry point, access denied handler, context repository, exception resolver |

Because these lists are fixed, a contract that is not listed is protected only
by `@ConditionalOnMissingPod`. `MethodSecurityExpressionHandler`,
`MethodSecurityArgumentResolver` and `MethodSecurityMetadataSource` are examples:
declare them and rebuild, but check the resulting definitions if you see two.

The processor is defensive: run `jl build` after adding a pod so the generated
registry and the condition agree. The processor covers only the period in which
both definitions exist.

## Shared objects

`HttpSecurity.setSharedObject` publishes a collaborator to every configurer in
one chain, and `getSharedObject` reads it back during the build. The default
chain shares:

- the entry point, always, falling back to the framework default;
- the access denied handler, the context repository and the trust resolver,
  when present.

A `RoleHierarchy`, when present, is set on the chain builder, and an
`AuthenticationManager` is installed on the authentication configurer; neither
goes through the shared bag. The chain's authorization rule changes when a
manager is present.

This is why overriding one of those pods changes the default chain without
editing it: the factory receives the pod as a constructor parameter and hands it
to `HttpSecurity`. A custom `AccessDeniedHandler` reaches both the chain's
exception translation and the `SecurityExceptionResolver`:

```dart title="lib/security/plain_text_access_denied_handler.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Component()
class PlainTextAccessDeniedHandler implements AccessDeniedHandler {
  const PlainTextAccessDeniedHandler();

  @override
  Future<void> handle(
    ServerHttpRequest request,
    ServerHttpResponse response,
    AccessDeniedException exception,
  ) async {
    response.setStatus(HttpStatus.FORBIDDEN);
    response.getHeaders().setContentType(MediaType.TEXT_PLAIN);
    final body = response.getBody();
    await body.writeString('forbidden: ${exception.message}');
    await body.close();
  }
}
```

If you replace the default chain with your own, you also take over shared
object wiring: an `HttpSecurity` you build does not inherit the defaults the
factory would have published.

## MethodSecurityAutoConfiguration

`MethodSecurityAutoConfiguration` registers the pods that enforce
`@PreAuthorize`, `@PostAuthorize`, `@Secured`, `@RolesAllowed` and the filter
annotations on generated proxies. Method security is active only when
`@EnableMethodSecurity` applies, either on the entry application or on a
registered pod definition type, directly or through a meta-annotation.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

@EnableMethodSecurity(securedEnabled: true)
@JetleafApplicationStarter()
class ReportsApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(ReportsApplication, args);
}
```

### Metadata source

`jetleaf.security.methodSecurityMetadataSource` defaults to
`EnablementAwareMethodSecurityMetadataSource`, which wraps the annotation reader
and drops attributes whose family is switched off. The interceptors ask it for
attributes before and during a check. Replace it with a pod when attributes come
from somewhere other than annotations.

### Expression handler

`jetleaf.security.methodSecurityExpressionHandler` defaults to
`MethodSecurityExpressionHandler.DEFAULT_HANDLER`, a
`DefaultMethodSecurityExpressionHandler` backed by `SecurityExpressionParser`.
It evaluates `@PreAuthorize`, `@PostAuthorize`, `@PreFilter`, `@PostFilter` and
`@AuthorizeReturnObject` expressions. Replace it to change parsing or evaluation
without touching the interceptors.

### Permission evaluator

`jetleaf.security.methodSecurityPermissionEvaluator` backs
`hasPermission(...)`. The default is `DenyAllPermissionEvaluator`: it denies
every request, so an application that uses `hasPermission` must supply its own.
The evaluator is also in the generic override list, so your pod reliably
replaces it.

```dart title="lib/method_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class MethodSecurityConfig {
  @Pod()
  PermissionEvaluator permissionEvaluator(AclService acls) =>
      AclPermissionEvaluator(aclService: acls);
}
```

`AclService` is itself a default pod, so the constructor parameter resolves to
`InMemoryAclService` unless you replace it.

### Argument resolver

`jetleaf.security.methodSecurityArgumentResolver` defaults to
`DefaultMethodSecurityArgumentResolver`. It binds positional and named arguments
to expression names and honours `@SecurityParameter`, `@AuthenticationPrincipal`
and `@CurrentSecurityContext` on parameters. Replace it to bind extra values or
read custom parameter annotations.

### Interceptors

Two interceptors enforce the annotations on a proxied call:

- `jetleaf.security.authorizationManagerBeforeMethodInterceptor` creates an
  `AuthorizationManagerBeforeMethodInterceptor` for pre-invocation checks.
- `jetleaf.security.authorizationManagerAfterMethodInterceptor` creates an
  `AuthorizationManagerAfterMethodInterceptor` for checks on the return value.

Both factories accept the metadata source and role hierarchy, and optional
expression handler, permission evaluator and argument resolver. Each optional
parameter falls back to the framework default when nothing is supplied.

`MethodSecurityEnablementPodFactoryPostProcessor` removes the interceptors and
the metadata source when `@EnableMethodSecurity` does not apply, or when every
family the annotation enables is switched off. The strategy pods (expression
handler, permission evaluator, argument resolver) are not removed, because they
are not enforcement pods themselves.

```dart title="lib/report_store.dart"
import 'package:jetleaf/jetleaf.dart';

class Report {
  Report({required this.id, required this.owner});

  final String id;
  final String owner;
}

/// Application class, not part of Jetleaf.
@Component()
class ReportStore {
  final Map<String, Report> _byId = {};

  Report? find(String id) => _byId[id];

  List<Report> ownedBy(String owner) =>
      _byId.values.where((report) => report.owner == owner).toList();

  void save(Report report) => _byId[report.id] = report;
}
```

```dart title="lib/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
class ReportService {
  ReportService(this._store);

  final ReportStore _store;

  // Before: the caller needs the permission. After: the result must
  // belong to the caller.
  @PreAuthorize("hasPermission(#id, 'read')")
  @PostAuthorize(
    "returnObject == null or returnObject.owner == authentication.name",
  )
  Future<Report?> load(String id) async => _store.find(id);

  // @SecurityParameter renames the expression variable.
  @PreAuthorize("#owner == authentication.name")
  Future<List<Report>> owned(
    @SecurityParameter('owner') String requestedBy,
  ) async => _store.ownedBy(requestedBy);
}
```

Only methods returning `void`, `Future`, `Future<T>`, `FutureOr` or
`FutureOr<T>` are routed through the proxy, and the class must be proxyable.
[How method security is intercepted](../jetleaf-security/method-security-interception.md)
covers those rules.

## Debugging the wiring

The container is the source of truth. Inject the objects a default would have
produced and inspect them, rather than guessing from the annotations:

```dart title="lib/security/chain_diagnostics.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Service()
class ChainDiagnostics {
  ChainDiagnostics(this._proxy);

  final FilterChainProxy _proxy;

  List<String> describe() => [
    for (final chain in _proxy.chains)
      '${chain.isFallback() ? 'fallback' : 'specific'} '
          'order=${chain.order} '
          'filters=${chain.filters.map((f) => f.runtimeType).join(', ')}',
  ];
}
```

`FilterChainProxy.chains` is the sorted list the proxy actually uses, and each
chain exposes `order`, `isFallback()` and `filters`.

| Symptom | Cause | Fix |
| --- | --- | --- |
| Your `@Pod` is ignored | The default is still registered, or the contract is not in an override list | Run `jl build`, then check the override lists above |
| Two proxies or an ambiguous by-type injection | The default and your definition both exist | Rebuild; the post-processor handles listed contracts only |
| The login page is never used | No `AuthenticationManager` pod, so the chain is permit-all | Register a manager |
| Every path returns `403` | Your chain replaced the catch-all default and nothing matches | Add a fallback chain |
| A custom entry point is unused | You replaced the chain, so its shared objects are yours to set | Share the entry point in your `HttpSecurity` |
| `@PreAuthorize` never runs | Method security is not enabled, or the class is not proxyable | Enable `@EnableMethodSecurity`; read the proxy rules |
| `hasPermission` always denies | The default `DenyAllPermissionEvaluator` is still active | Declare your own `PermissionEvaluator` |
| Strategy pods exist without `@EnableMethodSecurity` | Only the metadata source and the interceptors are pruned | Expected; they enforce nothing on their own |

For the chain internals see [The security filter chain](./filter-chain.md) and
[Filter ordering](./filter-ordering.md); for the DSL see
[The HTTP security DSL](./http-security-dsl.md). The decision model is in
[Authorization](../authorization.md), and the method layer is in
[Method security](../method-security.md).
