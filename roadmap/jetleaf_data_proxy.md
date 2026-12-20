# `jetleaf_data_proxy`: Declarative Repository Proxies

> **Spring Data level repository abstraction for Jetleaf, implemented with Dart aware AOT generation.**  
> Status: Proposed architecture and capability target  
> Runtime: `packages/jetleaf_data`  
> Generation and registration: `libraries/jetleaf_tools`  
> Reference point: Spring Data Commons and the repository features supported by Jetleaf stores

---

## 1. Summary

**Goal:** generate AOT-safe repository implementations with Spring Data level behavior, using Jetleaf's shared query and execution engine.

**Non-goals:** reactive repository APIs, automatic REST exposure, routing one repository contract across multiple stores, distributed transactions, and reproducing every Spring Data store module. These need separate designs.

**Walking skeleton:** one `abstract interface` repository extending `JetleafRepository`, one derived method, one `@Query`, one `@Modifying`, SQLite, one generated pod injected by contract, then compile and execute through the generated AOT registry. This proves the full vertical path; it does not cap the parity target.

**Top risks:** preserving invocation context and interception; satisfying Dart interface members including CRUD; AOT discovery and generated type registration; consistent results for generated and hand-written repositories; differences among SQL and document stores.

## 2. Goal and parity contract

Jetleaf repository contracts should describe *what* data access a component needs. Jetleaf generates the implementation at build time, validates the contract, and registers one injectable pod. Applications should not need hand-written forwarding methods for ordinary CRUD, derived queries, declared queries, paging, sorting, projections, or repository fragments.

“Spring Data level” is the capability target, not a promise to reproduce Java mechanics or every store-specific Spring Data module. Dart has different class modifiers, generic metadata and AOT constraints. Where behavior differs, the difference must be explicit and tested.

Parity is tracked per capability as one of:

| State | Meaning |
|---|---|
| Supported | Same user-visible behavior, with contract tests. |
| Adapted | Equivalent behavior with a Dart or Jetleaf-specific API. |
| Store-specific | Supported only when the selected store declares the capability. |
| Unsupported | Rejected at build time with an actionable diagnostic; never silently ignored. |

The target includes repository interfaces and abstract contracts; CRUD and paging bases; derived query parsing and validation; declared queries and parameter binding; projections; sorting, paging, limiting and streaming; modifying queries; repository fragments and custom base implementations; lifecycle, transactions and events; AOT-safe metadata; and deterministic diagnostics.

This document defines the architecture and acceptance contract. It does not claim that all listed capabilities already exist in `jetleaf_data`.

## 3. Existing Jetleaf foundation

`jetleaf_data` already has a useful custom-query path:

1. A repository method enters `Interceptable.when(...)`.
2. `RepositoryMethodInterceptor` publishes the invocation in `ZoneRepositoryInvocationHolder`.
3. `Repository.query()` / `queryList()` delegates to `RepositoryExecutor`.
4. `DefaultRepositoryExecutor` reads the active `MethodInvocation`, constructs `DynamicRepositoryProxy`, and passes method metadata and arguments to it.
5. `DynamicRepositoryProxy` / `SimpleJetleafRepository` perform derived query or `@Query` execution.

The repository hierarchy already includes `Repository`, `CrudRepository`, `ListCrudRepository`, paging/sort contracts, and `JetleafRepository`. `RepositoryFactorySupport` creates entity-specific `SimpleJetleafRepository` implementations. This is the execution foundation to reuse; generated implementations must not become a second query parser or execution engine.

The current AOT build flow discovers source declarations, emits interceptor proxies, rediscovers files, then writes caches and registries. It does **not** currently emit data repository implementations. Adding this feature therefore requires orchestration and possibly runtime metadata changes, even if the generic pod and type registry writers can remain unchanged.

## 4. User facing contract

```dart
@Repository('userRepository')
abstract interface class UserRepository
    extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByActiveTrueOrderByNameAsc();
  Future<int> countByActiveTrue();
}
```

The same repository model must support:

- direct and transitive repository base contracts;
- interface contracts, ordinary abstract classes, and Dart interface classes;
- repository-specific stereotypes and names, profiles, conditions, scope, primary selection, and qualifiers;
- inherited methods, redeclarations, generic specializations, and custom repository fragments;
- user supplied implementations for selected methods;
- repository injection by declared contract type.

