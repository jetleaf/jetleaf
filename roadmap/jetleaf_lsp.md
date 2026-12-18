# `jetleaf_lsp`: Language Server & Editor Intelligence Roadmap

> **Jetleaf-Aware Completions, Diagnostics and Navigation for VS Code, IntelliJ and Any LSP Client**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_lsp`  
> Author: Jetleaf Engineering  
> Architectural Benchmark: Spring Tools 4 (Eclipse / VS Code), Dart Analysis Server

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective

`jetleaf_lsp` brings Spring Tools-level editor intelligence to the Jetleaf ecosystem. It is a Language Server Protocol implementation that understands Jetleaf conventions, not a generic Dart analyzer replacement:

- **Configuration Injection Intelligence**: Complete property keys inside `@Value('#{...}')`, including nested keys, profile-specific sources and defaults; hover the resolved value, source file and target type; warn on unknown keys and type mismatches; quick-fix a missing key into the right `application.yaml`.
- **Repository Method Intelligence**: Complete derived query methods while they are typed (`findBy`, entity property names, `And`/`Or`, type-aware condition keywords, `OrderBy`, `TopN`); validate the method name, parameter arity and return type against the entity model.
- **Pod Graph Intelligence**: Complete pod names in `@Qualifier`, hover pod type/scope/order, diagnose missing or ambiguous candidates.
- **Route Intelligence**: Complete mapping paths from controller base paths and existing segments; diagnose duplicate method+path mappings.
- **Configuration Intelligence**: Complete and validate keys in `application.yaml`/`.properties` and in the project `jetleaf` file.
- **Navigation**: Go to definition and find references between a property key and its declaration, and between annotations and their framework declarations.
- **Extensibility**: Every provider is a Jetleaf Pod; teams can add project-specific completions and diagnostics without forking the server.

### 1.2 Separation of Concerns & DRY Principles

```
┌────────────────────────────────────────────────────────────────────────┐
│                           EDITOR CLIENTS                               │
│      VS Code extension │ IntelliJ plugin │ Neovim / Helix (plain LSP)  │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │ LSP / JSON-RPC over stdio
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                        JETLEAF LANGUAGE SERVER                         │
│   protocol │ document manager │ provider registry │ lifecycle          │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                         PROVIDER LAYER                                 │
│  @Value │ repository methods │ pod qualifiers │ routes │ config files  │
│  completion │ hover │ diagnostics │ code actions │ definition          │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     SHARED GRAMMAR & PROJECT MODEL                     │
│  Placeholder parser (jetleaf_core) │ PartTree grammar (jetleaf_data)   │
│  PropertyIndex │ PodIndex │ EntityIndex │ RouteIndex                   │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                      DART ANALYSIS & BUILD CACHE                       │
│     analyzer (resolved AST) │ jetleaf_tools scanner │ .jetleaf cache   │
└────────────────────────────────────────────────────────────────────────┘
```

Three rules govern the architecture:

1. **One source of truth.** The LSP consumes the same placeholder parser and `PartTree` grammar as the runtime. If the IDE accepts a method, the framework accepts it, and vice versa.
2. **Delegate Dart.** Base Dart completions, refactors, formatting and debugging stay with the official Dart analysis server. The Jetleaf server contributes framework awareness only.
3. **Editor-agnostic core.** All intelligence lives in the server; editor extensions are thin clients.

### 1.3 What Already Exists

- `libraries/jetleaf_tools` already depends on `analyzer: ^14.7.0` and owns the static scanner and the `.jetleaf` binary cache.
- `../extensions/vscode` (sibling repository next to `jetleaf/`) contributes only a runner panel (`jetleaf.runFile`, `jetleaf.testFile`, `jetleaf.startDev`, `jetleaf.showStatus`); it has no completion, hover or diagnostics.
- `../extensions/PLAN.md` anticipates an `analyzer-bridge.ts`, but nothing implements it.
- `../extensions/docs/jetleaf.schema.json` already describes the project `jetleaf` file and can be reused for config-file completion.
- `packages/jetleaf_data/lib/src/query/part_tree.dart` parses derived query method names at runtime.
- `libraries/jetleaf_core/lib/src/env` models property sources, and `libraries/jetleaf_core/lib/src/utils/placeholder/placeholder_parser.dart` parses `#{...}` placeholders (via `SystemPropertyUtils.PLACEHOLDER_PREFIX = "#{"`, not Spring's `${...}`).
- `libraries/jetleaf_core/lib/src/core/annotations/autowired.dart` declares `Value`.
- `packages/jetleaf_web/lib/src/annotation/request_mapping.dart` declares the mapping annotations, and `request_parameter.dart` declares `PathVariable`.

There is no language-server code anywhere in the repository today.

### 1.4 Non-Goals

