# ADR-005: Descriptor versioning

- Status: Accepted
- Date: 2026-12-19
- Applies to: `jetleaf_data_proxy` Stage B

## Context

Generated descriptors and the runtime that consumes them can drift: a stale
`_jetleaf` artifact may be loaded against a newer `jetleaf_data`, producing
confusing reflection or binding failures. `JDR501` already reserves a
diagnostic for this.

## Decision

1. The runtime defines `GeneratedRepositoryDescriptor.currentVersion` as an
   integer constant in `jetleaf_data`.
2. Every generated descriptor carries `descriptorVersion` and
   `generatorVersion` constants.
3. Pod construction validates
   `descriptor.descriptorVersion == GeneratedRepositoryDescriptor.currentVersion`.
   A mismatch throws `RepositoryMetadataVersionException` with a message that
   names both versions and instructs the user to run `jl build`.
4. The generator also checks its own expected runtime version when generating
   and fails the build on mismatch rather than emitting an incompatible file.
5. The AOT integration test asserts that the version check is reachable and
   that a deliberately stale descriptor fails with the documented error.

## Consequences

- Generated artifacts must be regenerated when the descriptor schema changes.
- The manifest records the descriptor and generator versions for incremental
  builds.
- The version check is a runtime guard, not a substitute for rebuilding.

## Alternatives considered

- **No versioning, rely on build freshness.** Rejected: stale artifacts are a
  known failure mode in incremental and mixed-mode builds.
- **Hash the descriptor contents.** Rejected for now: a monotonic schema
  version is simpler to reason about and to document.

## Evidence required

- Runtime test for a matching and a mismatching descriptor.
- Generator test proving an incompatible runtime version fails the build.