Concrete hand-written repositories remain supported. Generated and hand-written implementations share the same executor, query semantics, repository metadata, and lifecycle contracts.

## 5. Contract resolution and type model

### 4.1 Resolve symbols, not names

The generator must use analyzer-resolved elements and canonical library URIs to identify Jetleaf repository roots. Matching simple names such as `Repository` is insufficient because an application can define an unrelated type with that name. If a dependency or source cannot be resolved, generation reports the unresolved edge with its source location and does not guess.

For every contract, generation records:

- canonical declaration identity and source URI;
- instantiated supertype graph with type-variable substitutions;
- entity and identifier types;
- effective method set after inheritance and override resolution;
- declaring contract for each method;
- annotations and parameter metadata with documented inheritance rules;
- Dart class modifiers and constructor requirements.

Conflicting repository roots, inconsistent entity/ID arguments, ambiguous inherited declarations, and incompatible overrides are build errors.

### 4.2 Supported declarations

The public repository API is interface-oriented. The generator must support Dart interface contracts and abstract classes without assuming that an `implements` clause inherits implementation bodies. The implementation backend may choose generated forwarding methods, a generated mixin, a legal superclass, or a composed delegate, but it must satisfy the complete resolved interface—including CRUD members—with compile-time checked code.

For ordinary abstract classes, concrete default methods should be preserved when legal. For `abstract interface class`, `final`, `sealed`, and other restricted forms, the generator must use a legal implementation strategy and either preserve equivalent default behavior or diagnose unsupported constructs. It must never emit an invalid superclass relationship.

Generic repository contracts are part of the parity target. The resolver substitutes type variables through multiple inheritance levels, bounds, nullable types and nested generic types. Generated implementations specialize the contract correctly. Method-level generics are handled when their query meaning is representable; otherwise they receive a precise unsupported-feature diagnostic.

## 6. Method model and query behavior

### 5.1 Method resolution

The generator computes the effective API using Dart override rules. A more specific declaration replaces its inherited declaration only when its signature and return type are compatible. Diamond inheritance with compatible declarations is resolved deterministically; conflicting declarations fail with both source locations.

CRUD methods supplied by the repository base are implemented by the generated base/delegate strategy and are not mistaken for derived queries. Abstract custom methods must resolve to exactly one implementation source:

1. explicit user fragment implementation;
2. declared query (`@Query` or supported equivalent);
3. derived query parser;
4. registered repository method implementation extension.

No method may be silently skipped. Unsupported getters, setters, operators, constructors, synchronous methods, or default bodies are either supported under a documented rule or rejected with a source-located diagnostic.

### 5.2 Derived query grammar

`PartTree` and the runtime query representation remain the single source of truth. The work must extend the shared parser/runtime when required; the generator may validate and emit metadata but must not implement a divergent name parser.

The parity matrix must explicitly cover:

- subjects and result intent: find/read/get/query/search, count, exists, delete/remove;
- predicates and operators actually supported by the selected dialect/store;
- `And` / `Or`, grouping/precedence rules, ignore-case and null predicates;
- nested property paths and ambiguous property resolution;
- static `OrderBy`, dynamic `Sort`, `Pageable`, `Page`, `Slice`, limits (`Top`/`First`), and scrolling where supported;
- parameter arity, named `@Param` binding, special parameters, and unused/ambiguous bindings;
- collection results, optional single results, non-null single results, counts, booleans, delete counts, and streaming results;
- query validation at generation time, before an application starts.

Every parse or binding failure identifies the repository, method, token/parameter, and source span. Dialect-specific behavior is marked store-specific and checked against that dialect’s capability contract.

### 5.3 Return types

Return-type handling is defined by semantic categories rather than string matching on source text:

| Category | Required behavior |
|---|---|
| Nullable single | `Future<T?>`, empty result maps to `null`. |
| Required single | `Future<T>`, no result raises the documented empty-result exception; multiple results raise a non-unique-result exception. |
| Collection | `Future<List<T>>`, `Future<Set<T>>`, `Future<Iterable<T>>` with consistent ordering guarantees. |
| Page/slice | `Future<Page<T>>` / `Future<Slice<T>>` include correct count/has-next semantics and pageable metadata. |
| Count/existence | Exact numeric/boolean conversion; no fallback that hides an invalid or null executor result. |
| Modification | `Future<void>` or affected-row count, with transaction and clear/flush behavior documented. |
| Stream/cursor | Store-specific streaming contract with cancellation, resource closure, and transaction lifetime rules. |