- Replacing the Dart analysis server. The Jetleaf server never implements base Dart completion, formatting, refactoring or debugging.
- Supporting every editor at launch. VS Code is the reference client; Neovim works through plain LSP; IntelliJ is a later deliverable.
- A full IDE. No debugger, test runner or project wizard here; those belong to the existing extensions.
- Semantic analysis of arbitrary Dart. Jetleaf intelligence is layered on the analyzer's resolved element model.
- Cloud-hosted analysis. The server runs locally over stdio in v1.

---

## 2. Package File Structure (`packages/jetleaf_lsp`)

```text
packages/jetleaf_lsp/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── LICENSE
├── bin/
│   └── jetleaf_lsp.dart                  # stdio entry point
├── lib/
│   ├── jetleaf_lsp.dart                 # Unified root export
│   └── src/
│       ├── protocol/                    # LSP / JSON-RPC plumbing
│       │   ├── json_rpc.dart
│       │   ├── lsp_message.dart
│       │   ├── lsp_server.dart
│       │   ├── lsp_client.dart
│       │   ├── server_capabilities.dart
│       │   └── protocol_types.dart
│       ├── document/                    # Open-document state
│       │   ├── document_manager.dart
│       │   ├── text_document.dart
│       │   └── position_mapper.dart
│       ├── analysis/                    # Analyzer integration
│       │   ├── analysis_context.dart
│       │   ├── resolved_unit_cache.dart
│       │   └── element_locator.dart
│       ├── project/                     # Jetleaf project model
│       │   ├── jetleaf_project.dart
│       │   ├── project_index.dart
│       │   ├── property_index.dart
│       │   ├── pod_index.dart
│       │   ├── entity_index.dart
│       │   ├── route_index.dart
│       │   └── configuration_property_catalog.dart
│       ├── providers/                   # LSP feature providers
│       │   ├── provider.dart
│       │   ├── provider_registry.dart
│       │   ├── completion/
│       │   │   ├── completion_provider.dart
│       │   │   ├── value_annotation_completion.dart
│       │   │   ├── repository_method_completion.dart
│       │   │   ├── qualifier_completion.dart
│       │   │   ├── route_completion.dart
│       │   │   └── config_file_completion.dart
│       │   ├── hover/
│       │   │   ├── hover_provider.dart
│       │   │   ├── annotation_hover.dart
│       │   │   └── property_hover.dart
│       │   ├── diagnostics/
│       │   │   ├── diagnostic_provider.dart
│       │   │   ├── value_diagnostics.dart
│       │   │   ├── repository_method_diagnostics.dart
│       │   │   ├── pod_diagnostics.dart
│       │   │   ├── route_diagnostics.dart
│       │   │   └── config_diagnostics.dart
│       │   ├── code_action/
│       │   │   ├── code_action_provider.dart
│       │   │   ├── create_property_action.dart
│       │   │   └── generate_method_action.dart
│       │   ├── definition/
│       │   │   └── definition_provider.dart
│       │   └── signature_help/
│       │       └── repository_method_signature_help.dart
│       ├── configuration/               # Server settings
│       │   └── lsp_properties.dart
│       └── util/
│           ├── offset_range.dart
│           ├── annotation_matcher.dart
│           └── logger.dart
└── test/
    ├── fixtures/                        # Mini Jetleaf projects
    │   ├── simple_app/
    │   ├── data_app/
    │   └── multi_profile_app/
    ├── protocol/
    │   └── lsp_server_test.dart
    ├── providers/
    │   ├── value_completion_test.dart
    │   ├── repository_method_completion_test.dart
    │   ├── qualifier_completion_test.dart
    │   └── diagnostics_test.dart
    └── performance/
        └── completion_latency_test.dart
```

Register the package in the root `pubspec.yaml` workspace (note: `jetleaf_lsp` requires `environment.sdk: ^3.13.0` to match `jetleaf_tools` and `analyzer: ^14.7.0`), and update `publishable.md` and `RELEASE_TRACKER.md`. The VS Code client lives in the sibling `../extensions/` repository (§7).

---

## 3. Language Intelligence Domain Specification

### 3.1 LSP Capabilities

The server advertises a deliberately narrow, high-value capability set:

```json
{
  "textDocumentSync": 2,
  "completionProvider": {
    "triggerCharacters": ["{", ".", ":", "#", "B", "d"],
    "resolveProvider": true
  },
  "hoverProvider": true,
  "definitionProvider": true,
  "referencesProvider": true,
  "codeActionProvider": {
    "codeActionKinds": ["quickfix"]
  },
  "signatureHelpProvider": {
    "triggerCharacters": ["(", ","]
  },
  "diagnosticProvider": {
    "interFileDependencies": true,
    "workspaceDiagnostics": false
  }
}
```

Explicitly excluded in v1: rename, formatting, semantic tokens, inlay hints, document symbols, workspace symbols, and pull diagnostics for the whole workspace. Each is a later, separately justified addition.

### 3.2 Context-to-Intelligence Matrix

