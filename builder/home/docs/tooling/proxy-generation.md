---
title: Proxy generation
description: "How Jetleaf turns annotated pods into interception proxies: which declarations qualify, what the generated class looks like, and why advice sometimes does not run."
---

# Proxy generation

Method-level features, including `@Transactional`, `@PreAuthorize`, `@Cacheable`, `@Retryable`, `@RateLimit` and `@Scheduled`, are not implemented by the method itself. The container hands out a generated wrapper instead. The wrapper applies the advice around the real call.

This page explains the mechanism and the rules a class must satisfy to get a proxy.

## Which declarations are proxied

The generator looks at stereotype-annotated components in the application's own package (`@Service`, `@Repository`, `@RestController`, `@Controller`, `@Configuration`, and custom stereotypes). A class that is not a pod is never proxied.

For each candidate, the proxy is written to `lib/_jetleaf/proxies/`, mirroring the source path:

```text
lib/service/audit_service.dart
  -> lib/_jetleaf/proxies/service/audit_service_audit_service.proxy.dart
```

The proxy name is `$$JLInterfaced$$<ClassName>`.

## What the generated class looks like

Given a service:

```dart title="lib/service/audit_service.dart"
@Service()
class AuditService {
  final Pool<void> _pool;

  const AuditService(this._pool);

  Future<int> record(AuditRequest request) async {
    // insert and return the generated id
  }
}
```

The generator writes a class that implements the service, holds a delegate and routes interceptable calls through `Interceptable.when`:

```dart title="lib/_jetleaf/proxies/service/audit_service_audit_service.proxy.dart"
final class $$JLInterfaced$$AuditService
    with Interceptable
    implements AuditService, ClassGettable<AuditService> {
  final AuditService delegate;

  $$JLInterfaced$$AuditService(this.delegate);

  static Class<AuditService> getRealClass() => Class.fromQualifiedName(
        'package:my_app/service/audit_service.dart.AuditService',
      );

  @override
  Future<int> record(AuditRequest request) async {
    return when<int>(
      () async => delegate.record(request),
      delegate,
      'record',
      ExecutableArgument.optional(positional: [request]),
      toClass(),
    );
  }

  @override
  Class<AuditService> toClass() => Class.fromQualifiedName(
        'package:my_app/service/audit_service.dart.AuditService',
      );
}
```

- `implements AuditService` is why the proxy needs the full public interface.
- `delegate` is the real pod.
- `Interceptable.when` hands the call to the interceptor pipeline.
- `ClassGettable` exposes runtime type metadata for diagnostics.

Only methods returning `Future` or `void` are interceptable. A synchronous non-void method is forwarded directly to the delegate and cannot receive advice.

## What makes a class proxyable

| Rule | Consequence |
| --- | --- |
| It is a stereotype-annotated pod | Otherwise nothing is generated |
| It is not `final`, `sealed`, `base` or `mixin class` | The proxy must implement it from another library |
| Every public inherited member is declared in scanned sources | Otherwise the proxy cannot implement it safely |
| Its supertypes can be resolved from scanned sources | Otherwise it is skipped with a warning |
| It does not already mix in or implement `Interceptable` | It needs no wrapper |

Members every Dart object has, such as `noSuchMethod`, `toString`, `hashCode`, `runtimeType` and `==`, are ignored. Private members are not part of the public interface.

An `interface class` is fine. It exists to be implemented. A `base class` is not, because Dart restricts implementation to its own library.

## Why a proxy is skipped

`jl build` reports a warning with the class name and the reason. The common ones:

| Warning or symptom | Cause | Fix |
| --- | --- | --- |
| Inherited members (unimplemented) | A supertype from another package declares public members | Re-declare them, extract an interface you own, or split the class |
| Unresolvable supertype | The supertype is outside the scanned sources | Restructure so the proxied class stands alone |
| No proxy emitted | `final`, `sealed`, `base` or `mixin class` | Remove the modifier |
| No proxy emitted | It already implements `Interceptable` | Nothing to do |
| Proxy exists but advice does not run | The feature is not enabled, or the build is stale | Add the `@Enable*` annotation and rebuild |
| Advice is skipped for one call | Self-invocation inside the same object | Call through the proxy from another pod |
| A method is never advised | It is synchronous and returns a value | Return `Future` if advice is needed |

## Data repository proxies

The build also generates implementations for declarative data repository contracts. These are a different family from interception proxies:

- they are not wrappers around a delegate; they are the implementation,
- they extend a Jetleaf repository base (or the abstract contract) and implement the user contract,
- they route query methods through the repository executor,
- they are written to `lib/_jetleaf/proxies/data/` and recorded in `.jetleaf/proxy/repository_manifest.json`.

```dart title="lib/user_repository.dart"
@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, int> {
  Future<User?> findByEmail(String email);
}
```

See [Repositories](../data/repositories.md) for the contract rules, result shapes, projections, fragments and validation.

## Generating and inspecting

`jl build` writes proxies as part of a full build. `jl proxy` runs only the proxy pass for both families (interception and data repositories), which is useful when you want to inspect or diff them:

```bash title="terminal"
jl proxy --verbose
ls lib/_jetleaf/proxies/
```

Never edit generated proxies. They are deleted and rewritten on each run.

## Where to go next

- [AOT compilation](../core-concepts/aot.md) for how generated code is registered.
- [Method security](../security/method-security.md) for the security advice.
- [Transactions](../data/transactions.md) for the transactional interceptor.
- [Annotation-driven features](../ecosystem/index.md) for `@Enable*` activation.