The implementation must verify that the executor returns the required shape. For example, a page cannot be implemented by casting a scalar query result; it needs an explicit page execution path. Unsupported conversion is a build error, not a runtime cast.

### 5.4 Declared queries and metadata

`@Query`, `@Param`, `@Modifying`, lock, hint, native-query, projection and transaction metadata must have defined targets, inheritance, precedence, and validation rules. If interception depends on reflection metadata, the AOT registry must retain the generated method’s declaring class and annotations exactly as the executor expects. The generator cannot assume that copying annotation syntax guarantees runtime visibility.

The query method definition should become an explicit immutable generated descriptor where possible: method identity, parameter bindings, query source, result category, modification flags, transaction behavior, and source location. This reduces reliance on runtime method-name rediscovery while preserving the existing executor.

## 7. Generated implementation architecture

Generated implementations are implementation details under the Jetleaf generated namespace and are registered as one pod for the user contract. Their exact Dart shape is an implementation decision constrained by §4: every method must compile, CRUD behavior must be present, and custom calls must reach the repository executor with the original logical contract and method metadata.

The generated descriptor should expose the user contract type for injection and diagnostics, while the concrete implementation type is used for construction. The runtime must not depend on a generated class-name prefix to infer repository behavior. Generated naming is deterministic, collision-checked, and independent of pod alias resolution.

Generated files are owned by a manifest for this generator. Cleanup removes only artifacts listed in that manifest; deleting a shared generated directory recursively is not allowed unless ownership is exclusive and enforced by the build system.

### 7.1 Package and source layout

The runtime contracts live in `jetleaf_data`; analyzer-dependent generation lives in `jetleaf_tools` so applications do not acquire analyzer dependencies at runtime. This is a logical layout proposal, not a required relocation of existing files; directory reorganization is optional.

```text
packages/jetleaf_data/lib/src/repository/
├── contract/                         # Repository, CRUD, paging, fragment APIs
├── query/                            # Shared query method and result descriptors
├── factory/                          # RepositoryFactorySupport and base delegates
├── generated_repository.dart         # Runtime marker/descriptor interfaces
└── diagnostics.dart                  # Runtime-facing repository exceptions

libraries/jetleaf_tools/lib/src/
├── repository/
│   ├── repository_contract_resolver.dart
│   ├── effective_method_resolver.dart
│   ├── repository_query_validator.dart
│   ├── repository_source_emitter.dart
│   └── repository_generation_manifest.dart
├── aot/aot_data_proxy_writer.dart
└── cache/indexer/                    # Build orchestration and rediscovery

<app>/lib/_jetleaf/proxies/data/
├── repository_manifest.json
└── user_repository.proxy.dart        # Generated; never hand edited
```

The exact split can follow existing Jetleaf conventions, but resolver, semantic validation, source emission, and runtime execution must be separate units. This lets generator tests exercise the model without filesystem side effects and lets query execution be tested independently of emitted syntax.

### 7.2 Resolved model and diagnostic API

The following are proposed internal APIs, not existing public classes. Analyzer elements are converted into stable internal records before validation and emission:

```dart
final class RepositoryContractModel {
  final SymbolId contract;
  final TypeRef entityType;
  final TypeRef idType;
  final RepositoryBaseKind baseKind;
  final List<RepositoryMethodModel> methods;
  final RepositoryPodMetadata pod;
  final List<RepositoryFragmentModel> fragments;

  const RepositoryContractModel({
    required this.contract,
    required this.entityType,
    required this.idType,
    required this.baseKind,
    required this.methods,
    required this.pod,
    this.fragments = const [],
  });
}

final class RepositoryMethodModel {
  final SymbolId method;
  final String name;
  final TypeRef returnType;
  final List<RepositoryParameterModel> parameters;
  final QueryResolution resolution;
  final SourceSpan declaration;
  const RepositoryMethodModel({ /* required fields */ });
}

sealed class QueryResolution { const QueryResolution(); }
final class CrudResolution extends QueryResolution { const CrudResolution(); }
final class DerivedResolution extends QueryResolution {
  final DerivedQueryDescriptor descriptor;
  const DerivedResolution(this.descriptor);
}
final class DeclaredResolution extends QueryResolution {
  final DeclaredQueryDescriptor descriptor;
  const DeclaredResolution(this.descriptor);
}
final class FragmentResolution extends QueryResolution {
  final SymbolId fragmentMethod;
  const FragmentResolution(this.fragmentMethod);
}

final class RepositoryDiagnostic {
  final String code;
  final DiagnosticSeverity severity;
  final String message;
  final SourceSpan span;
  final List<DiagnosticNote> notes;
  const RepositoryDiagnostic({ /* required fields */ });
}
```

