## 1.0.0

### Added

- `PluginExtension` and `AbstractPluginExtension`, the build extension contract and its default base.
- `PluginContext` with the discovered files, declaration model, analyzer, package graph, artifact and diagnostic sinks, and the reachability view.
- `PluginPhase`, `PluginMode`, `PluginApiVersion` and `PluginApiVersionRange` for the build pipeline vocabulary.
- `PluginFileSet` and `PluginReachability`, the host data views.
- `AnalyzerService`, `PackageGraphService`, `ArtifactSink` and `DiagnosticSink` contracts.
- `PluginException` with cycle, unknown dependency, duplicate id, unsupported API version, missing extension and execution errors.
- `AotSubRegistrarWriter`, the shared base for AOT registry code generation (headers, identifier validation, naming, component-scan resolution and collection signatures).
- `PluginConventions`, documenting the `lib/_plugin/` convention for plugin implementations.

### Post-release updates

- The extension model was finalised: `PluginExtension`, `AbstractPluginExtension`, `PluginApiVersion`, `PluginMode`, `PluginPhase`, `PluginFileSet` and `PluginReachability` were aligned with the phase-aware pipeline in `jetleaf_tools`.
- `PluginContext` now surfaces the discovered files, declaration model, analyzer, package graph, artifact and diagnostic sinks, and the reachability view as one host data object.
- `PluginException` gained the cycle, unknown dependency, duplicate id, unsupported API version, missing extension and execution variants.
- README rewritten and condensed.