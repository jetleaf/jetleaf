---
title: How method security is intercepted
description: Metadata discovery, before and after interceptors, argument binding and the proxy rules that gate a check.
---

# How method security is intercepted

A method guard is advice, not code inside your method. The container hands out a
generated proxy in place of your object, and the authorization check runs in that
proxy's interceptor chain. This page follows one annotated call through that
path. It is for developers who have method security enabled and need to know why
a guard runs, in which order, or not at all.

## Proxies and AOT

Method security depends on the proxy being the object callers receive. When a
stereotype-annotated class is proxied, `jl build` writes a wrapper named
`$$JLInterfaced$$<ClassName>`. The wrapper implements your class, holds the real
instance as a `delegate`, and routes each interceptable method through
`Interceptable.when`:

```dart title="lib/_jetleaf/proxies/report_service_report_service.proxy.dart"
return when<Report?>(
  () async => delegate.load(id),
  delegate,
  'load',
  ExecutableArgument.optional(positional: [id]),
  _class,
);
```

`when` passes the call to the `MethodInterceptorDispatcher` assigned to the
proxy's `support` field. The dispatcher resolves the real class and method,
wraps the call in a `SimpleMethodInvocation`, and runs the interceptor chain.
At pod initialization, `DefaultMethodInterceptor` finds the generated proxy
class among the pod class's subclasses, constructs it with the pod as delegate,
and returns the proxy as the pod. The proxy is the boundary: a call that does not
enter it is never checked.

### Proxyable classes

The proxy generator only emits a wrapper when all of these hold:

| Rule | Consequence when it fails |
| --- | --- |
| The class carries a proxy stereotype (`@Service`, `@Repository`, `@Component`, `@Configuration`, `@Controller`, `@RestController`, `@Pod`, and similar) | No proxy is generated |
| The class is not private, `final`, `sealed` or a `mixin class` | The proxy cannot implement it from another library, so it is skipped |
| The class does not already use `Interceptable` | The wrapper would add nothing |
| The class has instance members | Nothing to intercept |
| Every public inherited member is declared in scanned sources | The proxy cannot re-implement it safely, so the class is skipped with a warning |
| Every supertype can be resolved from scanned sources | The class is skipped with a warning |

An `interface class` is proxyable because it exists to be implemented. A class
that is skipped still starts as a pod; the difference is that its guards never
run.

Only methods returning `void`, `Future`, `Future<T>`, `FutureOr` or
`FutureOr<T>` are routed through `when`. A synchronous method with a non-void
return is forwarded straight to the delegate, so an annotation on it has no
effect.

```dart title="lib/report_store.dart"
class Report {
  Report({required this.id, required this.owner});

  final String id;
  final String owner;
}

/// Application class, not part of Jetleaf.
class ReportStore {
  final List<Report> _reports = [];

  Future<Report?> find(String id) async {
    for (final report in _reports) {
      if (report.id == id) return report;
    }
    return null;
  }

  Future<List<Report>> all() async => [..._reports];

  Future<List<Report>> ownedBy(String owner) async =>
      _reports.where((report) => report.owner == owner).toList();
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

  @PreAuthorize("hasAuthority('report:read')")
  Future<Report?> load(String id) => _store.find(id);

  // Synchronous and non-void: forwarded to the delegate, never advised.
  String describe(Report report) => report.id;
}
```

:::warning
A `final` class is skipped by the proxy generator. `jl build` prints a skip
line, but the application starts normally and the annotation is ignored at
runtime. If a guard on a `final` class never fires, this is the first thing to
check.
:::

### Rebuild after annotations change

The proxy methods and the annotation metadata the framework reflects over are
generated at build time. After you add, remove, rename or move a security
annotation, run `jl build` again. A stale build keeps the old proxy method set
and the old metadata, so a newly annotated method can remain unguarded while
everything compiles. AOT applications embed the generated registrar, so they
need the same rebuild before packaging.

## Metadata discovery

The interceptors do not read annotations directly. They ask a
`MethodSecurityMetadataSource` for the attributes of a method, both when
deciding whether to intercept and again while running the check.

Two sources are involved. `PrePostAnnotationSecurityMetadataSource` reads the
annotations, and `EnablementAwareMethodSecurityMetadataSource` wraps it and
filters the result through the `@EnableMethodSecurity` switches.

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