`SymbolId` includes the canonical library URI and declaration name. `TypeRef` preserves nullability, type arguments, bounds, and function types. `SourceSpan` uses offsets in the original file. The resolver returns either a complete model or diagnostics; it must not return a partially valid model that later becomes a compiler error.

### 7.3 Generated implementation shape

The emitted Dart below illustrates responsibilities and metadata flow. It deliberately does not prescribe a superclass shape; the backend chooses the legal class/mixin/delegate form for each contract and emits all required CRUD forwarding members when inheritance cannot provide them.

```dart
@Repository('userRepository') // normalized logical pod metadata
final class _$UserRepository
    with Interceptable, GeneratedRepository<User, String>
    implements UserRepository {
  _$UserRepository(this._base, this._fragments, this._descriptor);

  final RepositoryBase<User, String> _base;
  final UserRepositoryFragments _fragments;
  final GeneratedRepositoryDescriptor _descriptor;

  @override
  Future<User?> findByEmail(String email) => when<User?>(
        () => _descriptor.invoke<User?>(
          RepositoryMethodId('package:shop/user_repository.dart', 'findByEmail'),
          ExecutableArgument.optional(positional: [email]),
        ),
        this,
        'findByEmail',
        ExecutableArgument.optional(positional: [email]),
        _generatedClass,
      );

  // CRUD contract members are either inherited from a legal generated base or
  // emitted as typed forwards to _base. They are never assumed from `implements`.
}
```

The current executor requires `when(...)`: `DefaultRepositoryExecutor` reads `ZoneRepositoryInvocationHolder`, populated by `RepositoryMethodInterceptor.aroundInvocation`. Descriptor execution therefore stays inside the `when` callback unless the executor is refactored to accept an explicit invocation object.

`RepositoryMethodInterceptor.canIntercept` currently checks for a direct `@Repository` on the method's declaring class. In this sketch `_generatedClass` is the generated implementation's reflected class, carrying normalized repository metadata; the logical contract and its annotations are carried by the descriptor. If invocation metadata instead names the contract as declaring class, the interceptor predicate or metadata model must change. The AOT integration test must prove the actual declaring-class behavior and that interception occurs.

Generated code should favor constant/static descriptors where possible. Pod construction obtains the repository base from `RepositoryFactorySupport`, fragments from normal pod injection, and metadata from generated registries. It must not create a database client itself.

### 7.4 Query resolution and execution contracts

```dart
abstract interface class RepositoryQueryLookupStrategy {
  RepositoryMethodPlan resolve(RepositoryMethodModel method,
      RepositoryStoreCapabilities capabilities);
}

abstract interface class RepositoryMethodPlan {
  Future<Object?> execute(RepositoryInvocation invocation,
      RepositoryExecutionContext context);
}

final class RepositoryInvocation {
  final RepositoryMethodId method;
  final ExecutableArgument arguments;
  final RepositoryResultKind resultKind;
  const RepositoryInvocation({
    required this.method,
    required this.arguments,
    required this.resultKind,
  });
}
```

Default lookup precedence is explicit fragment implementation, explicit declared query, derived query, then CRUD/base implementation. A user-configurable lookup strategy can change precedence, but duplicate matches are diagnosed. Execution plans are produced once during generation where possible; store-specific SQL/document rendering remains in the runtime dialect and executor.

The result adapter validates cardinality and shape. Required-single behavior is a shared-runtime contract: generated and hand-written methods map zero rows to `EmptyResultException` and multiple rows to `NonUniqueResultException`; nullable single maps zero to `null` but rejects multiple rows. The current dynamic execution path can return `null` for an empty single, so this feature must update the shared executor and its tests; generated code alone cannot establish parity. Invalid numeric/boolean modification results are never defaulted to zero/false.