| Context at cursor | Completion | Hover | Diagnostics | Code Action | Definition |
|---|---|---|---|---|---|
| `@Value('#{...}')` key segment | Property keys from every active source | Key, resolved value, source file, target type | Unknown key, type mismatch, shadowed key | Create property in `application.yaml`, add profile override, remove redundant default | Key → config declaration |
| `@Value('#{key:...}')` default segment | Type-aware default snippet | Target type and current default | Default incompatible with target type | Remove default | — |
| Repository method name | `PartTree` prefix grammar over entity properties | Parsed criteria, derived operation | Unknown property, invalid keyword, parameter arity, return type | Generate matching parameter list | — |
| `@Qualifier('...')`, `@Pod('...')` | Pod names | Pod type, scope, order, declaring file | Missing pod, ambiguous injection | Remove qualifier, add `@Primary` | Pod name → pod declaration |
| Mapping annotation path | Controller base path + segments + path variables | Resolved method + path | Duplicate method+path | — | Path → handler method |
| `application.yaml` / `.properties` | Known Jetleaf keys, catalog docs | Key docs, type, default | Unknown `jetleaf.*` key, wrong type | Create profile override | Key → Dart usages |
| Project `jetleaf` file | Schema-driven keys | Schema description | Schema violation | Add missing section | — |
| Any Jetleaf annotation | Annotation names in scope | Dart doc comment | Deprecated annotation | Import annotation | Annotation → declaration |

### 3.3 Diagnostic Taxonomy

```dart
enum JetleafDiagnosticCode {
  // @Value and configuration
  unknownPropertyKey,
  propertyTypeMismatch,
  shadowedPropertyKey,
  redundantPropertyDefault,

  // Repository methods
  unknownRepositoryProperty,
  invalidRepositoryKeyword,
  repositoryParameterMismatch,
  repositoryReturnTypeMismatch,

  // Pods
  unknownPodQualifier,
  ambiguousPodInjection,

  // Routes
  duplicateRouteMapping,

  // Configuration files
  unknownJetleafProperty,
  deprecatedProperty,
  invalidProjectConfiguration,
}

enum JetleafSeverity { error, warning, information, hint }
```

The mapping from code to severity is configurable (§8.4). Defaults: parse errors and duplicate mappings are `error`; unknown keys, type mismatches and arity mismatches are `warning`; shadowed keys and redundant defaults are `information`.

---

## 4. Provider Abstraction Hierarchy

Every feature is a provider registered in a single registry. No provider knows about another.

```dart
/// Base contract for every Jetleaf language feature.
abstract interface class JetleafProvider {
  /// Stable identifier used in logs, settings and tests.
  String get id;

  /// Capabilities this provider contributes.
  Set<ProviderCapability> get capabilities;
}

enum ProviderCapability {
  completion,
  hover,
  definition,
  references,
  diagnostics,
  codeAction,
  signatureHelp,
}

// ── Context objects ───────────────────────────────────────────────────────

final class ProviderContext {
  final TextDocument document;
  final int offset;
  final ResolvedUnitResult unit;
  final ProjectIndex index;
  const ProviderContext({
    required this.document,
    required this.offset,
    required this.unit,
    required this.index,
  });
}

// ── Provider contracts ────────────────────────────────────────────────────

abstract interface class CompletionProvider implements JetleafProvider {
  Future<List<CompletionItem>> complete(ProviderContext context);
}

abstract interface class HoverProvider implements JetleafProvider {
  Future<Hover?> hover(ProviderContext context);
}

abstract interface class DiagnosticProvider implements JetleafProvider {
  Future<List<Diagnostic>> diagnose(ProviderContext context);
}

abstract interface class CodeActionProvider implements JetleafProvider {
  Future<List<CodeAction>> actions(ProviderContext context);
}

abstract interface class DefinitionProvider implements JetleafProvider {
  Future<List<Location>> definition(ProviderContext context);
}

abstract interface class SignatureHelpProvider implements JetleafProvider {
  Future<SignatureHelp?> signatureHelp(ProviderContext context);
}

// ── Completion item model ─────────────────────────────────────────────────

enum CompletionItemKind { keyword, property, method, field, classType, value, snippet }

final class CompletionItem {
  final String label;
  final String? detail;
  final String? documentation;
  final String insertText;
  final CompletionItemKind kind;
  final int sortGroup;
  final String? filterText;

  const CompletionItem({
    required this.label,
    required this.insertText,
    required this.kind,
    this.detail,
    this.documentation,
    this.sortGroup = 0,
    this.filterText,
  });
}

// ── Registry ─────────────────────────────────────────────────────────────

final class ProviderRegistry {
  final List<JetleafProvider> _providers = [];

  void register(JetleafProvider provider) => _providers.add(provider);

  List<CompletionProvider> get completionProviders =>
      _providers.whereType<CompletionProvider>().toList();

  List<HoverProvider> get hoverProviders =>
      _providers.whereType<HoverProvider>().toList();

  List<DiagnosticProvider> get diagnosticProviders =>
      _providers.whereType<DiagnosticProvider>().toList();

  List<CodeActionProvider> get codeActionProviders =>
      _providers.whereType<CodeActionProvider>().toList();

  List<DefinitionProvider> get definitionProviders =>
      _providers.whereType<DefinitionProvider>().toList();
}
```

