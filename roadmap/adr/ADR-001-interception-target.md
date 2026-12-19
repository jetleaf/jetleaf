# ADR-001: Interception target and invocation binding

- Status: Accepted
- Date: 2026-12-19
- Applies to: `jetleaf_data_proxy` Stage B

## Context

`DefaultRepositoryExecutor` only runs when it can read a `MethodInvocation` from
`ZoneRepositoryInvocationHolder`. That zone value is written by
`RepositoryMethodInterceptor.aroundInvocation`, which is reached through
`Interceptable.when(...)`. A generated repository method that bypasses `when`
and calls a descriptor or the executor directly will therefore execute nothing.

`RepositoryMethodInterceptor.canIntercept` additionally checks
`method.getDeclaringClass().hasDirectAnnotation<Repository>()`.

## Decision

1. Every generated query method calls `when(...)`.
2. The `when` callback calls `query()` / `queryList()` / `querySet()` /
   `queryIterable()`. Descriptors are metadata only in the first increment; they
   are not a parallel dispatch path.
3. The `targetClass` passed to `when` is the **generated implementation class**,
   which carries the normalized `@Repository` annotation.
4. Method and parameter annotations are reproduced on the generated override so
   the executor sees `@Query`, `@Param`, `@Modifying` and related metadata.
5. A runtime metadata test must prove that `RepositoryMethodInterceptor` is
   selected and that the executor receives the expected method and arguments.

```dart
@override
Future<User?> findByEmail(String email) {
  return when<User?>(
    () => query<User?>(),
    this,
    'findByEmail',
    ExecutableArgument.optional(positional: [email]),
    _implClass,
  );
}
```

## Consequences

- The generated class must be `Interceptable` and must carry `@Repository`.
- Annotation copying is part of correctness, not cosmetics.
- If annotation visibility through the AOT registry proves unreliable, the
  fallback is to pass the contract as `targetClass` and require the contract to
  be annotated; that changes the pod metadata rules and must be recorded.

## Alternatives considered

- **Descriptor as the dispatch entry point.** Rejected for the first increment:
  it requires refactoring the executor away from the zone-based invocation.
- **Contract as `targetClass`.** Rejected as the default because an unannotated
  contract fails `canIntercept`; it remains the fallback when the contract is
  annotated.

## Evidence required

- AOT metadata test: generated override, declaring class, and annotations.
- Integration test: derived query, `@Query`, and `@Modifying` all execute.