### 7.5 Repository fragments

```dart
abstract interface class UserSearchFragment {
  Future<List<User>> search(SearchCriteria criteria);
}

@RepositoryFragment(forRepository: UserRepository)
final class UserSearchFragmentImpl implements UserSearchFragment {
  UserSearchFragmentImpl(this.searchService);
  final SearchService searchService;

  @override
  Future<List<User>> search(SearchCriteria criteria) => searchService.search(criteria);
}
```

At build time, fragment interfaces are matched to implementations by explicit annotation or an optional naming convention. Ambiguous/missing implementations are errors when an abstract repository method requires the fragment. Generated construction receives fragment pods through typed constructor parameters registered by the AOT pod writer. Fragment methods participate in transaction and interceptor policies under the documented method metadata rules.

### 7.6 AOT pipeline

Required pipeline:

```text
source discovery + analyzer resolution
  → repository contract validation and descriptor generation
  → interceptor proxy generation (existing)
  → repository implementation generation
  → rediscovery and analyzer resolution of all generated sources
  → reachability analysis including generated implementation roots
  → type/method/annotation/pod registry generation
  → generated-source compilation and registry integration verification
```

The exact ordering may change if the proxy and data writers share infrastructure, but generated implementations must be present before declarations, reachability, and registries are finalized. Update every entry point that generates AOT output (regular build, proxy emission, dev/reload generation, and test registry generation); documenting only one build command leaves stale or inconsistent modes.

The generic pod writer may register the concrete implementation after rediscovery. If current type resolution, method metadata, or injection assignability cannot express the user contract, the necessary registry changes are part of this feature. “No AOT writer changes” is not a goal; correct end-to-end behavior is.

## 8. Pod identity, annotations, and lifecycle

The repository contract is the logical pod identity. Pod naming follows common registry precedence: explicit `@Named` takes precedence where the registry specifies it; otherwise an explicit `@Repository` name wins, then the standard default derived from the user contract. Exactly one generated definition represents the contract. The abstract/interface contract itself is never an instantiable pod, even when it carries `@Repository` metadata.

The definition's concrete type is generated, and its exposed type set includes the user contract and inherited repository interfaces. If reflection assignability does not recognize `implements`, the AOT registry explicitly registers the contract type as an exposed type or alias. Contract injection is required, not a runtime assumption.

Class-level annotations are processed by semantic category. Stereotype is normalized to the generated definition; scope, lazy, primary, profile, conditions, qualifiers, lifecycle and transaction metadata are preserved according to their established framework semantics. Annotation constructors and values are read through resolved constants, not quote-sensitive regular expressions. Conflicting or non-constant metadata is reported.

The AOT integration must prove:

- exactly one definition is registered for a repository contract;
- injection by contract type and qualifier resolves the generated pod;
- conditions, profiles, scope and primary selection behave as on ordinary pods;
- the repository executor and custom fragments are initialized before publication;
- close/reload lifecycle behavior does not leak connections or stale generated definitions.

## 9. Repository fragments and extensibility

Support a repository composed from a base contract, one or more fragments, and a generated implementation. Fragment interfaces declare methods; user classes provide fragment behavior and are injected into the generated implementation. Fragment naming conventions may be offered, but explicit registration is the reliable contract.

The existing custom base implementation seam in `RepositoryFactorySupport` remains supported for CRUD behavior. Define precedence among custom base methods, fragments, declared queries, and derived queries; conflicts must fail rather than depend on incidental generator order.

Extension points should include query lookup strategy, query parser extensions, parameter converters, result/projection mapping, repository base implementation, and store capability providers. Extensions must be AOT discoverable and must not require `noSuchMethod` in production.

### 9.1 Store capabilities

```dart
final class RepositoryStoreCapabilities {
  final bool supportsTransactions;
  final bool supportsPaging;
  final bool supportsStreaming;
  final bool supportsProjections;
  final Set<DerivedOperator> derivedOperators;
  final Set<QueryLanguage> queryLanguages;
  const RepositoryStoreCapabilities({ /* required fields */ });
}

abstract interface class RepositoryStoreCapabilityProvider {
  RepositoryStoreCapabilities get capabilities;
}
```

This is a proposed API, not an existing class. SQL and document stores publish the descriptor; query validation consults it so a syntactically valid operator can still be rejected for the selected store.

