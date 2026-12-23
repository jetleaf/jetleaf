# Jetleaf Dart code guide

Rules for writing and reviewing Dart code in this repository. They come from
the corrections made while splitting and hardening the data packages and apply
to every package under `packages/` and `libraries/`.

## 1. Scope and ownership

- Change only the files the task names or the package you own. An unrelated
  cleanup is a defect, not a bonus.
- If you find a problem outside your scope, report it with file and line. Do
  not silently edit another agent's or package's files.
- When several people or agents work at once, assign disjoint file ownership.
  Two agents must never edit the same file in parallel.

## 2. Package boundaries

- A package owns one layer. Dependencies point one way only:

  ```text
  jetleaf_data_mongo  -> jetleaf_data -> jetleaf_core
  jetleaf_data_sql    -> jetleaf_data -> jetleaf_core
  ```

- Core contains contracts and engine-agnostic runtime. It contains no concrete
  SQL dialect, Mongo dialect, Mongo template, SQL migration implementation or
  engine-specific auto-configuration.
- An engine package contains its dialect, rendering, template, engine-specific
  migrations and engine-specific auto-configuration.
- A driver package contains `DatabaseClient` implementations and connection
  lifecycle. A dialect package must not depend on a driver.
- Never create a dependency from core to an engine package, or from one engine
  to another engine.

## 3. Core abstractions and hierarchy

Follow the style of `libraries/jetleaf_core/lib/src/pod/`:

- Define a small contract first, then a concrete default implementation, then
  engine-specific implementations.
- Use `abstract`, `abstract interface`, `base`, `final` and `sealed` deliberately.
- Put shared behavior in an abstract base; put policy in the implementation.
- A class that exists only to forward another class is not an abstraction.
  Move its logic into the real abstraction or a meaningful subclass.
- Prefer composition over inheritance unless the subtype really is a kind of the
  parent.

## 4. Public API surface

- Every public declaration must have a reason to be public. If it is used by
  one file, make it private or move it into that file.
- No public top-level variable, function, typedef or helper class that exists
  only to be called from one place.
- No public "bridge" library that only re-exports another library. Import the
  real owner directly.
- Public barrels are the exception: a `lib/*.dart` library may exist to group
  exports, but its documentation must say what it exports and why.
- Keep extension points public when users or engines are expected to implement
  them: `DataConfigurer`, `DialectContributor`, `RepositoryContextParticipant`,
  `MigrationPlatform`, repository contracts, mapping contracts.
- Static fields and variables use `SCREAMING_CAPS` (upper snake case), whether
  they are `const`, `final` or mutable: `static const String FILTER_CHAIN = ...`,
  `static final Map<String, Pod> PODS = ...`. This applies to every static
  member of a class, mixin or extension. Instance fields keep `lowerCamelCase`.
- Prefer method-style accessors over getters and setters, and do not name them
  with a `get`/`set` prefix: write `Security obtainSecurity()` and
  `void updateSecurity(Security value)` rather than `Security get security`,
  `getSecurity()` or `setSecurity(...)`. Choose a verb that describes the
  operation: `obtain`, `resolve`, `read`, `fetch`, `update`, `replace`.
  Keep a getter or setter only when it overrides a property declared by an
  implemented contract you do not own (a Dart core or dependency interface) or
  when Dart syntax requires a property. When a property is kept for contract
  compatibility, say so in its documentation.
- Use Jetleaf's vocabulary: `Pod`, `pod`, `Pods`, `pods`, `POD`, `PODS`. Never
  use `bean`, `Bean`, `beans`, `Beans`, `BEANS` or `BEAN` in identifiers,
  comments, examples or documentation. This includes the security expression
  syntax, which addresses container-managed objects with `@pod` references.

## 5. Exceptions

- Never throw Dart core exceptions or errors from Jetleaf code. This includes
  `FormatException`, `StateError`, `ArgumentError`, `RangeError`,
  `UnsupportedError`, `TypeError` and `Exception(...)`.