Behavioural rules:

1. Providers are pure with respect to editor state: they receive a context and return results; they never write to the document directly.
2. A provider that throws is isolated; the server logs the error and continues with other providers.
3. Results are merged and deduplicated by `(label, insertText, range)` before being sent to the client.
4. Providers are ordered by registration priority, then by `sortGroup`.
5. Every provider has a golden test with cursor-marked fixtures.

---

## 5. Shared Grammar Engine

The LSP's correctness depends on reusing the runtime's parsers rather than re-implementing them.

### 5.1 Placeholder Grammar

`libraries/jetleaf_core/lib/src/utils/placeholder/placeholder_parser.dart` already understands `#{key}`, `#{key:default}` and nested placeholders (the default prefix in `SystemPropertyUtils.PLACEHOLDER_PREFIX` is `"#{"`; custom prefixes configured on `PropertyResolver` should also be respected). The LSP needs a cursor-oriented view, exposed from `jetleaf_core` rather than duplicated:

```dart
/// Describes where [offset] sits inside a placeholder expression (default `#{...}`).
final class PlaceholderContext {
  final String keyPrefix;
  final String defaultPrefix;
  final bool inDefaultSegment;
  final int keyStart;
  final int keyEnd;

  const PlaceholderContext({
    required this.keyPrefix,
    required this.defaultPrefix,
    required this.inDefaultSegment,
    required this.keyStart,
    required this.keyEnd,
  });
}

abstract interface class PlaceholderCompletionSupport {
  /// Returns null when [offset] is outside a placeholder.
  PlaceholderContext? contextAt(String source, int offset);
}
```

The concrete implementation delegates to the existing parser. If the parser's AST is sufficient, this is a thin adapter; if not, the adapter is added to `jetleaf_core` so both runtime and LSP share it.

### 5.2 PartTree Prefix Grammar

`packages/jetleaf_data/lib/src/query/part_tree.dart` parses complete method names. Completion needs the *prefix* grammar, so the plan extracts a public, cursor-oriented API that both the runtime parser and the LSP consume:

```dart
final class EntityProperty {
  final String name;
  final String type;
  final bool isCollection;
  final bool isNullable;
  const EntityProperty({
    required this.name,
    required this.type,
    this.isCollection = false,
    this.isNullable = true,
  });
}

enum SuggestionKind {
  subject,
  property,
  condition,
  logicalOperator,
  ordering,
  direction,
  limit,
}

final class PartTreeSuggestion {
  final String token;
  final SuggestionKind kind;
  final String description;
  const PartTreeSuggestion(this.token, this.kind, this.description);
}

final class PartTreeError {
  final String message;
  final int start;
  final int end;
  const PartTreeError(this.message, this.start, this.end);
}

final class PartTreeParseResult {
  final PartTree? tree;
  final List<PartTreeError> errors;
  const PartTreeParseResult(this.tree, this.errors);
  bool get isValid => errors.isEmpty;
}

abstract interface class PartTreeGrammar {
  /// Tokens legal after [prefix], constrained by [properties].
  List<PartTreeSuggestion> suggest(String prefix, List<EntityProperty> properties);

  /// Parses a possibly incomplete method name and reports errors with offsets.
  PartTreeParseResult parsePartial(String methodName, List<EntityProperty> properties);
}
```

Grammar states (matching `packages/jetleaf_data/lib/src/query/part_tree.dart` exactly):

```
[subject] (All | [Distinct]? (Top|First [number]?)? [By [property] [condition]
    (And|Or [property] [condition])*]?)
    [OrderBy [property] (Asc|Desc) ([property] (Asc|Desc))*]?
```

- Subjects (`PartSubject`): `find`, `read`, `get`, `query`, `count`, `exists`, `delete`, `remove` (note: `search` is not in `PartSubject` today; add it to `jetleaf_data` first if desired).
- `All` / `AllOrderBy...`, `Distinct`, and `Top`/`First [N]` appear **after** the subject and **before** `By`, not after `OrderBy`.
- Conditions are filtered by property type: `True`/`False` only for booleans, `Before`/`After` for temporal types, `Like`/`Containing`/`StartingWith` for strings, `In`/`NotIn`/`Between` for collections and comparable types.
- At every position the grammar reports exactly which tokens are legal, so completion and diagnostics are two views of the same function.

### 5.3 Parity Contract

The anti-drift gate is an executable test, not a convention:

- For a corpus of method names (valid, invalid and partial), `PartTreeGrammar.parsePartial(name, properties).isValid` agrees with `PartTree.parse(name, metadata)` succeeding.
- For a corpus of placeholder strings, `PlaceholderCompletionSupport.contextAt` agrees with the runtime resolver on whether the key is well-formed and what key it names.

If the runtime grammar changes, the LSP tests fail until both sides are updated together.

---

## 6. Multi-Source Project Model

### 6.1 Index Architecture

```
pubspec.yaml + pubspec.lock + jetleaf
                 │
                 ▼
          JetleafProject ──────► ProjectIndex
                 │                    ├── PropertyIndex      (config files + env + declared keys)
                 │                    ├── PodIndex           (scanner cache: components, annotations)
                 │                    ├── EntityIndex        (classes + fields for data methods)
                 │                    └── RouteIndex         (controllers + mappings)
                 ▼
        ResolvedUnitCache (open files only, via analyzer)
