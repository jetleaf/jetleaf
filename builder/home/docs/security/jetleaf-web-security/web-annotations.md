---
title: Web security annotations
description: EnableWebSecurity and EnableMethodSecurity, where they are read, and the debug switch.
---

# Web security annotations

Two annotations opt a Jetleaf application into security: `@EnableWebSecurity`
for the web layer and `@EnableMethodSecurity` for guarded pod methods. This page
covers what each one declares, where the framework reads it, and how a
declaration on the entry application outranks one on a configuration class. It
is for developers wiring security and for anyone whose guards or filters do not
run as expected.

## EnableWebSecurity

`@EnableWebSecurity()` marks a class as the web security entry point. It targets
classes only and carries a single field, `debug`.

```dart title="lib/security/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..csrf((csrf) => csrf.disable())
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/api/public/**']).permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

The annotation is a marker. The web security pods — the filter-chain proxy, a
default chain, the entry point, the denial handler, the context repository and
the exception resolver — are registered by `WebSecurityAutoConfiguration`, an
`@AutoConfiguration` class. Its defaults are guarded only by
`@ConditionalOnMissingPod`, so your own `SecurityFilterChain` pod replaces the
default chain. Nothing in the auto-configuration checks for
`@EnableWebSecurity`, so adding or removing the annotation does not change which
web security pods exist. The [HttpSecurity DSL](./http-security-dsl.md) page
covers the chain itself.

### debug

`debug` is a `bool` that defaults to `false`.

| Field | Type | Default | Effect |
| --- | --- | --- | --- |
| `debug` | `bool` | `false` | Stored on the annotation and used for equality only. |

Two `EnableWebSecurity` annotations are equal when their `debug` values match,
because `equalizedProperties()` returns `[runtimeType, debug]`.

### Where it is read

No runtime code in `jetleaf_web_security` or `jetleaf_security` reads
`EnableWebSecurity` or its `debug` field. The generated reflection registries
register the type, the `debug` field and its members, so application code can
query it through `Class.getAnnotation`, but the framework never does. Outside
those registries and the annotation's own unit test, the only references are
documentation comments.

## EnableMethodSecurity

`@EnableMethodSecurity(...)` turns method-security interception on. It targets
classes only. When an applicable declaration exists, the method-security
interceptors stay registered and guard annotated pod methods; without one, all
of them are removed and every guard is ignored. The guards themselves are
described in
[Method security annotations](../jetleaf-security/method-security-annotations.md).

### Every flag

| Flag | Default | Family it enables |
| --- | --- | --- |
| `prePostEnabled` | `true` | `@PreAuthorize`, `@PostAuthorize`; also required by `@PreFilter` and `@PostFilter` |
| `securedEnabled` | `false` | `@Secured` |
| `jsr250Enabled` | `false` | `@RolesAllowed` |
| `filterEnabled` | `true` | `@PreFilter`, `@PostFilter`, together with `prePostEnabled` |
| `authorizeReturnObjectEnabled` | `true` | `@AuthorizeReturnObject` |

The defaults are exactly `const EnableMethodSecurity()`. Filtering is
expression-based, so a filter-only configuration is inert: `@PreFilter` and
`@PostFilter` run only when `prePostEnabled` and `filterEnabled` are both true.
Equality is based on every switch.

```dart title="lib/reports/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './report_store.dart';

@Service()
class ReportService {
  ReportService(this._store);

  final ReportStore _store;

  @PreAuthorize("hasAuthority('report:read')")
  Future<Report?> load(String id) => _store.find(id);

  @Secured(['ROLE_REPORTER'])
  List<String> availableRoles() => const ['REPORTER', 'AUDITOR'];
}
```

`Report` and `ReportStore` are the application's own classes, not part of
Jetleaf.

### Where it is read

Two framework types read the annotation.

- `MethodSecurityEnablementPodFactoryPostProcessor`, a
  `PodFactoryPostProcessor`, runs before pods are instantiated. It checks the
  entry application class first, then every registered pod definition type in
  registration order, and stops at the first declaration it finds. It then
  removes the pods that no enabled family needs: the before-invocation
  interceptor stays while `prePostEnabled`, `securedEnabled` or `jsr250Enabled`
  is true; the after-returning interceptor stays while `prePostEnabled` or
  `authorizeReturnObjectEnabled` is true; and the metadata source is removed
  only when both interceptors are removed.
- `EnablementAwareMethodSecurityMetadataSource` filters each method's
  attributes through the switches. It reads the annotation from the entry
  application class only, keeps `const EnableMethodSecurity()` as its default,
  caches results per declaring class and method, and clears that cache whenever
  the enablement changes.

`MethodSecurityAutoConfiguration` registers the post-processor as a pod, and
`MethodSecurityDiscovery.findOnClass` is the shared lookup: it reads a direct
or inherited declaration first, then walks meta-annotations. A composed
annotation such as `@AdminMethodSecurity` therefore counts as a declaration.

## Entry application vs configuration class

The entry application is the object you pass to `JetleafApplication.run`. A
configuration class is an ordinary pod definition annotated with
`@Configuration`. Both are inspected, in this order:

1. The entry application class.
2. Each registered pod definition type, in registration order. Configuration
   classes, components and services are all in this list.

The first declaration wins. The entry application therefore outranks every
configuration class, and among configuration classes the earliest registered
one wins. Switches from several declarations are never merged: the winning
annotation is applied whole.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web_security/annotation.dart';

@EnableWebSecurity()
@EnableMethodSecurity(securedEnabled: true)
@JetleafApplicationStarter()
class ReportsApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(ReportsApplication(), args);
}
```

```dart title="lib/security/audit_scope.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';

@EnableMethodSecurity(jsr250Enabled: true)
@Component()
class AuditScope {
  AuditScope(this.roleHierarchy);

  final RoleHierarchy roleHierarchy;
}
```

Here the entry application adds `securedEnabled: true` and the component adds
`jsr250Enabled: true`. The effective enablement is the entry declaration alone:
`securedEnabled` is true and `jsr250Enabled` stays false.

:::caution
Because the metadata source reads only the entry application, a declaration
that lives only on a configuration class or component still prunes pods in the
post-processor, but the metadata source keeps its defaults. For example, a
`@Secured` guard would be kept alive by the post-processor and then filtered out
by the metadata source. Declare `@EnableMethodSecurity` on the entry application
when the switches must govern both readers.
:::

## Debug diagnostics

```dart title="lib/security/web_security_debug_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity(debug: true)
class WebSecurityDebugConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

:::warning
`@EnableWebSecurity(debug: true)` produces no output and changes no filter
behavior. The `debug` flag is not wired to the filter chain, the proxy, any
configurer or any logging call.
:::

To inspect a chain, read its public `filters` list, which is sorted by
`SecurityFilter.order`, and print each filter's order and type. This is an
application helper, not Jetleaf API:

```dart title="lib/security/chain_report.dart"
import 'package:jetleaf_web_security/filter.dart';

void printChain(SecurityFilterChain chain) {
  for (final filter in chain.filters) {
    print('${filter.order.toString().padLeft(4)} ${filter.runtimeType}');
  }
}
```

The [filter ordering](./filter-ordering.md) page explains what each position
means, and the [security filter chain](./filter-chain.md) page explains how a
chain is selected.