- Use the Jetleaf hierarchy instead:
  - `DataAccessException` for data-access failures.
  - `EntityMappingException` for mapping and metadata failures.
  - `QueryDerivationException` for invalid query shapes.
  - `MigrationException` for migration failures.
  - `IllegalStateException`, `IllegalArgumentException` and
    `UnsupportedOperationException` from `jetleaf_core` for state, argument and
    capability errors.
- If the hierarchy lacks a case, add a Jetleaf exception under
  `lib/src/exception/`, extending the nearest `DataAccessException` subtype.
- Wrap implicit Dart errors at API boundaries:

  ```dart
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException catch (error) {
    throw IllegalArgumentException('Expected JSON: $error');
  }
  ```

- Driver errors are translated through `DatabaseExceptionTranslator`, never
  leaked raw.
- Generated code follows the same rule. Do not emit `StateError` from a code
  generator.

## 6. Value semantics and mixins

- Use `EqualsAndHashCode` and `equalizedProperties` for value objects.
- Do not write `operator ==`, `hashCode` or `toString` by hand when the mixin
  can do it.
- Remove redundant manual `toString` overrides from classes that already use
  the mixin.
- Include every identity-defining field in `equalizedProperties`, in stable
  order.

## 7. Annotations

Use `package:meta` deliberately:

- `@internal` for implementation types and members that are not user API.
- `@protected` for members meant only for subclasses.
- `@visibleForTesting` only when a member exists solely for tests.
- Do not annotate public extension points as internal.
- When a member becomes internal, hide it from public barrels and update tests
  to use a public entry point.

## 8. Imports and exports

- Import from the owning public barrel, not `package:jetleaf_data/src/...`.
- No `implementation_imports` and no `invalid_use_of_internal_member` ignores.
  If a symbol is needed, export it from a public barrel.
- Keep imports minimal and explicit. Remove unused imports.
- License banners come first; imports follow.
- Each engine package has its own `jetleaf_data.dart` that re-exports
  `package:jetleaf_data/jetleaf_data.dart`, so users can import one package.

## 9. Dialects, drivers and auto-configuration

- Core code talks to `DatabaseDialect`, not `SqlDialect`, for generic behavior.
  Use capability methods (`getPlaceholder`, `getQualifiedTable`,
  `isRelational`, `renderQuery`) instead of `is SqlDialect` checks.
- Engine-specific SQL rendering belongs in the SQL package.
- Engine-specific document rendering belongs in the Mongo package.
- A `MigrationPlatform` is the seam for engine-specific migration history,
  locks, generation and SQL initialization.
- Auto-configuration classes must not carry a class-level
  `@ConditionalOn...` annotation if they must exist in the AOT registry.
  The AOT pod writer deliberately skips conditional classes. Put conditions on
  the individual `@Pod` methods instead.
- Every package that contributes auto-configuration needs its own
  `resources/meta_config/resource_configure.yaml`.
- Register package names from the package that owns them through
  `DataPackageNames.register`, never by editing core for every new package.

## 10. Entity mapping and schema

- Relationship fields are not scalar columns. A to-one owning association
  contributes a foreign-key column; a to-many association contributes a join
  table or element-collection table.
- Synthetic columns must be represented consistently in DDL, insert/update
  statements and parameter binding.
- Discriminators: single-table hierarchies share the root table, store a
  discriminator and hydrate the concrete subtype. Do not filter the root query
  by discriminator.
- Do not normalize a driver key such as `_id` onto an entity `id` column when
  both are present. Prefer exact names before normalized fallbacks.
- Validate schema modes: `validate` must never execute DDL.
- Document the storage strategy honestly. If joined inheritance is currently
  read through a hierarchy union rather than normalized joins, say so.

## 11. Repositories, queries and persistence