### 9.2 Transaction and event behavior

Repository methods use the existing `@Transactional` and Zone-bound transaction machinery. Generated methods preserve transaction annotations and pass them through AOT metadata; they do not start nested transactions implicitly. The contract must state behavior for read-only methods, modifying queries, rollback exceptions, and streaming results whose cursor outlives the method future.

Repository lifecycle events (`before/after create`, `save`, `delete`, query execution) are emitted by the shared executor/base implementation so generated and hand-written repositories observe the same events. Event ordering and failure behavior are tested; an observer failure must not accidentally repeat a committed write.

## 10. Diagnostics and compatibility

Generation produces structured diagnostics with stable codes, severity, repository/method identity, source URI and span, and remediation. At minimum cover:

- not a repository contract, unresolved or ambiguous root, inconsistent generic arguments;
- illegal Dart declaration shape or constructor;
- unimplemented/unsupported member, conflicting inheritance, invalid override;
- invalid derived query, unknown/ambiguous property, invalid keyword/operator;
- parameter mismatch, unsupported return category, invalid annotation combination;
- missing fragment, duplicate pod identity, invalid conditional/profile metadata;
- unsupported store/dialect capability and stale/incompatible generated metadata.

Build errors block invalid generated output. Warnings are reserved for valid but suspicious or deprecated behavior. Existing concrete repositories remain source-compatible; migration guidance explains when generation is selected and how to opt out or supply an implementation.

## 11. Spring Data capability matrix

This matrix is maintained as a release artifact. Each row links to implementation docs and a contract-test group.

| Capability | Current evidence/status | Target and walking-skeleton proof |
|---|---|---|
| CRUD bases | `Repository` / `JetleafRepository` exist; generated interface implementation is unproven | Typed CRUD forwarding; skeleton compiles full inherited contract |
| Interface and abstract contracts | Abstract contract examples exist; AOT implementation generation is absent | Support interface, abstract class and interface-class forms; skeleton uses interface class |
| Generic inheritance | Runtime bases are generic; generator substitution is absent | Resolve complete graph; skeleton uses direct entity/ID types |
| Derived queries | `PartTree` and dynamic proxy exist; operator support varies by store | Shared parser/executor path; skeleton executes equality query |
| Declared query and parameters | Runtime query path exists; generated AOT metadata is unproven | Preserve metadata; skeleton executes one `@Query` |
| Modifying queries | Some runtime support exists; generated transaction behavior is unproven | Shared executor semantics; skeleton asserts affected rows and transaction |
| Required-single empty result | Dynamic path may currently return null | Change shared executor to `EmptyResultException`; nullable single remains null |
| Paging and sorting | Contracts exist; generated mapping is unproven | Correct page/count/slice behavior in later parity stage |
| Projections | Not established by current entity row mapping | Design result adapters and store support; outside skeleton |
| Streams and cursors | No repository contract established | Store gated with cancellation/resource rules; outside skeleton |
| Fragments/custom base | Custom base seam exists; fragment composition is unproven | Typed fragment injection and precedence in later parity stage |
| AOT registration/injection | Concrete stereotype registration exists; generated repositories are absent | One definition exposed by contract; skeleton resolves through real registry |
| Reactive repositories | Out of scope | Separate design |

Spring Data features with no meaningful Jetleaf/store equivalent are listed as deliberate differences with rationale, not silently omitted from the comparison.

## 12. Verification strategy

Parity is established with layered tests:

1. **Resolver tests:** canonical symbol identity, generic substitution, inheritance diamonds, overrides, nullability, imports and class modifiers.
2. **Generation tests:** compile generated output for each supported declaration shape; verify exact source locations in failures. Source snapshots alone are insufficient.
3. **Runtime metadata tests:** generated method declarations, parameter annotations, repository identity, and `RepositoryMethodInterceptor` selection are inspected through the real AOT registries.
4. **Pod tests:** resolve by contract type, qualifier, profile, conditions, primary and scope; ensure one logical definition.
5. **Query contract suite:** the same method/query corpus executes against hand-written and generated repositories and every supported dialect/store.
6. **Query feature tests:** parser acceptance equals runtime acceptance for all valid/invalid/partial forms; bindings and result categories are asserted.
7. **Transaction and lifecycle tests:** modifying queries, fragment calls, events, rollback, cursor cancellation/closure, shutdown and reload.
8. **AOT mode tests:** normal build, test registry, dev generation and incremental rebuild produce equivalent repositories; stale artifacts are removed safely.
9. **Compatibility tests:** existing concrete repositories and hand-written overrides retain behavior; generated metadata version changes are detected.

