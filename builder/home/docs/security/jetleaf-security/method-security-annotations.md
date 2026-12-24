---
title: Method security annotations
description: Every method guard, what it reads, and the enablement flag that turns it on.
---

# Method security annotations

Method security guards a pod method with annotations: expressions, authority
lists, role lists, collection filters and a return-object check. This page covers
each annotation, the flag that enables it, and how discovery resolves class,
method, meta-annotation and inherited declarations. It is for application
developers who protect service methods and for anyone debugging a guard that
does not run.

## Enablement

`@EnableMethodSecurity` turns the method-security pods on. The annotation
targets classes only, and its switches decide which annotation families are
honoured.

### EnableMethodSecurity flags

| Flag | Default | Family it enables |
| --- | --- | --- |
| `prePostEnabled` | `true` | `@PreAuthorize`, `@PostAuthorize`; also required by `@PreFilter` and `@PostFilter` |
| `securedEnabled` | `false` | `@Secured` |
| `jsr250Enabled` | `false` | `@RolesAllowed` |
| `filterEnabled` | `true` | `@PreFilter`, `@PostFilter`, together with `prePostEnabled` |
| `authorizeReturnObjectEnabled` | `true` | `@AuthorizeReturnObject` |

The defaults are exactly `const EnableMethodSecurity()`: expression checks and
return-object checks are on, while authority-list, role-list and filtering are
narrowed by their companion flags. Filtering is expression-based, so
`@PreFilter` and `@PostFilter` run only when `prePostEnabled` **and**
`filterEnabled` are both true. A filter-only configuration is inert.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

@EnableMethodSecurity(
  prePostEnabled: true,
  securedEnabled: true,
  jsr250Enabled: true,
  filterEnabled: true,
  authorizeReturnObjectEnabled: true,
)
@JetleafApplicationStarter()
class ReportsApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(ReportsApplication(), args);
}
```

### Where it is read

Enablement is discovered in two places.

- `MethodSecurityEnablementPodFactoryPostProcessor` reads the annotation before
  pods are instantiated. It checks the entry application class first, then every
  registered pod definition type in registration order. A configuration class is
  an ordinary pod definition, so it is inspected too. The entry class wins when
  more than one type declares the annotation, and switches from several
  declarations are not merged.
- `EnablementAwareMethodSecurityMetadataSource` reads the annotation from the
  entry application class and filters each method's attributes through the
  switches. Its results are cached per declaring class and method, and the cache
  is cleared whenever the enablement changes.

The post-processor also removes pods that no enabled family needs:

- The before-invocation interceptor stays while `prePostEnabled`,
  `securedEnabled` or `jsr250Enabled` is true.
- The after-returning interceptor stays while `prePostEnabled` or
  `authorizeReturnObjectEnabled` is true.
- The metadata source is removed only when both interceptors are removed.

:::note
`@EnableMethodSecurity` is honoured when it is written directly, inherited from
a supertype, or reached through a meta-annotation. A composed annotation that
carries it counts as a declaration.
:::

Without an applicable declaration, all method-security pods are removed and
every guard on the page is ignored.

## Expression guards

Expression guards evaluate a small boolean language against the current
authentication, the named method arguments, and, after invocation, the return
value. The language itself is documented in
[Expression language](./expression-language.md).

The samples below share one running example. `Report` and `ReportStore` are the
example's own application classes, not part of Jetleaf.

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

  Future<void> removeAll(List<Report> reports) async =>
      _reports.removeWhere(reports.contains);
}
```

### PreAuthorize

`@PreAuthorize(expression)` runs before the method body. A false result throws
`AccessDeniedException` and the method never runs. It can target a method or a
class; on a class it applies to every method that does not declare its own
`@PreAuthorize`.

Use it when the decision depends only on the caller and the arguments.

```dart title="lib/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
class ReportService {
  ReportService(this._store);

  final ReportStore _store;

  @PreAuthorize("hasAuthority('report:read') and #id != null")
  Future<Report?> load(String id) => _store.find(id);
}
```

### PostAuthorize

`@PostAuthorize(expression)` runs after the method returns normally and sees
`returnObject`. Use it when the decision depends on what was loaded, such as
ownership. The method has already run, so it cannot prevent side effects. If the
method throws, the post-check is skipped and the exception propagates.

