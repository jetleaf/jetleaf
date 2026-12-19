# ADR-004: Pod identity and annotation normalization

- Status: Accepted
- Date: 2026-12-19
- Applies to: `jetleaf_data_proxy` Stage B

## Context

A repository contract may carry `@Repository`, `@Component`, `@Service`,
`@Named`, `@Scope`, `@Lazy`, `@Primary`, `@Profile`, conditional annotations and
qualifiers. The contract itself is abstract and can never be an instantiable
pod. Annotation values must be read through resolved constants rather than
source-text regular expressions.

## Decision

1. The **contract is the logical pod identity**. Exactly one generated
   definition represents it. The abstract/interface contract is never
   registered as an instantiable pod, even when annotated.
2. Pod name precedence follows the registry:
   `@Named` value, then an explicit `@Repository` / `@Component` / `@Service`
   value, then `camelCase(contractName)`.
3. The generated type carries a normalized `@Repository('<resolvedName>')`.
   Other stereotype annotations are dropped after normalization. Conflicting
   explicit names are an error.
4. Non-stereotype class annotations are applied by semantic category, not copied
   blindly: scope, lazy, primary, profile, conditions, qualifiers, lifecycle and
   transaction metadata are preserved. Configuration-like annotations on a
   repository contract are rejected.
5. Annotation values must be compile-time constants. A non-constant value is a
   diagnostic, not a guess.
6. `@PostConstruct` / `@PreDestroy` on query methods are rejected: copying them
   would make the container invoke a query during lifecycle.

## Consequences

- The generator needs the resolved annotation model, not just AST text.
- `@Repository("userRepository")`, `@Repository(value: ...)` and
  `@Repository(name: ...)` all produce the same identity.
- `@Scope('prototype')`, `@Lazy`, `@Primary` and conditionals behave as on
  ordinary pods.

## Alternatives considered

- **Register the annotated contract directly.** Rejected: it is abstract and
  violates the non-instantiable rule.
- **Copy all annotations verbatim.** Rejected: it can duplicate stereotypes and
  move lifecycle annotations onto query methods.

## Evidence required

- Registry tests for naming precedence, qualifiers, scope, profile, primary and
  one-definition-per-contract.
- Diagnostic test for a non-constant annotation value.
