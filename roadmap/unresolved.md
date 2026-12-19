# Unresolved findings from the documentation audits

> Status: Open items collected from the Web, Security, Ecosystem, Getting Started,
> Core Concepts, Application Types, Jetson, JTL and Data documentation audits.
> These are items that were **documented rather than fixed**, or that could not be
> closed during the audit. Nothing here is silently dropped: each item names the
> package or page it belongs to and the recommended resolution.

The audits corrected the documentation against the source. The items below are the
remainder: framework limitations the docs now describe honestly, source comments or
READMEs that still contradict the implementation, and documentation infrastructure
that is still missing.

Legend: **F** = framework behaviour, **S** = source comment/README, **D** = documentation gap, **E** = environment/tooling.

---

## 1. Cross-cutting

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| X1 | D | `reference/annotations.md` and `reference/configuration-properties.md` are still stubs ("This page is being written"), and several sections link to them. | Fill them, or remove the promises from the linking pages until they exist. |
| X2 | E | A running `docusaurus start` dev server holds `.docusaurus` and `build/`, so an in-place production build races and fails with `ENOENT server.bundle.js` or missing `@theme/*` modules. | Stop the dev server before building, or run the build in a separate checkout. Every section was validated in an isolated copy during this session. |
| X3 | D | To preserve the existing architecture, the audits' suggested additional reference pages were not created (one page per subsystem). The material was folded into the existing pages instead. | Revisit if a section page exceeds a comfortable size, starting with Core Concepts and Data. |
| X4 | D | Where source and docs disagreed, the docs now describe actual behaviour. Several of those behaviours look like bugs; they are listed under each section so the roadmap can decide whether to fix code or keep the docs. | Triage the **F** items below before the next release. |

---

## 2. Web (`docs/web`, package `jetleaf_web`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| W1 | F | No automatic `406 Not Acceptable`: `NotAcceptableException` exists but is never thrown; negotiation falls back to `application/json`. | Either emit 406 when nothing is acceptable, or keep the fallback and document it as intentional. |
| W2 | F | An unsupported request `Content-Type` throws `HttpMediaTypeNotSupportedException`, whose default status is `500`, not `415`. `UnsupportedMediaTypeException` (415) is never thrown by the framework. | Default the exception to 415, or map it in the built-in REST advice. |
| W3 | F | `consumes`/`produces` on mappings are not enforced. They only seed a missing `Content-Type`/`Accept` header. | Enforce matching, or rename them to reflect advisory metadata. |
| W4 | F | `@CrossOrigin` writes `Access-Control-*` values to the **request** headers, not the response. | Write to `response.getHeaders()`; until then use the CORS filter/registry. |
| W5 | F | The default CSRF token repository stores the token in the current request's attributes only, so a later POST cannot validate against it. | Ship or document a session/cookie-backed repository; the docs now explain the limitation. |
| W6 | F | `IoRequest.getSession` ignores the `create` flag and returns a new `HttpSession` wrapper on every call with its own attribute map, so session attributes do not persist between calls. | Delegate to the native `dart:io` session and honour the `create` flag. |
| W7 | F | `MultipartParser` reads the whole request body into memory before spilling file parts to disk; `max.upload.size` is only checked against `Content-Length`. | Stream the parser and enforce the limit while reading. |
| W8 | S | Stale doc comments and README: `CorsConfiguration` shows cascade assignment to final fields; `RouterBuilder` examples call a non-existent `get()`; the `jetleaf_web` README shows `@GetMapping('/:id')` and an `HttpResponse` type. | Update the comments and README to the real API. |
| W9 | E | In-place build blocked by the dev server (see X2). |  |

---

## 3. Security (`docs/security`, package `jetleaf_security`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| S1 | F | `SessionCreationPolicy.always` behaves exactly like `ifRequired`; nothing forces session creation. | Implement `always` or rename it. |
| S2 | F | `hasAnyRole`/`hasAnyAuthority` do not honour the `RoleHierarchy`, because their composed `anyOf` managers are not rewritten by the chain builder. | Recurse into composed managers when applying the hierarchy. |
| S3 | F | There is no logout filter or handler; logout is entirely application code. | Provide one, or document the manual recipe (invalidate session + clear context). |
| S4 | F | `@EnableWebSecurity` has no runtime consumer; the filter-chain infrastructure comes from unconditional auto-configuration. | Either wire it or treat it as a marker. |
| S5 | F | Method security only intercepts methods returning `void`, `Future`, `Future<T>`, `FutureOr` or `FutureOr<T>`; a synchronous value-returning annotated method is silently unguarded. | Document prominently (done) and/or extend the proxy writer. |
| S6 | F | `CsrfConfigurer` cannot set the `secure` cookie flag even though `CsrfConfiguration` supports it. | Add the setter. |
| S7 | D | Illustrative snippets still depend on application-defined types (for example `ApiKeyAuthenticationToken`), which now note where a complete example lives. | Link each to the compiled example under `packages/jetleaf_security/example`. |
| S8 | S | `AnonymousAuthenticationFilter`'s comment says the token is not authenticated, but `AnonymousAuthenticationToken` starts with `isAuthenticated == true`. | Fix the comment (and keep the trust-resolver explanation in the docs). |
| S9 | E | In-place build blocked by the dev server (see X2). |  |