```

Rules:

- The index updates on `workspace/didChangeWatchedFiles` and on document save, never on every keystroke.
- Open documents are resolved by the analyzer after a short debounce (default 150 ms).
- Entries store a file URI and offsets so definition and references are cheap.
- The index is seeded from the existing `.jetleaf` cache when it is fresh, and rebuilt in-process otherwise.
- The index is versioned; a stale version triggers a rebuild rather than serving wrong suggestions.

```dart
final class JetleafProject {
  final Uri root;
  final String name;
  final List<Uri> propertyFiles;
  final List<String> dependencies;
  final JetleafProjectConfiguration configuration;

  const JetleafProject({
    required this.root,
    required this.name,
    required this.propertyFiles,
    required this.dependencies,
    required this.configuration,
  });
}

final class ProjectIndex {
  final PropertyIndex properties;
  final PodIndex pods;
  final EntityIndex entities;
  final RouteIndex routes;

  ProjectIndex({
    required this.properties,
    required this.pods,
    required this.entities,
    required this.routes,
  });

  void update(FileEvent event);
  void rebuild();
}
```

### 6.2 Property Index

```dart
final class PropertyEntry {
  final String key;
  final String? value;
  final Uri source;
  final String? profile;
  final int offset;

  const PropertyEntry({
    required this.key,
    required this.value,
    required this.source,
    required this.offset,
    this.profile,
  });
}

final class PropertyIndex {
  final Map<String, List<PropertyEntry>> _entries = {};

  List<PropertyEntry> keysWithPrefix(String prefix) => _entries.entries
      .where((entry) => entry.key.startsWith(prefix))
      .expand((entry) => entry.value)
      .toList();

  PropertyEntry? exact(String key) => _entries[key]?.firstOrNull;

  List<PropertyEntry> entriesFor(String key) => _entries[key] ?? const [];
}
```

Sources, in descending priority: environment variables, active profile files, `application.{yaml,yml,properties,json}`, and keys declared by configuration classes. The index records the source and profile so hover can say exactly where a value came from.

### 6.3 Pod, Entity and Route Indexes

```dart
final class PodEntry {
  final String name;
  final String type;
  final String? scope;
  final int? order;
  final Uri declaredAt;
  const PodEntry({
    required this.name,
    required this.type,
    required this.declaredAt,
    this.scope,
    this.order,
  });
}

final class PodIndex {
  final List<PodEntry> _pods = [];
  List<PodEntry> all() => List.unmodifiable(_pods);
  PodEntry? byName(String name) => _pods.where((pod) => pod.name == name).firstOrNull;
  List<PodEntry> byType(String type) => _pods.where((pod) => pod.type == type).toList();
}

final class EntityIndex {
  final Map<String, EntityMetadata> _entities = {};
  EntityMetadata? forRepositoryType(String type) => _entities[type];
}

final class RouteEntry {
  final String method;
  final String path;
  final String handler;
  final Uri declaredAt;
  const RouteEntry({
    required this.method,
    required this.path,
    required this.handler,
    required this.declaredAt,
  });
}

final class RouteIndex {
  final List<RouteEntry> _routes = [];
  List<RouteEntry> all() => List.unmodifiable(_routes);
  List<RouteEntry> conflicts() { /* group by method + path */ }
}
```

### 6.4 Configuration Property Catalog

```dart
final class ConfigurationPropertyMetadata {
  final String name;
  final String type;
  final String? defaultValue;
  final String? description;
  final bool deprecated;
  final Uri declaredAt;

  const ConfigurationPropertyMetadata({
    required this.name,
    required this.type,
    required this.declaredAt,
    this.defaultValue,
    this.description,
    this.deprecated = false,
  });
}

