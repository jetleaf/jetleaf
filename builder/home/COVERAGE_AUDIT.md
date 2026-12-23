# Documentation coverage audit

What the workspace offers, what the docs cover, and what is still missing.
This is a working document, not a published page.

## Method

- Read `DOCS_AUTHORING.md`, `sidebars.ts` and every page under `builder/home/docs/`.
- Inventoried the public surfaces of `libraries/*` and `packages/*` from their
  barrels (`lib/*.dart`), READMEs and examples.
- Grepped the docs for each package, subsystem and exported concept name, then
  read the matching pages to check depth, not just a mention.
- Verified concurrent work with `git status`: another agent is actively adding
  pages under `docs/data/`, so data gaps are assessed against the tree as it
  stands, not against the sidebar.

## Priority key

| Priority | Meaning |
| --- | --- |
| P1 | A user cannot complete a common task or understand a public subsystem. |
| P2 | A public capability is undocumented, thin, or hard to discover. |
| P3 | Internal, advanced, or genuinely niche; document only when needed. |

## Gap table

| # | Package / feature | Why it matters | Proposed page | Owner package | Priority |
| --- | --- | --- | --- | --- | --- |
| 1 | Testing a Jetleaf application (`@JetleafTest`, `jl test`, context-based tests) | There is no testing section at all. `jl test` is documented as a command, but not how to write a test that needs the generated runtime registry, or how to build a small context and replace a pod with a fake. | `cookbook/testing/unit-tests.md` | `jetleaf_core`, `jetleaf_tools` | P1 |
| 2 | End-to-end HTTP tests (bind port 0, read `WebServer.getUri()`, close the context) | The web overview says tests do this, but no page shows it. Developers hard-code 8080 or mock the server. | `cookbook/testing/http-tests.md` | `jetleaf_web` | P1 |
| 3 | Type conversion (`ConversionService`, `Converter`, converter registry) | Used by request parameter binding, `@Value`, configuration binding and data mapping, yet only mentioned in passing. | `core-concepts/type-conversion.md` | `jetleaf_core` | P1 |
| 4 | Messages and locales (`MessageSource`, `ConfigurableMessageSource`, loaders, `Locale`) | `ApplicationContext.getMessage` is part of the context API and appears in the reference, but there is no explanation of loading messages, fallback, or placeholder substitution. | `core-concepts/internationalization.md` | `jetleaf_core` | P2 |
| 5 | Tenant isolation (`jetleaf_data/tenancy.dart`: `TenantContext`, `TenantResolver`, `TenantAwareDatabaseClient`) | Multi-tenant data access is a public capability. | `data/tenancy.md` | `jetleaf_data` | Covered by the data owner during this audit |
| 6 | Geo types (`jetleaf_data/geo.dart`: `Geometry` and friends) | Exported but undocumented. Lower value unless a repository maps spatial columns. | `data/geospatial.md` | `jetleaf_data` | Covered by the data owner during this audit |
| 7 | Orphaned pages: `web/http-primitives.md`, `reference/release-notes.md` | Both pages exist and are good, but neither is in `sidebars.ts`, so readers cannot reach them from navigation. | Add to `sidebars.ts` (no new page) | docs navigation | P1 |
| 8 | Cookbook index is stale | `cookbook/index.md` links only the pagination recipe, while file uploads, CORS/CSRF, CSV export and JWT login pages exist. | Update `cookbook/index.md` | cookbook | P2 |
| 9 | Formatting annotations (`@DateTimeFormat`, `@NumberFormat`, `@DurationFormat`, `FormatterRegistry`) | The annotations and registry are exported, but nothing in the framework auto-configures the registry, so documenting them as usable would be misleading. `DateTimeFormatter` itself is usable and undocumented. | None yet; fold `DateTimeFormatter` into the i18n page | `jetleaf_core` | P3 |
| 10 | Low-level language primitives (`collections.dart`, `io.dart` streams, `Optional`, `BigDecimal`, `Uuid`, `Currency`) | Infrastructure and utility types. They are used inside framework examples but a reader rarely needs a page. | None; mention only inside guides that use them | `jetleaf_core` | P3 |
| 11 | Pod expressions (`PodExpression`, `DefaultPodExpressionResolver`) | Advanced container extension point. | None; reference it from dependency injection if a need appears | `jetleaf_core` | P3 |
| 12 | Legacy 1.x to 2.x migration | `CHANGELOG.md` lists breaking changes (split runtime packages unified into `jetleaf_core`, `JetleafApplication.run` signature, AOT layout). No upgrade page exists. | `getting-started/upgrading.md` | `jetleaf_core` / release owner | P2 |