### Enablement-aware source

`EnablementAwareMethodSecurityMetadataSource` keeps an attribute only when its
family is enabled:

| Attribute | Required switch |
| --- | --- |
| `@PreAuthorize`, `@PostAuthorize` | `prePostEnabled` |
| `@PreFilter`, `@PostFilter` | `prePostEnabled` and `filterEnabled` |
| `@Secured` | `securedEnabled` |
| `@RolesAllowed` | `jsr250Enabled` |
| `@AuthorizeReturnObject` | `authorizeReturnObjectEnabled` |

Defaults come from `const EnableMethodSecurity()`: expression checks, filtering
and return-object checks are on; authority-list and role-list checks are off.

The source is `EntryApplicationAware`. `setEntryApplication` looks for
`@EnableMethodSecurity` on the entry class, including inherited and
meta-annotated declarations, and `updateEnablement` applies the result and
clears the cache. The post-processor that removes interceptor pods reads the
same annotation from the entry application first and then from registered pod
definition types. Put the annotation on the `@JetleafApplicationStarter()` class
so both readers agree on one declaration.

### Pre/post source

`PrePostAnnotationSecurityMetadataSource` resolves each supported annotation
type independently. For a given type it consults the method first: direct
annotations, meta-annotations, overridden methods, then implemented interface
methods. Only when the method declares nothing for that type does it consult
the declaring class, including superclasses and interfaces.

Two consequences follow:

- A method-level annotation wins over a class-level annotation of the same
  type. They are not combined.
- A method-level annotation does not cancel a class-level annotation of a
  different type. Both are collected and checked, so the checks combine with
  logical AND.

The fixed attribute order is `@PreAuthorize`, `@PostAuthorize`, `@PreFilter`,
`@PostFilter`, `@Secured`, `@RolesAllowed`, `@AuthorizeReturnObject`. Duplicate
attributes are checked independently.

```dart title="lib/report_audit_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
@Secured(['ROLE_AUDITOR'])
class ReportAuditService {
  ReportAuditService(this._store);

  final ReportStore _store;

  // A different annotation type: both the class @Secured and this
  // @PreAuthorize are enforced.
  @PreAuthorize("hasAuthority('report:export')")
  Future<List<Report>> export() => _store.all();
}
```

### Caching and declaring-class identity

Both sources cache attributes in a `Map<Class, Map<Method, List<Object>>>`. The
declaring class is part of the key because `Method` equality does not include
it: two classes with same-named, same-signature methods compare equal as
`Method` values. Keying by method alone would return one class's security
attributes for the other class's method.

`PrePostAnnotationSecurityMetadataSource` keeps a static cache shared by every
instance. It is cleared when `MaterializedLibrary.registrationVersion` changes,
which happens when the reflection runtime registers new declarations. The
enablement-aware source keeps an instance cache, cleared by
`updateEnablement` whenever the switches change.

## The interceptors

Two interceptors do the work, and both are pods created by
`MethodSecurityAutoConfiguration` behind `@ConditionalOnMissingPod`:

- `AuthorizationManagerBeforeMethodInterceptor` implements
  `MethodBeforeInterceptor`.
- `AuthorizationManagerAfterMethodInterceptor` implements
  `AfterReturningInterceptor`.

In the chain, every matching before-interceptor runs first. Then the method
proceeds, and every matching after-returning interceptor runs with the result.
If a before-interceptor throws, the method is never invoked and the
after-returning interceptors are skipped. After-throwing interceptors run on
error, and after-invocation interceptors run in a `finally` block.

### Before

`canIntercept` is true when the metadata contains `@PreAuthorize`, `@Secured`,
`@RolesAllowed` or `@PreFilter`. `beforeInvocation` builds a
`MethodAuthorizationContext` from the invocation and its bound arguments, then
walks the attributes in metadata order:

- `@PreFilter` checks every element of the target collection. Invocation
  arguments are immutable, so a rejected element denies the whole call.
- Every other attribute is mapped to an `AuthorizationManager` and checked
  against the authentication resolved from `SecurityContextHolder`.
- The first denial throws `AccessDeniedException`.

`@PostAuthorize`, `@PostFilter` and `@AuthorizeReturnObject` do not activate
this interceptor.