abstract interface class ConfigurationPropertyCatalog {
  ConfigurationPropertyMetadata? lookup(String key);
  List<ConfigurationPropertyMetadata> search(String prefix);
}
```

The catalog is a generated JSON asset, produced by `jetleaf_tools` from:

- configuration classes extending `ConfigurationProperty` across the workspace and its dependencies;
- the `JetleafProperty` constants in `jetleaf_core` (for example `JetleafProperty.SERVER_PORT`);
- curated metadata (description, default, deprecation) for framework keys;
- `../extensions/docs/jetleaf.schema.json` for the project file.

Generation is a build step. Hand-editing the catalog is forbidden so it cannot silently drift from the code.

---

## 7. Editor Integration & Protocol

### 7.1 Transport Decision Matrix

This is Phase 0, not an assumption.

| Option | Description | Pros | Cons |
|---|---|---|---|
| **A. Analysis-server plugin** | Extend the official Dart analysis server through its plugin API, if the current SDK exposes completion | Rides the existing server; one client; correct context and performance | Capability set is controlled by the SDK; completion support must be verified |
| **B. Standalone LSP alongside Dart** | A separate `jetleaf_lsp` process; the editor runs both clients for Dart files | Full control of completions and diagnostics | Duplicate/conflicting completion items; two servers on one document; editor configuration complexity |
| **C. Composite/proxy LSP** | `jetleaf_lsp` proxies the Dart server and merges Jetleaf results | Single client; full control | Most complex; must track upstream LSP state; latency adds up |
| **D. VS Code-only middleware** | Patch suggestions inside the VS Code extension | Fastest demo | Not editor-agnostic; fragile against Dart-Code internals |

Decision criteria:

1. Does the SDK plugin API expose `textDocument/completion` and `textDocument/hover`?
2. Can the server access the resolved element model for the open file?
3. Can it coexist with the Dart server without duplicate items?
4. What is the latency cost per keystroke?
5. How hard is packaging for VS Code, Neovim and IntelliJ?

The deliverable is a one-page decision record at `roadmap/decisions/jetleaf_lsp_transport.md`, backed by a spike on the fixture project. **Recommended hypothesis:** Option A only if the supported SDK API exposes the required hooks. Otherwise ship Option B as a narrowly scoped sidecar first: Jetleaf results are emitted only in Jetleaf-specific contexts and never attempt to replace Dart analysis. Option C is explicitly deferred; proxying and merging a fast-moving upstream server is a product of its own, not a fallback implementation detail.

The Phase 0 spike must also prove position encoding (LSP UTF-16 positions versus Dart string offsets), workspace-folder handling, and ownership of diagnostics. These are protocol contracts, not editor polish: a wrong conversion corrupts edits and a sidecar must not publish diagnostics for rules already owned by Dart analysis.

### 7.2 VS Code Client

A sibling extension (`jetleaf.language`) keeps the existing runner panel stable. It shares `../extensions/shared` and reads the project `jetleaf` file like the current extensions.

```json
{
  "activationEvents": ["onLanguage:dart", "workspaceContains:**/pubspec.yaml"],
  "contributes": {
    "commands": [
      { "command": "jetleaf.lsp.restart", "title": "Jetleaf: Restart language server" },
      { "command": "jetleaf.lsp.reindex", "title": "Jetleaf: Reindex project" },
      { "command": "jetleaf.lsp.showOutput", "title": "Jetleaf: Show language server output" }
    ],
    "configuration": {
      "title": "Jetleaf Language Server",
      "properties": {
        "jetleaf.lsp.enabled": { "type": "boolean", "default": true },
        "jetleaf.lsp.trace.server": {
          "type": "string",
          "enum": ["off", "messages", "verbose"],
          "default": "off"
        }
      }
    }
  }
}
```

The client starts the server with `dart run jetleaf_lsp` (or a bundled snapshot), forwards configuration via `workspace/didChangeConfiguration`, and surfaces server logs in an output channel.

### 7.3 Neovim / Helix

Plain LSP; no plugin-specific code is required.

```lua
vim.lsp.start({
  name = 'jetleaf_lsp',
  cmd = { 'dart', 'run', 'jetleaf_lsp' },
  root_dir = vim.fs.dirname(vim.fs.find({ 'pubspec.yaml' }, { upward = true })[1]),
  filetypes = { 'dart' },
})
```

### 7.4 IntelliJ

JetBrains supports LSP through plugins (2023.2+). A thin Jetleaf plugin can launch the server. This is a later phase, after the VS Code experience is solid.

### 7.5 Protocol Lifecycle & Performance

- `initialize` → `initialized` → document traffic → `shutdown` → `exit`, with correct exit codes.
- Requests are cancellable (`$/cancelRequest`); providers check a cancellation token between expensive steps.
- Document changes are incremental (full sync is a fallback for bundled files only).
- All server logs go to stderr, never stdout, to avoid corrupting JSON-RPC framing.
- Latency budgets are enforced in CI (§9).

| Operation | Target |
|---|---|
| Server cold start | < 2 s on a medium project |
| Completion p95 | < 100 ms |
| Hover p95 | < 50 ms |
| Diagnostics after edit | < 300 ms (debounced) |
| Incremental reindex after save | < 50 ms |
| Memory, 100k-line workspace | < 200 MB |

---

## 8. Extensibility: Overriding Built-In Implementations

### 8.1 Custom Completion Provider

```dart
@Component()
final class TenantCompletionProvider implements CompletionProvider {
  final TenantRegistry tenants;