Representative contract fixture:

```dart
abstract interface class BaseRepository<T, ID> extends Repository<T, ID> {
  Future<T?> findById(ID id);
}

@Repository()
abstract interface class AccountRepository
    extends BaseRepository<Account, String>, JetleafRepository<Account, String> {
  Future<List<Account>> findByStatusInAndCreatedAtAfterOrderByNameAsc(
    Set<AccountStatus> status,
    DateTime createdAt,
    {required Pageable pageable},
  );

  @Query('select a from Account a where a.email = :email')
  Future<Account?> lookupByEmail(@Param('email') String email);

  @Modifying(clearAutomatically: true)
  @Query('update Account a set a.status = :status where a.id = :id')
  Future<int> changeStatus(@Param('id') String id,
      @Param('status') AccountStatus status);
}
```

The generated and hand-written versions of this fixture run through the same fake-store contract suite. A real-store matrix additionally verifies paging/count behavior and modifying-query transactions for each supported dialect.

## 13. Delivery plan

The target is complete capability parity. Work is staged to control dependencies, not to narrow the product promise:

| Stage | Work | Exit criteria |
|---|---|---|
| A | Capability inventory and resolved contract model | Matrix agreed; analyzer identities and Dart declaration rules tested |
| B | **Walking skeleton:** interface contract, derived query, `@Query`, `@Modifying`, SQLite | Generated code compiles; AOT registry creates one pod; injection by interface works; each query form executes |
| C | Inheritance, generic substitution, overrides, fragments and custom bases | Contract tests pass across interfaces, abstract classes, and composed repositories |
| D | Derived query parity | Shared grammar/runtime matrix implemented per store; invalid methods fail at build time |
| E | Declared queries, parameter metadata and modifications | Query annotations, binding, transactions, and metadata work through AOT |
| F | Results, paging, sorting, projections and streaming | Each result shape has semantics, cancellation/resource tests, and store capability declaration |
| G | Lifecycle, diagnostics, compatibility and tooling | Reload/build diagnostics and generated metadata compatibility are stable |
| H | Full parity audit and release | Every capability row is supported, adapted, store-specific, or documented as a deliberate difference with tests |

No stage redefines the goal as a reduced “first release.” A partial implementation may exist during development, but documentation and package status must distinguish implemented capabilities from the parity target.

## 14. Open architecture decisions

These decisions require prototypes or evidence, and must be closed before the corresponding stage is declared complete:

| Decision | Required evidence |
|---|---|
| Generated methods vs generated mixin/delegate/base | Compiles for all Dart modifiers and inherits CRUD without `noSuchMethod` |
| Interception target and invocation binding | Prove `when` binds invocation, generated declaring class is interceptable, and descriptor sees expected metadata |
| Runtime invocation metadata vs generated query descriptors | AOT interception and annotation visibility tests |
| Repository discovery without class-name prefix assumptions | Registry associates generated concrete pod with logical contract through explicit metadata |
| Abstract class default-method semantics | Tests for inherited bodies, overrides and interface-class restrictions |
| Generic method support boundaries | Analyzer substitution tests and query parameter/result correctness |
| Page/slice/cursor execution contracts | Executor APIs and store integration tests |
| Query lookup precedence | Conflict tests across fragment, declared, derived and base implementations |
| Pod naming and duplicate policy | Registry tests with generated and hand-written repositories |
| Generated artifact ownership/versioning | Incremental build tests preserving unrelated generated files |
| Contract-type injection assignability | Register explicit exposed contract types if reflection assignability is insufficient |
| Descriptor compatibility | Define version-check location and stale-runtime behavior |

---

## 15. Implementation status

> Updated 2026-12-20. See `roadmap/adr/` for the decisions that shaped this work.