### After-returning

`canIntercept` is true when the metadata contains `@PostAuthorize`,
`@PostFilter` or `@AuthorizeReturnObject`. `afterReturning` builds a context that
includes the return value:

- `@PostAuthorize` is evaluated by the expression-backed manager against
  `returnObject`, `#arguments` and `authentication`.
- `@AuthorizeReturnObject` evaluates its expression against the returned object.
- `@PostFilter` filters the result. Mutable `List`, `Set` and `Map` results are
  filtered in place; other collections are replaced through
  `MethodInvocation.hijack` only when the filtered value is assignable to the
  declared return type. Otherwise the interceptor throws
  `IllegalArgumentException`.

A denial here throws `AccessDeniedException` instead of returning the value to
the caller. The method has already run, so its side effects are not undone.
Because this is an after-returning interceptor, it is skipped when the method
throws.

```dart title="lib/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
class ReportService {
  ReportService(this._store);

  final ReportStore _store;

  // Before the method: the caller must hold the authority.
  // After it returns: the result must belong to the caller.
  @PreAuthorize("hasAuthority('report:read')")
  @PostAuthorize("returnObject == null or returnObject.owner == authentication.name")
  Future<Report?> loadOwned(String id) => _store.find(id);
}
```

## Argument binding

Expressions refer to parameters by name, and the proxy only carries positional
and named values. `DefaultMethodSecurityArgumentResolver` bridges the two. It
pairs `Method.getParameters()` with the invocation's `ExecutableArgument`:

- Positional values are bound by position, named values by name.
- `@SecurityParameter('name')` renames the expression variable.
- `@AuthenticationPrincipal` binds the principal, or the `Authentication`
  itself when the parameter type is `Authentication`. An optional dotted
  `expression` is resolved against the value.
- `@CurrentSecurityContext` binds the zone-bound `SecurityContext`, with the
  same optional dotted path.
- An unsupplied optional positional parameter is bound to its default value, or
  to `null` when it has none.
- A named argument that matches no declared parameter is ignored.
- An unresolvable path segment throws `IllegalArgumentException` instead of
  yielding `null`.

The resolver returns a map keyed by expression names. The expression root then
merges `target` and `this` (the object the method was invoked on) and
`filterObject` during filtering; user arguments keep precedence over root values
with the same name.

```dart title="lib/report_access_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/core.dart';

import './report_store.dart';

@Service()
class ReportAccessService {
  ReportAccessService(this._store);

  final ReportStore _store;

  @PreAuthorize("#owner == authentication.name")
  Future<List<Report>> owned(
    @SecurityParameter('owner') String requestedBy,
    @AuthenticationPrincipal Authentication caller,
  ) => _store.ownedBy(requestedBy);

  Future<String?> contextName(
    @CurrentSecurityContext(expression: 'authentication')
    Authentication? actor,
  ) async => actor?.obtainName();
}
```

Applications replace the binder by declaring a `MethodSecurityArgumentResolver`
pod. The auto-configuration's default is `@ConditionalOnMissingPod`, so your pod
wins.

## The expression handler

`MethodSecurityExpressionHandler` is the evaluation strategy behind every
expression-based rule. It exposes `obtainParser()`,
`evaluate(expression, context)` and `filter(expression, context, elements)`.
The default is `MethodSecurityExpressionHandler.DEFAULT_HANDLER`, a
`DefaultMethodSecurityExpressionHandler` backed by `SecurityExpressionParser`.

Each evaluation receives a `MethodSecurityExpressionContext` carrying the
authentication, the bound arguments, the return object for post-checks, the
optional role hierarchy, the permission evaluator, the invocation target, named
pods, and the current filter object. The handler turns that into a
`MethodSecurityExpressionRoot` plus the argument map and delegates to the
parser. Because the parser resolves roots from that map, `target`, `this` and
`filterObject` need no grammar change.

`hasPermission(target, permission)` is backed by `PermissionEvaluator`. The
default `DenyAllPermissionEvaluator` denies every request, so an application that
uses `hasPermission` must supply its own evaluator.

```dart title="lib/method_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class MethodSecurityConfig {
  // Backs hasPermission(...) for every method-security expression.
  @Pod()
  PermissionEvaluator permissionEvaluator(AclService acls) =>
      AclPermissionEvaluator(aclService: acls);
}
```