  TenantCompletionProvider(this.tenants);

  @override
  String get id => 'tenant-completion';

  @override
  Set<ProviderCapability> get capabilities => {ProviderCapability.completion};

  @override
  Future<List<CompletionItem>> complete(ProviderContext context) async {
    if (!context.isInsideAnnotationArgument('Tenant')) return const [];

    return tenants.all().map(
      (tenant) => CompletionItem(
        label: tenant.id,
        insertText: tenant.id,
        kind: CompletionItemKind.value,
        detail: tenant.region,
        documentation: tenant.description,
      ),
    ).toList();
  }
}
```

### 8.2 Custom Property Source

```dart
/// LSP-specific property source contract (distinct from `jetleaf_core`'s
/// `abstract class PropertySource<T>` to avoid name collisions).
abstract interface class LspPropertySource {
  String get name;
  int get priority;
  Future<Iterable<PropertyEntry>> load(JetleafProject project);
}

@Component()
final class VaultPropertySource implements LspPropertySource {
  final VaultClient vault;

  VaultPropertySource(this.vault);

  @override
  String get name => 'vault';

  @override
  int get priority => 100;

  @override
  Future<Iterable<PropertyEntry>> load(JetleafProject project) async {
    final secrets = await vault.read('secret/${project.name}');
    return secrets.entries.map(
      (entry) => PropertyEntry(
        key: entry.key,
        value: entry.value,
        source: Uri.parse('vault://${project.name}'),
        offset: 0,
      ),
    );
  }
}
```

### 8.3 Custom Diagnostic Rule

```dart
@Component()
final class DeprecatedPropertyDiagnostic implements DiagnosticProvider {
  @override
  String get id => 'deprecated-property';

  @override
  Set<ProviderCapability> get capabilities => {ProviderCapability.diagnostics};

  @override
  Future<List<Diagnostic>> diagnose(ProviderContext context) async {
    final placeholder = context.placeholderAtCursor;
    if (placeholder == null) return const [];

    final metadata = context.index.properties.metadataFor(placeholder.keyPrefix);
    if (metadata == null || !metadata.deprecated) return const [];

    return [
      Diagnostic(
        code: JetleafDiagnosticCode.deprecatedProperty,
        severity: JetleafSeverity.warning,
        message: 'Property "${metadata.name}" is deprecated.',
        range: context.placeholderRange,
      ),
    ];
  }
}
```

### 8.4 Configuration

```yaml
jetleaf:
  lsp:
    enabled: true
    completion:
      property-keys: true
      repository-methods: true
      max-items: 200
    diagnostics:
      unknown-property: warning
      type-mismatch: warning
      duplicate-route: error
    index:
      include-dependencies: true
      watch: true
      debounce-ms: 150
```

```dart
@Pod()
final class LspProperties {
  final bool enabled;
  final bool propertyCompletion;
  final bool repositoryMethodCompletion;
  final int maxCompletionItems;
  final JetleafSeverity unknownPropertySeverity;
  final JetleafSeverity typeMismatchSeverity;
  final JetleafSeverity duplicateRouteSeverity;
  final bool includeDependencies;
  final int debounceMs;

