import 'dart:io';

import '../builder/runtime_builder.dart';
import '../cache/cache_aware_scanner.dart';
import '../scanner/application_runtime_scanner.dart';
import '../scanner/runtime_scanner.dart';
import '../scanner/runtime_scanner_configuration.dart';
import '../scanner/runtime_scanner_summary.dart';
import 'package:jetleaf_core/lang.dart';
import './registrar.dart';

/// {@template jetleaf_tools_runner_reset_runtime_declarations}
/// Clears the in-isolate declaration caches so the next [runScan] rebuilds
/// them from the current libraries instead of merging into stale state.
///
/// The runtime keeps derived caches (names, types, subclasses, annotated
/// methods) built from its materialized libraries. After a hot reload those
/// entries can describe the previous version of the code: removed classes stay
/// resolvable and modified ones keep old metadata alongside the new. This
/// function calls `Runtime.cleanup()`, which clears those caches and rewinds
/// the "cache warmed" flag so they are repopulated on demand.
///
/// It is used by the generated `jl dev` entry stubs after a hot reload. It is
/// synchronous, takes no arguments and returns nothing; already materialized
/// source libraries are kept, only the derived caches are discarded.
///
/// ### See Also
/// - [Runtime]
/// - [runScan]
/// {@endtemplate}
void resetRuntimeDeclarations() => Runtime.cleanup();