A `null` return is exposed as `null`, and a property path through it resolves to
`null` rather than throwing, so a null-sensitive expression should guard for it.

```dart title="lib/report_service.dart"
@PostAuthorize("returnObject == null or returnObject.owner == authentication.name")
Future<Report?> loadOwned(String id) => _store.find(id);
```

## Authority guards

Authority guards take a list of strings instead of an expression. Both require
an authenticated principal; a `null` or unauthenticated principal is denied, and
an empty list grants access to nobody.

### Secured

`@Secured([...])` grants access when the principal holds at least one listed
authority. Strings are compared verbatim, so a role must be written with its
`ROLE_` prefix when that is how it is granted. Enable it with
`securedEnabled: true`.

```dart title="lib/report_admin_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
class ReportAdminService {
  ReportAdminService(this._store);

  final ReportStore _store;

  @Secured(['ROLE_ADMIN', 'report:delete'])
  Future<void> purge(String id) async {
    final report = await _store.find(id);
    if (report != null) await _store.removeAll([report]);
  }
}
```

### RolesAllowed

`@RolesAllowed([...])` is the role-oriented form. Each name is normalized with a
`ROLE_` prefix when the prefix is absent, so `ADMIN` and `ROLE_ADMIN` are
equivalent. Enable it with `jsr250Enabled: true`.

```dart title="lib/report_audit_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
class ReportAuditService {
  ReportAuditService(this._store);

  final ReportStore _store;

  @RolesAllowed(['ADMIN', 'AUDITOR'])
  Future<List<Report>> auditTrail() => _store.all();
}
```

Both guards expand granted authorities through the configured `RoleHierarchy`
before matching.

## Collection guards

Collection guards evaluate an expression once per element with `filterObject`
bound to that element. They also see the method arguments and the current
authentication. Both need `prePostEnabled` and `filterEnabled`.

### PreFilter

`@PreFilter(expression, {filterTarget})` filters collection arguments before the
method runs. `filterTarget` names the parameter; when omitted, every collection
argument is filtered. The expression is evaluated per element.

In the interceptor pipeline the invocation arguments are immutable, so a
rejected element denies the whole call rather than being silently dropped. A
caller that owns the argument map can drop rejected elements first.

```dart title="lib/report_bulk_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
class ReportBulkService {
  ReportBulkService(this._store);

  final ReportStore _store;

  @PreFilter(
    "filterObject.owner == authentication.name",
    filterTarget: 'reports',
  )
  Future<void> removeOwned(List<Report> reports) => _store.removeAll(reports);
}
```

### PostFilter

`@PostFilter(expression)` filters the returned collection. In the interceptor,
mutable `List`, `Set` and `Map` results are filtered in place. Other collections
are replaced through the invocation's hijack only when the filtered value is
assignable to the declared return type; otherwise the interceptor throws
`IllegalArgumentException`. A non-collection return is an error.

```dart title="lib/report_bulk_service.dart"
@PostFilter("filterObject.owner == authentication.name")
Future<List<Report>> visibleReports() => _store.all();
```

## Return-object guard

### AuthorizeReturnObject

`@AuthorizeReturnObject(expression)` checks the object a method returns, with
`returnObject` bound to the result. It is a check, not a proxy: the returned
object is not wrapped, so later calls on it are not intercepted. Enable it with
`authorizeReturnObjectEnabled` (on by default) and note that it runs in the
after-returning interceptor.

```dart title="lib/report_detail_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
class ReportDetailService {
  ReportDetailService(this._store);

  final ReportStore _store;

  @AuthorizeReturnObject("returnObject.owner == authentication.name")
  Future<Report?> detail(String id) => _store.find(id);
}
```

## Argument annotations

Argument annotations change how a parameter is named and bound for the
expression language and for the intercepted invocation. The default binder is
`DefaultMethodSecurityArgumentResolver`; an application can replace it with a
`MethodSecurityArgumentResolver` pod.

### SecurityParameter

`@SecurityParameter('name')` renames a parameter for expressions. Parameter
names are already bound both as `#name` and `name`; the annotation exists for a
different, expression-friendly name or to avoid a collision with a root
variable. With no value, the source name is kept. The type is named
`SecurityParameter`; there is no `P` annotation in the package.

