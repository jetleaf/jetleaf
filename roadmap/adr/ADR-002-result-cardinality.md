# ADR-002: Result cardinality ownership

- Status: Accepted
- Date: 2026-12-19
- Applies to: `jetleaf_data_proxy` Stage B

## Context

Generated and hand-written repositories must behave identically. Today the
dynamic path can return `null` for a single-result query with no rows, even
when the declared return type is non-nullable. Generated code cannot fix that
by casting or defaulting without diverging from the hand-written path.

## Decision

Cardinality and shape semantics are owned by the **shared executor/result
adapter**, not by generated method bodies.

| Declared category | Behaviour |
| --- | --- |
| Nullable single | Zero rows -> `null`; more than one row -> non-unique result exception. |
| Required single | Zero rows -> `EmptyResultException`; more than one row -> `NonUniqueResultException`. |
| Collection | Empty result -> empty collection; ordering follows the query. |
| Page / slice | Explicit page execution path with count and pageable metadata. |
| Count / exists | Exact conversion; no silent zero/false fallback for an invalid executor result. |
| Modification | Affected-row count or `void`, per declaration. |

Generated methods call `query()` with the declared type and perform no casts,
defaults, or shape guessing.

## Consequences

- `DefaultRepositoryExecutor` (and its result adapter) change for required
  singles. This is a behaviour change for existing hand-written repositories
  and must be documented and tested.
- Generated code stays simple and cannot mask executor bugs.
- The change lands before or with the first generated repository, so parity is
  established from the start.

## Alternatives considered

- **Generate `(await query<T>()) as T`.** Rejected: it turns an empty result
  into a cast error and still diverges from hand-written behaviour.
- **Generate `?? default` for counts and booleans.** Rejected: it hides invalid
  executor results.

## Evidence required

- Executor tests for zero, one and many rows across nullable, required,
  collection, count, exists and modifying results.
- The same corpus executed through a hand-written and a generated repository.