```dart title="lib/report_service.dart"
// Inside ReportService, whose _store is a ReportStore.
@PreAuthorize("hasPermission(#id, 'read')")
Future<Report?> load(String id) => _store.find(id);
```

The handler, permission evaluator and argument resolver are separate
overridable pods. Replacing one strategy does not require replacing the
interceptors.

## Failure propagation

A before-check denial throws before the method body runs, so no side effect
happens. An after-check denial throws after the method ran, so the result is
withheld but the work is already done. Both surface as `AccessDeniedException`.

Other failures keep their own type:

| Failure | Source |
| --- | --- |
| `AccessDeniedException` | A denied before or after rule |
| `ParserException` | A malformed expression |
| `IllegalArgumentException` | A `@PreFilter` target that is not a collection, an unresolvable argument path, or a `@PostFilter` that cannot replace the result |
| The method's own exception | Propagated unchanged; after-returning checks are skipped |

In a web application, `AccessDeniedException` is translated to a `403` by the
access-denied handler and `AuthenticationException` to a `401` by the
authentication entry point. A `ParserException` is not a security exception, so
it surfaces as a server error.

```dart title="lib/report_facade.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';

import './report_service.dart';
import './report_store.dart';

@Service()
class ReportFacade {
  ReportFacade(this._reports);

  final ReportService _reports;

  Future<Report?> tryLoad(String id) async {
    try {
      return await _reports.loadOwned(id);
    } on AccessDeniedException {
      return null;
    }
  }
}
```

## Debugging a check that does not run

Start with the boundary: was the call made through the proxy? Then check that
the annotation family is enabled and that the metadata is current.

| Symptom | Cause | Fix |
| --- | --- | --- |
| No check on any method | The class was not proxied: `final`, `sealed`, `mixin class`, private, no proxy stereotype, inherited members not re-declared, or an unresolvable supertype | Make the class proxyable and run `jl build`; read its skip lines |
| No check after adding an annotation | Stale build | Run `jl build` again |
| No check on one call | Self-invocation inside the same object | Call through the proxy from another pod |
| No check on one method | A synchronous method with a non-void return | Return `Future<T>` or make it `void` |
| `@Secured` ignored | `securedEnabled` is false | Enable it |
| `@RolesAllowed` ignored | `jsr250Enabled` is false | Enable it |
| `@PreFilter` or `@PostFilter` ignored | `prePostEnabled` or `filterEnabled` is false | Enable both |
| Every family ignored | `@EnableMethodSecurity` is not on the entry application | Move it to the `@JetleafApplicationStarter()` class |
| Post-check never runs | The method threw | Handle the error, or move the rule before the method |
| A class-level rule seems missing on an inherited method | The method reports the superclass as its declaring class | Put the annotation on the declaring class or re-declare the method |

:::caution
Self-invocation is the most common silent bypass. Inside the object, `load(id)`
is a call on the delegate, not on the proxy, so the interceptor chain is never
entered. Move the guarded method to another pod, or call it through an injected
reference to the proxy.
:::

```dart title="lib/report_service.dart"
@Service()
class ReportService {
  ReportService(this._store);

  final ReportStore _store;

  @PreAuthorize("hasAuthority('report:read')")
  Future<Report?> load(String id) => _store.find(id);

  Future<void> archive(String id) async {
    // Self-invocation: the proxy is not in this path, so the
    // @PreAuthorize on load is not checked.
    await load(id);
  }
}
```

```dart title="lib/report_archive_service.dart"
import 'package:jetleaf/jetleaf.dart';

import './report_service.dart';

@Service()
class ReportArchiveService {
  ReportArchiveService(this._reports);

  final ReportService _reports;

  Future<void> archive(String id) async {
    // Calls the proxy: the @PreAuthorize on load runs.
    await _reports.load(id);
  }
}
```

For the annotations themselves, see
[Method security annotations](./method-security-annotations.md). For the
expression language, see [Expression language](./expression-language.md). For
the managers that make the decisions, see
[Authorization managers and decisions](./authorization-managers.md). For the
exception hierarchy, see [Security exceptions](./exceptions.md). For the wider
layer, see [Method security](../method-security.md) and
[Authorization](../authorization.md).