### AuthenticationPrincipal

`@AuthenticationPrincipal({expression})` binds the authenticated principal. If
the parameter type is `Authentication` or one of its subtypes, the authentication
token is bound instead. The optional `expression` is a dotted property path
resolved against the principal, such as `organization.id`; an unresolvable
segment throws `IllegalArgumentException` rather than yielding `null`.

### CurrentSecurityContext

`@CurrentSecurityContext({expression})` binds the zone-bound `SecurityContext`.
Its optional `expression` is resolved against the context, for example
`authentication` or `authentication.authorities`, with the same strict failure
on an unknown segment.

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

  Future<String?> describeContext(
    @CurrentSecurityContext(expression: 'authentication')
    Authentication? actor,
  ) async => actor?.obtainName();
}
```

## Class-level vs method-level

For each annotation type, discovery consults the method first: its direct
annotations, meta-annotations, overridden methods and implemented interface
methods. Only when the method declares nothing for that type is the declaring
class consulted, including its superclasses and interfaces.

That rule is per annotation type, and it has two consequences:

- A method-level annotation wins over a class-level annotation of the same
  type. They are not combined.
- A method-level annotation does not cancel class-level enforcement of a
  different type. Both attributes are collected and checked, so the checks
  combine with logical AND.

Attributes are evaluated in a fixed type order: `@PreAuthorize`,
`@PostAuthorize`, `@PreFilter`, `@PostFilter`, `@Secured`, `@RolesAllowed`,
`@AuthorizeReturnObject`. Duplicate attributes are checked independently.

```dart title="lib/audit_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
@Secured(['ROLE_AUDITOR'])
class AuditService {
  AuditService(this._store);

  final ReportStore _store;

  // Both the class @Secured and this @PreAuthorize are enforced.
  @PreAuthorize("hasAuthority('audit:export')")
  Future<List<Report>> export() => _store.all();

  // Only the class-level @Secured applies here.
  Future<List<Report>> history() => _store.all();
}
```

:::caution
A method inherited from a superclass may report the superclass as its declaring
class, so a class-level annotation on the subclass may not apply to it. Put the
annotation on the declaring class or re-declare the method.
:::

## Meta-annotations and inheritance

A security annotation does not have to be written directly. Discovery resolves
it through a meta-annotation declared on another annotation class, and it walks
the method hierarchy and the class hierarchy.

The resolution rules are:

- A direct annotation wins over a meta-annotation of the same type.
- For a class, `getAnnotation` walks superclasses and interfaces before the
  meta-annotation search starts.
- For a method, the walk covers the method itself, superclass declarations,
  implemented interfaces and mixins.
- The meta-annotation walk tracks visited annotation types, so a cycle such as
  an annotation annotated with itself terminates.

```dart title="lib/admin_only.dart"
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_security/annotation.dart';

@PreAuthorize("hasRole('ADMIN')")
@Target({TargetKind.method, TargetKind.classType})
final class AdminOnly extends ReflectableAnnotation with EqualsAndHashCode {
  const AdminOnly();

  @override
  Type get annotationType => AdminOnly;

  @override
  List<Object?> equalizedProperties() => const [];
}
```

The composed annotation must be visible to reflection, so run `jl build` after
you add it.

```dart title="lib/report_admin.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './admin_only.dart';
import './report_store.dart';

abstract interface class ReportAdminContract {
  @PreAuthorize("hasAuthority('report:read')")
  Future<List<Report>> history();
}

@Service()
class ReportAdmin implements ReportAdminContract {
  ReportAdmin(this._store);

  final ReportStore _store;

  @AdminOnly()
  Future<void> purge(String id) async {
    final report = await _store.find(id);
    if (report != null) await _store.removeAll([report]);
  }

  @override
  Future<List<Report>> history() => _store.all();
}
```

`purge` is guarded by the `@PreAuthorize` carried on `@AdminOnly`. `history`
declares nothing itself, so discovery finds the `@PreAuthorize` on the
implemented interface method.

For the expression roots and functions these annotations use, see
[Expression language](./expression-language.md). For the managers behind them,
see [Authorization managers and decisions](./authorization-managers.md). For the
wider layer, see [Method security](../method-security.md) and
[Authorization](../authorization.md).