- Repository code must be engine-neutral. Push engine syntax into dialects.
- Use `RepositoryMetadata`/`EntityMetadata` for property and column lookup; do
  not hard-code table or column names.
- Relationship handling must use `RelationshipMetadata`, not `dynamic`.
- Placeholder generation comes from the dialect's parameter style. Never
  hard-code `?` in a path that may run on a dollar-numbered engine.
- Quoted identifiers and `::casts` are not named parameters.
- Collection synchronization must be delta-based in a unit of work: track
  additions, removals and updates. Delete-all-and-reinsert is only a direct-save
  fallback and must be documented.
- Do not treat an assigned identifier as proof that an entity exists. Use
  `Persistable.isNew` when the entity can answer it.
- Flush must process the whole persistence context, not just the repository's
  own entity type, or cascade work will never be written.

## 12. Transactions and resources

- A pooled client that begins a transaction must hold one lease until commit or
  rollback. Do not no-op transaction methods.
- Reads inside a write transaction go to the primary connection.
- Enforce timeouts at statement boundaries and before commit. Document that an
  in-flight driver call cannot be cancelled without driver support.
- XA resources are started and ended by the transaction manager, not the caller.
- Always release leases in `finally`.
- Never swallow a rollback or cleanup failure; preserve the original error when
  it is the meaningful one.

## 13. Async, generics and casts

- Await every future whose completion matters.
- Do not use `as` casts that can leak `TypeError` across an API boundary. Catch
  and translate, or accept `Object?` and validate.
- Avoid `dynamic` when a real type exists. If a proxy forces erasure, keep the
  dynamic boundary small and reify results through a typed factory on the
  metadata object.
- Reified collections matter: `List<dynamic>` is not a `List<Entity>`. Use the
  runtime type reifier rather than casting a list.

## 14. Documentation

- Follow `doc_guide.md` for every source file.
- A constructor with nothing beyond the type uses
  `{@macro <type_template>}`. Give it its own template only for a distinct
  contract: parameters, defaults, validation, side effects, copying rules or
  named variants.
- Do not document `@override` members.
- Every `[reference]` must resolve. If a type moved to another package, use a
  code span rather than a broken link.
- Keep examples compiling and accurate against the current API.
- When a limitation is fixed, update the prose, skip and parity check together.

## 15. Tests and sample apps

- Tests must assert intended behavior, not preserve a bug. When a framework bug
  is fixed, update the test that expected the bug.
- Do not call `@internal` or `@protected` members from sample apps. Use the
  public API.
- A sample app is an integration test: it must run, print a parity summary and
  exit non-zero on failure.
- Keep skips honest and specific. A skip must name the engine limitation, not a
  vague "known framework bug" that has already been fixed.
- Test file-by-file when the generated test registry has cross-file name
  collisions.
- Use the workspace package config; do not rely on a global snapshot.

## 16. Build and generated registries

- Build with the workspace tool:

  ```bash
  dart run jetleaf_tools:jl build --root sample_projects/<app>
  dart run jetleaf_tools:jl build --root packages/jetleaf_data --test
  ```

- Do not use the global `jl` snapshot: it can be built against different
  package versions and produce incompatible generated registries.
- Rebuild after changing annotations, constructors, pods, exports or package
  boundaries.
- Generated `_jetleaf` files are not edited by hand.
- Kill stale `jl dev`/build processes before concluding a build is hung.

## 17. Verification checklist

Before reporting a code change as done:

1. `dart analyze` is clean for the changed package, its tests and the sample app.
2. No non-Jetleaf exception is thrown or leaked in the changed path.
3. No manual `==`, `hashCode` or `toString` was added.
4. Public API additions are justified; single-use helpers are private.
5. Imports are direct, minimal and free of implementation imports.
6. `@internal`/`@protected` are correct and barrels hide internal types.
7. Documentation follows `doc_guide.md`.
8. The relevant tests pass and the sample app runs.
9. Any remaining limitation is documented with the exact reason, not hidden.