---

## 4. Ecosystem (`docs/ecosystem`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| E1 | F | `@Cacheable`'s `ttl` is ignored; only `@CachePut` passes it to storage. | Pass the TTL on `put` in `CacheableOperation`, or remove the attribute. |
| E2 | F | `FixedBackoffPolicy` leaves `_delay` uninitialised until `backoff(...)` is called, so a retry that actually happens throws `LateInitializationError`. | Give it a default delay. |
| E3 | F | The retry policy, backoff policy and executor resolved from the factory are shared singletons mutated per invocation; concurrent calls with different annotations can race. | Create per-invocation copies. |
| E4 | F | Monitoring's `jetleaf.monitor.init.window.analysis.start/end` properties only change log text; the window is hardcoded to 3-13 minutes. | Read the properties where the window is computed. |
| E5 | F | `DefaultMonitoringService` cannot restart after `stop()`: its broadcast controller is closed permanently. | Recreate the controller on `start()`. |
| E6 | F | A class-level `@Monitor` tracks every method of the class, and timers are keyed by record name so concurrent invocations share one timer. | Documented; consider per-invocation records if accurate timings matter. |
| E7 | F | `jetleaf_actuator` metadata (description, topics, keywords, README) advertises health checks, but no health API exists in the package. | Implement health indicators or remove the claims. |
| E8 | F | `InMemoryStatistics.incrementStarted(count)` ignores its optional count. | Honour the argument. |
| E9 | D | The section was restructured by a concurrent session during the audit (Jetson/JTL promoted, resource split, actuator renamed monitoring). The audit covers the state at the time; later moves may invalidate individual references. | Re-run a light link/content check after the restructure settles. |

---

## 5. Getting Started (`docs/getting-started`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| G1 | S | The `jl build` help text itself repeats the wrong claim that `.jetleaf/build/` holds declarations, indexes, hints and the manifest. | Correct `build_command.dart`'s usage string (the docs now describe the real layout). |
| G2 | S | The `jetleaf_tools` README advertises flags that no longer exist (`jl dev --entry/--port`, `jl build --exe -o`). | Rewrite it from the current CLI help. |
| G3 | D | `reference/configuration-properties.md` is a stub (see X1). |  |
| G4 | D | Some pub-level behaviours could only be inferred from tooling and pub conventions, not proven in-repo: workspace glob expansion, lockfile semantics, and `dart test` package scoping. | Verify against a real pub workspace when convenient. |

---

## 6. Core Concepts (`docs/core-concepts`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| C1 | F | Logging severity filtering is inverted: with the default INFO threshold, `WARN`/`ERROR`/`FATAL` are dropped while `TRACE`/`DEBUG`/`INFO` pass. | Fix `isEnabledFor` call sites (message level vs threshold). |
| C2 | F | Per-tag `logging.level.<tag>` is an exact-match selector at the logger factory, not a minimum level; global `logging.level` is not applied at all. | Implement minimum-level semantics consistently. |
| C3 | F | Level parsing expects `warning`, while one factory check compares `warn`. | Pick one spelling. |
| C4 | F | `@Profile` requires all listed profiles while `@ConditionalOnProfile` requires any. This is intentional-looking but surprising, and now documented. | Decide whether to align them or keep and document. |
| C5 | F | With several values, `@ConditionalOnMissingPod` passes if *one* referenced pod is missing, not all. | Fix the boolean combination to "all absent". |
| C6 | F | `@Value` on constructor/`@Pod` parameters is bound only by AOT-generated suppliers, not by the reflective JIT runtime. | Bind it in the runtime path too, or reject it explicitly. |
| C7 | F | No request/session `PodScope` exists, and no framework `ReloadAwarePodProcessor` implementation exists yet. | Add if scoped or reload-aware pods are expected. |
| C8 | F | `SessionCreationPolicy` / hot-reload / logging details interact across sections (see S1, E4, E5). | Track with those sections. |
| C9 | D | The nine-page architecture was preserved rather than split into the additional reference pages the audits suggested. | See X3. |
| C10 | E | In-place build blocked by the dev server (see X2). |  |

---

## 7. Application Types (`docs/application-types`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| A1 | F | There is no FaaS/serverless adapter in the repository, so the serverless page is guidance rather than an API reference. | Add an adapter (or an example) for at least one platform if serverless is a supported target. |
| A2 | F | Worker, batch and serverless are documentation shapes over `ApplicationType.NONE`; there are no dedicated type values. The pages now say so. | Keep as shapes unless the runtime needs to distinguish them. |
| A3 | D | Deeper server details (HTTPS, protocol upgrades, forced shutdown) stay in the Web section rather than being duplicated. |  |
| A4 | E | In-place build blocked by the dev server (see X2). |  |

---