## Already covered or intentionally undocumented

These were checked and are not gaps. Listing them keeps the audit honest.

| Area | Finding |
| --- | --- |
| Jetson subpages planned as `object-mapper`, `annotations`, `naming-strategies`, `custom-serializers`, `xml-and-yaml` | `jetson/overview.md` already covers all of them in one concept page with verified API. Splitting would duplicate, not add. |
| JTL subpages planned as `template-syntax`, `control-flow`, `filters`, `views`, `standalone-rendering` | `jtl/overview.md` already covers syntax, conditions, loops, filters, caching, views and standalone rendering, including the unsupported constructs. |
| `cookbook/http/rest-client`, `cookbook/data/transactions`, `cookbook/data/migrations`, `cookbook/security/method-security` | Dedicated pages already exist: `web/rest-client.md`, `data/transactions.md`, `data/migrations.md`, `security/method-security.md`. A recipe would repeat them. |
| `application-types/cli.md` | CLI applications are covered by `cli/overview.md`, `cli/arguments.md`, `cli/exit-codes.md` and `getting-started/cli.md`. |
| Firebase, Firestore, Supabase, Realtime Database | Another agent has added `data/drivers/firebase.md`, `firebase_driver.md` and `supabase.md`. Not duplicated here. |
| Data paging, reactive repositories, specifications, inheritance, persistence and caching | Another agent has added pages under `docs/data/`. Not duplicated here. |
| Caching, rate limiting, retry, scheduling, validation, monitoring | Dedicated ecosystem pages cover the annotations, configuration, events, metrics and failure modes. Spot checks (`LruEvictionPolicy`, `CacheHitEvent`, `Backoff`, `@Periodic`, `TriggerBuilder`, `MemoryAnalytics`) all resolve. |
| Security | `security/` covers authentication, authorization, JWT, OAuth2/OIDC, method security and all three password encoders. |
| Web | `web/` covers controllers, request binding, responses, middleware, errors, REST client, views, multipart plus HTTP primitives and HTTPS/protocol upgrades. |

## Pages added by this audit

Each file is new, outside `docs/data/`, and owned by exactly one writer.

| File | Writer | Status |
| --- | --- | --- |
| `docs/core-concepts/type-conversion.md` | subagent (type conversion) | created, reviewed |
| `docs/core-concepts/internationalization.md` | subagent (i18n) | created, reviewed |
| `docs/cookbook/testing/unit-tests.md` | subagent (unit tests) | created, reviewed |
| `docs/cookbook/testing/http-tests.md` | subagent (HTTP tests) | created, reviewed |

All four are new files outside `docs/data/`, and each was written by exactly one
writer. `sidebars.ts` was updated by the audit owner after the files existed:
the two core-concept pages were added to Core Concepts and the two recipes were
added to Cookbook. `npm run typecheck` passes.

Review notes from the integration pass:

- `internationalization.md` documents that the concrete message loaders are
  not exported from the public library and warns that the shown import reaches
  into `src/` and may change.
- `http-tests.md` could not verify `context.get<WebServer>(Class<WebServer>())`
  because the running server is not registered as a pod. It uses the verified
  `ServerWebApplicationContext.getWebServer().getUri()` instead, and reads the
  real port from `getUri()` because `getPort()` still reports the configured
  `0`.
- `unit-tests.md` includes the canonical application-boot pattern from the
  root `README.md` (`JetleafApplication(...)`, `setApplicationType(NONE)`,
  `setAotRegistrar(...)`, `create`, `getPod`, `exit`) as well as the smaller
  `AnnotationConfigApplicationContext` pattern.

## Still open

- `web/http-primitives.md` and `reference/release-notes.md` exist but have no
  sidebar entries. They were outside this audit's ownership, so they were left
  untouched.
- `cookbook/index.md` still links only the pagination recipe; the other
  existing recipes need to be added by the cookbook owner.
- The 1.x → 2.x upgrade guide needs release-owner input on what actually
  changed for users.
- Formatting annotations (`@DateTimeFormat`, `@NumberFormat`,
  `@DurationFormat`) stay undocumented until the formatter registry is wired
  into the framework.
- `jl test` and the generated test registry were documented from source
  contracts. No checked-in test boots a full `JetleafApplication` inside
  `dart test`, so the HTTP recipe is written for `jl test` runs.