| Area | Status | Evidence |
| --- | --- | --- |
| Contract resolution | Implemented | Analyzer-based resolver, root unification, concrete-type checks, `JDR001`–`JDR006` |
| Generated implementation | Implemented | `AotDataProxyWriter` + emitter; manifest at `.jetleaf/proxy/repository_manifest.json` |
| AOT pipeline integration | Implemented | Generated sources participate in declarations, reachability and the AOT registrar |
| Resolved-source validation | Implemented | `RepositorySourceValidator`; pipeline uses the analyzer-backed validator |
| Pod registration and injection | Verified | `sample_projects/data_proxy_app` resolves repositories by contract type |
| Derived queries | Supported subset | Delegated to the runtime `PartTree` engine |
| Declared queries | Implemented | Native SQL and JQL; `@Param` binding |
| Modifying queries | Implemented | `int` and `void` results |
| Result shapes | Implemented | Single, nullable single, `List`, `Set`, `Iterable`, `Page`, `Slice`, `Stream`, count, exists, `void` |
| DTO projections | Implemented | Constructor mapping for single, collection, `Page` and `Slice` results |
| Interface projections | Implemented | Generated wrapper forwarding getters; works in single, collection and `Page` results |
| Fragments | Implemented | `<Interface>Fragment` → `<Interface>FragmentImpl` in the same library |
| Constructor forwarding | Implemented | Super parameters for extendable abstract contracts |
| Descriptor versioning | Implemented | `GeneratedRepositoryDescriptor` + `JDR402`/version exception |
| Result cardinality | Implemented | `EmptyResultDataAccessException` in the shared executor |
| Generic repository bases | Supported | Generic bases are skipped; concrete subinterfaces resolve |
| Query lookup strategy | Implemented | `RepositoryQueryLookupStrategy` wired through factory, executor and proxy |
| Build-time query validation | Implemented | `PartTree` name resolver + analyzer metadata; `JDR101`/`JDR102` |
| Nested relationship paths | Verified | `findByAddressCity` generates a join and hydrates |
| `@Primary` | Verified | Two candidates; the generated `@Primary` pod wins |
| `@Profile` | Partial | Generator emits a profile guard; activation is blocked because AOT pods register during bootstrap, before active profiles are available |
| Publishing | Not ready | Needs the remaining items below |

### Remaining before a stable release

1. `@Profile`-scoped pod registration (AOT conditional pods).
2. Generic query methods.
3. The full parallel `jetleaf_data` test run still fails during AOT test-registry initialization on `TestNoId`; individual files, groups and the aggregate pass.
4. Versioning, changelog and migration documentation for both packages.

---

## Appendix A: Existing data-package files to evolve

- `lib/src/query/part_tree.dart` and query method metadata: shared derived-query grammar and diagnostics.
- `lib/src/repository/internal/repository_proxy_generator.dart`: dynamic execution path and query lookup behavior.
- `lib/src/repository/default_repository_executor.dart`: result categories and dispatch.
- `lib/src/repository/repository_factory_support.dart`: custom base implementation and store setup.
- `lib/src/core/repository_method_interceptor.dart` and `zone_repository_invocation_holder.dart`: invocation context and metadata contract.
- Repository contracts under `lib/src/repository/`: CRUD, paging, sorting, and generic roots.
- AOT orchestration under `libraries/jetleaf_tools/lib/src/cache/indexer/`: writer integration, rediscovery, reachability, registries, test/dev modes.

These are likely change points, not a requirement to preserve current internals. The acceptance criterion is one consistent generated and hand-written repository behavior.

## Appendix B: Proposed diagnostics

| Code | Example | Build result |
|---|---|---|
| `JDR001` | Resolved contract does not inherit `jetleaf_data.Repository<T, ID>` | Error on repository declaration |
| `JDR002` | Two inherited repository roots resolve different entity types | Error with both inheritance paths |
| `JDR101` | `findByUnknownField` has no mapped property `unknownField` | Error on method token |
| `JDR102` | Method parameter count does not match derived predicates | Error with predicate/parameter notes |
| `JDR103` | Selected store does not support the derived operator | Error naming store capability |
| `JDR201` | Required fragment implementation is missing or ambiguous | Error with candidate implementations |
| `JDR301` | Return type cannot represent the selected query result | Error on method return type |
| `JDR401` | Generated implementation name or logical pod identity collides | Error with conflicting declarations |
| `JDR501` | Runtime/AOT metadata version differs from generated descriptor | Build error requiring regeneration |

Codes are stable API for IDE integrations and CI baselines; message wording may improve without changing the code.