  LspProperties({
    @Value('#{jetleaf.lsp.enabled:true}') this.enabled = true,
    @Value('#{jetleaf.lsp.completion.property-keys:true}') this.propertyCompletion = true,
    @Value('#{jetleaf.lsp.completion.repository-methods:true}') this.repositoryMethodCompletion = true,
    @Value('#{jetleaf.lsp.completion.max-items:200}') this.maxCompletionItems = 200,
    @Value('#{jetleaf.lsp.diagnostics.unknown-property:warning}') this.unknownPropertySeverity = JetleafSeverity.warning,
    @Value('#{jetleaf.lsp.diagnostics.type-mismatch:warning}') this.typeMismatchSeverity = JetleafSeverity.warning,
    @Value('#{jetleaf.lsp.diagnostics.duplicate-route:error}') this.duplicateRouteSeverity = JetleafSeverity.error,
    @Value('#{jetleaf.lsp.index.include-dependencies:true}') this.includeDependencies = true,
    @Value('#{jetleaf.lsp.index.debounce-ms:150}') this.debounceMs = 150,
  });
}
```

---

## 9. Verification & Testing Strategy

1. **Protocol Tests**: `initialize`/`initialized`/`shutdown`/`exit`, capability negotiation, incremental document sync, request cancellation, and malformed JSON-RPC messages. The server must never write logs to stdout.
2. **Golden Completion Tests**: Fixture files carry cursor markers (`|`); the test snapshots labels, kinds, insert texts, details and diagnostics. Snapshots are reviewed in code review like any other diff.
3. **Grammar Parity Tests**: For a corpus of method names, `PartTreeGrammar.parsePartial` agrees with `PartTree.parse`; for placeholder strings, `PlaceholderCompletionSupport` agrees with the runtime resolver. This is the anti-drift gate.
4. **Provider Tests**: Unknown property, type mismatch, invalid keyword, parameter arity, return-type mismatch, missing/ambiguous pod, duplicate route, unknown config key. Each diagnostic has a positive and a negative fixture.
5. **Quick-Fix Tests**: Apply the code action, then assert the resulting file content and that the diagnostic disappears.
6. **Cross-File Tests**: A property declared in a profile file completes in `@Value`; an entity field declared in another library completes in a repository method; a controller base path contributes to route completion.
7. **Editor Smoke Tests**: The VS Code extension activates, starts the server, and receives one completion (integration test with `@vscode/test-electron`).
8. **Performance Tests**: p95 completion latency on the fixture project fails CI when it exceeds the budget; memory is measured after a full index.
9. **Leak and Lifecycle Tests**: After `shutdown`/`exit`, no timers, file watchers or analyzer contexts remain alive.

---

## Appendix A: Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 0 | Spike and transport decision record | Option chosen and proven on the fixture project; latency measured |
| 1 | LSP skeleton | `initialize`/`shutdown`, incremental sync, diagnostics pass-through, stdio transport, protocol tests |
| 2 | Project index | Property, pod, entity and route indexes built from the cache; incremental update on save |
| 3 | `@Value` intelligence | Completion, hover, definition and diagnostics for placeholders; golden tests |
| 4 | Shared `PartTreeGrammar` and data-method intelligence | Prefix grammar extracted; completion, signature help and diagnostics; parity tests |
| 5 | Pod/qualifier and route completion | Completion, hover and diagnostics; ambiguity and duplicate-route checks |
| 6 | Config-file completion and code actions | YAML/properties keys, project-file schema, create-property and generate-method fixes |
| 7 | VS Code client | Extension activates the server, settings, commands, packaging, smoke test |
| 8 | Hardening and benchmarks | Latency and memory budgets met; docs written |
| 9 | IntelliJ/Neovim docs and release | Neovim snippet verified; IntelliJ plugin scoped; package and extension published |

Phases 3 and 4 are the product wedge and ship first even if later phases slip.

## Appendix B: Risk Register

| Risk | Impact | Mitigation |
|---|---|---|
| Analysis-server plugin API cannot do completion | Delayed integration | Phase 0 spike; ship the Jetleaf-context sidecar (Option B); composite proxy remains a separately approved project |
| Duplicate completion items alongside the Dart server | Bad UX | Prefer plugin/composite; if standalone, deduplicate and test item ordering |
| Analyzer version drift (`jetleaf_tools` pins `^14.7.0`) | Build breaks | Pin the LSP to the same analyzer range as tools; upgrade together |
| Index staleness after external edits | Wrong suggestions | Watch files; version index entries; expose a reindex command |
| Shared grammar drifts from runtime | IDE and runtime disagree | Parity tests in CI; runtime imports the same grammar module |
| Completion slow on large monorepos | Users disable it | Incremental indexes, caching, debounce, CI latency budget |
| Cursor-context detection fails on invalid code | No suggestions while typing | Analyzer recovery, token-scan fallback, fuzz with broken fixtures |
| Scope creep into a full IDE | Never ships | Non-goals in §1.4; phases gate scope |
| VS Code / Dart-Code internals change | Extension breaks | Depend only on public LSP and extension APIs |
| Property catalog drifts | Wrong keys | Generate it from configuration classes and `JetleafProperty`; never hand edit |
| LSP protocol bugs | Editor hangs | Use a proven protocol library or a strictly tested JSON-RPC layer; test cancellation |
| Test flakiness | Lost trust | Deterministic fixtures, no sleeps, golden snapshots reviewed |

## Appendix C: Open Decisions

| Decision | Options | Recommendation |
|---|---|---|
| Transport | Plugin vs standalone vs composite | Decide after the Phase 0 spike; Option A if SDK supports completion, otherwise Option B sidecar first (Option C deferred) |
| Package location | `packages/jetleaf_lsp` vs `../extensions/lsp` | `packages/jetleaf_lsp` for the server; client in sibling `../extensions/` |
| First editor | VS Code vs Neovim vs IntelliJ | VS Code (largest Jetleaf/Flutter audience) |
| Extension shape | Extend existing `jetleaf` extension vs new `jetleaf.language` | New sibling extension for stability |
| Property catalog | Generated asset vs checked-in Dart constant | Generated JSON asset by `jetleaf_tools` |
| Minimum SDK | Root `^3.9.0` vs `jetleaf_tools` `^3.13.0` | Match the analyzer requirement; align with tools |
| Publish target | pub.dev vs bundled binary | pub.dev for the server, VSIX/Marketplace for the client |
