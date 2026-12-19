# ADR-003: Contract-type injection

- Status: Accepted
- Date: 2026-12-19
- Applies to: `jetleaf_data_proxy` Stage B

## Context

The generated implementation is a concrete class registered as a pod. Users
inject by the contract type (`Class<UserRepository>()`). Pod lookup uses
`cls == type || cls.isSubclassOf(type) || type.isAssignableFrom(cls) ||
type.isInstance(cls)`. Whether `isSubclassOf` / `isAssignableFrom` cover
`implements` in the AOT registry must not be left to chance.

## Decision

1. Register exactly one definition per repository contract, constructed as the
   generated concrete type.
2. Explicitly expose the user contract (and inherited repository interfaces) as
   assignable/exposed types on that definition. Do not rely on reflection
   assignability alone.
3. Keep an assignability integration test; if it passes, the explicit exposure
   may be simplified later, but the explicit path is the contract.

## Consequences

- The AOT pod/type registry API may need an exposed-types concept.
- Injection by contract type and qualifier is deterministic in AOT builds.
- Duplicate definitions for the same contract are a build error
  (`JDR401`).

## Alternatives considered

- **Rely on `implements` assignability.** Rejected as the primary mechanism
  because it is unverified and registry-dependent.
- **Register the contract as an alias pod.** Rejected: it creates two
  definitions for one logical repository.

## Evidence required

- Pod test resolving by `Class<UserRepository>()` in a real AOT registry.
- Test with a qualifier and with two candidate implementations (`@Primary`).