## 8. Jetson (`docs/jetson`, package `jetson`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| J1 | F | `@JsonField(name:)` is applied on write only; reads map the incoming key through the naming strategy. | Honour the explicit name on read too. |
| J2 | F | `@JsonField(required: true)` only rejects an explicit `null`, not a missing key, and `defaultValue` is checked first. | Enforce required for absent keys, and reorder the checks. |
| J3 | F | There is no built-in enum adapter. | Add one, or keep documenting the custom-adapter path. |
| J4 | F | XML and YAML adapters ignore field annotations (`@JsonField`, `@JsonIgnore`, `@ToJson`, `@JsonOutput`, `@JsonConverter`). | Either honour them in all adapters or rename the annotations to make the JSON scope clear. |
| J5 | S | `base/object_mapper.dart` still says CamelCase is the default naming strategy; the implementation uses `SnakeCaseNamingStrategy`. | Fix the comment. |
| J6 | S | Several time adapters' `canDeserialize` checks test for `DateTime` rather than their own type, so they may not self-match. | Fix each check. |
| J7 | F | The serializer/deserializer contexts have no cycle detection; a self-referencing graph overflows the stack. | Documented; add identity tracking if needed. |

---

## 9. JTL (`docs/jtl`, package `jtl`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| T1 | F | The regex-based parser supports no `{{else}}`, no nesting of the same block type, no triple-brace raw output, no comments, no filter arguments, and `{{#each}}` only over `List`. | Documented in full; consider a real parser if the template language grows. |
| T2 | F | Filters take exactly one argument; an unknown filter is silently ignored. | Warn or throw on an unknown filter. |
| T3 | F | The render cache is keyed by template location only, so changed attributes or a different asset return the first result. | Include attributes/asset in the key, or document cache invalidation (now described). |
| T4 | F | The factory, resolver and cache are not thread-safe. | Documented; use one per isolation domain. |
| T5 | S | `lib/jtl.dart`'s library-level example uses a non-existent `Template.fromString(...)`/`template.render(...)` API. | Replace it with `JtlTemplate` + `JtlFactory.render`. |
| T6 | D | The single-page architecture was preserved. | See X3. |

---

## 10. Data (`docs/data`, package `jetleaf_data`)

| ID | Kind | Item | Recommendation |
| --- | --- | --- | --- |
| D1 | F | Relationships are metadata/query-path only: no hydration, cascade, fetch, owning side, join columns or join tables. | Implement or keep documenting the limitation. |
| D2 | F | `@Transactional(isolation:)` and `timeoutSeconds` are stored but never applied by `DataSourceTransactionManager`. | Extend `DatabaseClient` with isolation/timeout hooks, or remove the attributes from the docs' claims (now corrected). |
| D3 | F | `flush()` is a no-op, and `@Modifying(clearAutomatically:)` has no effect. | Implement or remove. |
| D4 | F | Projection return types (`Map`, records, projection classes) are not supported; the proxy maps every declared query to an entity. | Add projection mapping, or keep the documented limitation. |
| D5 | F | With no `DatabaseDialect` pod the repository factory silently uses SQLite, and schema synchronization silently skips. | Fail fast with a clear error instead. |
| D6 | F | Only `SqlMigration` statements are checksummed; a custom `Migration`'s `up()` SQL is not. | Checksum the migration body or document the requirement to use `SqlMigration`. |
| D7 | F | Document-store migrations are not transactional; bookkeeping is a collection. | Documented; add transactions if the driver supports them. |
| D8 | D | The eight-page architecture was preserved. | See X3. |

---

## Source comments and READMEs that still contradict the implementation

These were found while auditing and are outside the documentation pages, so they were not edited:

- `jetleaf_web`: `CorsConfiguration` cascade examples; `RouterBuilder.get(...)` examples; README (`@GetMapping('/:id')`, `HttpResponse`).
- `jetleaf_tools`: `jl build` usage text; README flags.
- `jetson`: `base/object_mapper.dart` default-naming comment; time adapters' `canDeserialize`.
- `jtl`: `lib/jtl.dart` library example.
- `jetleaf_retry`: comments claiming an empty `retryFor` retries everything; 1-based attempt-count comment; `FixedBackoffPolicy` constructor example; README `@RetryListenerAnnotation` and `RetryExecutor(...)`.
- `jetleaf_data`: `migration_runner.dart` example using named constructor arguments that do not exist.
- `jetleaf_security`: `AnonymousAuthenticationFilter` authenticated-flag comment.
- `jetleaf_resource`: `CacheConfiguration` docstring defaults that disagree with the implementation; a `WhenExpr` reference that does not exist.

## Suggested triage order

1. **F items that change security or correctness:** S1, S2, S3, S5, W4, W5, W6, C1, C2, D5.
2. **F items that silently do nothing:** E1, E2, E3, D2, D3, W3, J2.
3. **F items that are missing capability rather than bugs:** W1, W2, W7, J1, J3, J4, D4, A1, C6, C7.
4. **S/D items:** fix source comments and READMEs opportunistically; fill X1.