/// {@template jetleaf_tools_runner_run_scan}
/// Runs a full application runtime scan and populates the in-isolate [Runtime].
///
/// This is the entry point real applications and the `jl` tooling use to turn
/// Dart sources into Jetleaf's runtime model. It resolves the project root,
/// optionally prepares the development runtime and its generated AOT registrar,
/// builds an effective [RuntimeScannerConfiguration], wraps the scanner in
/// [CacheAwareScanner] when caching is enabled, and finally delegates to
/// [RuntimeScanner.scan].
///
/// The declarations discovered by the scan are registered into [Runtime] as a
/// side effect, so later reflection lookups see the scanned types, hints and
/// declarations.
///
/// ### Parameters
/// - [source]: optional project root to scan. When omitted,
///   `resolveProjectRoot` derives it from the running script and the current
///   directory.
/// - [config]: optional configuration whose values are merged into
///   production-safe defaults (see [Behavior]). Fields it does not set fall
///   back to the defaults.
/// - [forceLoadLibraries]: eager library loading for deep reflection or
///   debugging. It is used only when [config] does not set
///   [RuntimeScannerConfiguration.forceLoadLibraries]; the config value wins.
/// - [onInfo], [onWarning], [onError]: logging callbacks. When omitted, the
///   default [ApplicationRuntimeScanner] prints `(∞INFO∞)`, `(∞WARN∞)` and
///   `(∞ERROR∞)` prefixed messages to stdout, handling the overwrite flag with
///   a carriage return.
/// - [args]: raw arguments forwarded unchanged to [RuntimeScanner.scan], where
///   generators and feature toggles may read them.
/// - [configuredScanner]: a scanner to use instead of building an
///   [ApplicationRuntimeScanner]. The logging callbacks are not forwarded to
///   it; they only reach the [CacheAwareScanner] wrapper when caching is
///   enabled, so pass callbacks to the scanner itself if you need them.
/// - [overrideConfig]: when `true` and [config] is non-null, [config] is used
///   as-is and the merged defaults are discarded. When [config] is null the
///   flag has no effect.
///
/// ### Returns
/// The [RuntimeScannerSummary] produced by the scan: build time, collected
/// infos, warnings and errors, raw logs and generated files.
///
/// ### Behavior
/// The merged configuration always:
/// - defaults `skipTests` to `true` and `reload` to `true`;
/// - keeps the built-in exclusions (`collection`, `analyzer`,
///   `_fe_analyzer`, and regexes for `example`, `test`, `tool`, `benchmark`,
///   `.dart_tool` and `build`) and appends
///   [RuntimeScannerConfiguration.packagesToExclude];
/// - copies the caller's additions, removals, file and class filters,
///   tree-shaking, asset/package update flags and output path;
/// - defaults `outputPath` to `Constant.GENERATED_OUTPUT_PATH`.
///
/// Fields that are not copied (`enableCaching`, `maxConcurrentLoads`,
/// `buildMode`, the asset extension settings and `tryOutsideIsolate`) keep the
/// [RuntimeScannerConfiguration] constructor defaults; in particular caching is
/// on unless [config] is passed with [overrideConfig] and turns it off.
///
/// In a development runtime with an empty [Runtime], the function first calls
/// `ensureDevelopmentRuntime` (without an AOT registrar) and then invokes any
/// registrar bound for this isolate with a `null` factory. In production or AOT
/// runtimes this preparation is skipped.
///
/// ### Notes
/// - With the default [ApplicationRuntimeScanner], a scan while [Runtime] is
///   already populated returns an empty summary instead of rescanning.
/// - Errors from the scanner propagate; `ensureDevelopmentRuntime` itself
///   swallows its own failures.
///
/// ### Example
/// ```dart
/// final summary = await runScan(
///   source: Directory('lib'),
///   config: RuntimeScannerConfiguration(enableTreeShaking: true),
/// );
///
/// print('Scan finished at ${summary.getBuildTime()}');
/// print('${summary.getInfos().length} info messages');
/// ```
///
/// ### See Also
/// - [ApplicationRuntimeScanner]
/// - [RuntimeScannerConfiguration]
/// - [RuntimeScannerSummary]
/// - [Runtime]
/// - [resetRuntimeDeclarations]
/// {@endtemplate}
Future<RuntimeScannerSummary> runScan({
  Directory? source,
  RuntimeScannerConfiguration? config,
  bool forceLoadLibraries = false,
  OnLogged? onInfo,
  OnLogged? onWarning,
  OnLogged? onError,
  List<String> args = const [],
  RuntimeScanner? configuredScanner,
  bool overrideConfig = false,
}) async {
  final defaultConfig = RuntimeScannerConfiguration(
    skipTests: config?.skipTests ?? true,
    reload: config?.reload ?? true,
    packagesToScan: config?.packagesToScan ?? [],
    packagesToExclude: [
      'collection',
      'analyzer',
      '_fe_analyzer',
      "r:.*/example/.*",
      "r:.*/test/.*",
      "r:.*/tool/.*",
      "r:.*/benchmark/.*",
      "r:.*/.dart_tool/.*",
      "r:.*/build/.*",
      ...config?.packagesToExclude ?? [],
    ],
    additions: config?.additions ?? [],
    updateAssets: config?.updateAssets ?? false,
    writeDeclarationsToFiles: config?.writeDeclarationsToFiles ?? false,
    forceLoadLibraries: config?.forceLoadLibraries ?? forceLoadLibraries,
    scanClasses: config?.scanClasses ?? [],
    filesToScan: config?.filesToScan ?? [],
    filesToExclude: config?.filesToExclude ?? [],
    enableTreeShaking: config?.enableTreeShaking ?? false,
    excludeClasses: config?.excludeClasses ?? [],
    updatePackages: config?.updatePackages ?? false,
    removals: config?.removals ?? [],
    outputPath: config?.outputPath ?? Constant.GENERATED_OUTPUT_PATH,
  );

  final effectiveConfig = overrideConfig
    ? config ?? defaultConfig
    : defaultConfig;
  final useCaching = effectiveConfig.enableCaching;

  final effectiveSource = resolveProjectRoot(source);
  if (isDevelopmentRuntime() && !Runtime.isPopulated) {
    await ensureDevelopmentRuntime(
      projectRoot: effectiveSource,
      hasAotRegistrar: false,
      isRunningFromDill: System.isRunningFromDill(),
    );
    final registrar = getBoundAotRegistrar();
    if (registrar != null) {
      await registrar(null);
    }
  }

  final innerScanner = configuredScanner ?? ApplicationRuntimeScanner(
    onInfo: onInfo ?? (msg, overwrite) => print("(∞INFO∞) ${overwrite ? '\r$msg' : msg}"),
    onWarning: onWarning ?? (msg, overwrite) => print("(∞WARN∞) ${overwrite ? '\r$msg' : msg}"),
    onError: onError ?? (msg, overwrite) => print("(∞ERROR∞) ${overwrite ? '\r$msg' : msg}"),
  );

  final scanner = useCaching ? CacheAwareScanner(
    inner: innerScanner,
    source: effectiveSource,
    onInfo: onInfo,
    onWarning: onWarning,
    onError: onError,
  ) : innerScanner;

  return await scanner.scan(effectiveConfig, args, source: effectiveSource);
}