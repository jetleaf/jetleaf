import 'dart:io';

import 'package:path/path.dart' as p;

import '../manager/cacheable_manager.dart';
import '../writer/cacheable_writer.dart';
import 'package:jetleaf_core/lang.dart';
import '../../builder/reachability.dart';
import '../../builder/runtime_manifest.dart';
import '../../aot/aot_registrar_writer.dart';
import './declaration_builder.dart';
import './discovered_files.dart';
import './file_discovery.dart';
import '../../aot/aot_proxy_writer.dart';
import '../../plugin/services/analyzer_service.dart';
import '../../plugin/output/artifact_sink.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import '../../plugin/host/plugin_extension_host.dart';
import '../../plugin/registry/plugin_extension_order_resolver.dart';
import '../../plugin/registry/plugin_extension_registry.dart';
import '../../plugin/catalog/plugin_extension_catalog.dart';
import '../../plugin/context/plugin_context_builder.dart';
import '../../plugin/output/diagnostic_sink.dart';
import '../../plugin/output/extension_log_session.dart';
import '../../plugin/project/project_extension_snapshot.dart';
import '../../plugin/services/package_graph_service.dart';
import '../../plugin/project/project_extension_discoverer.dart';
import '../../plugin/project/project_extension_entrypoint_writer.dart';
import 'package:jetleaf_core/logging.dart';

/// {@template jetleaf_tools_early_plugin_phases}
/// Phases that can still change the source tree and must run before
/// reachability.
///
/// `discovery`, `analysis` and `generation` are the phases that can add or
/// reshape sources. Anything they write has to be discovered, analyzed,
/// cached, walked by reachability and finally registered, so they run right
/// after proxy emission and before [ReachabilityAnalyzer].
///
/// ### See Also
/// - [latePluginPhases]
/// - [runPluginPhases]
/// {@endtemplate}
const Set<PluginPhase> earlyPluginPhases = {
  PluginPhase.discovery,
  PluginPhase.analysis,
  PluginPhase.generation,
};

/// {@template jetleaf_tools_late_plugin_phases}
/// Phases that consume the reachability result and the AOT registrar output.
///
/// `pruning`, `persistence`, `registration` and `finalization` run after
/// [AotRegistrarWriter], so their context carries the reachability result and
/// the final AOT registration state.
///
/// ### See Also
/// - [earlyPluginPhases]
/// - [runPluginPhases]
/// {@endtemplate}
const Set<PluginPhase> latePluginPhases = {
  PluginPhase.pruning,
  PluginPhase.persistence,
  PluginPhase.registration,
  PluginPhase.finalization,
};

/// {@template jetleaf_tools_build_source_index}
/// Discovery result and declaration model for one build pass.
///
/// Returned by [reindexProject] so a caller can replace both values together:
/// the files a declaration was built from and the declarations themselves must
/// never drift apart.
/// {@endtemplate}
final class BuildSourceIndex {
  /// {@template jetleaf_tools_build_source_index_files}
  /// Sources discovered for this pass.
  /// {@endtemplate}
  final DiscoveredFiles files;

  /// {@template jetleaf_tools_build_source_index_components}
  /// Declarations built from [files].
  /// {@endtemplate}
  final List<ClassDeclaration> components;

  /// {@template jetleaf_tools_build_source_index_constructor}
  /// Creates an index from a discovery result and its declarations.
  /// {@endtemplate}
  const BuildSourceIndex({
    required this.files,
    required this.components,
  });
}

/// {@template jetleaf_tools_phase_scoped_plugin_extension}
/// A [PluginExtension] view that joins only a subset of its phases.
///
/// The host executes every phase an extension declares, so running only the
/// early (or only the late) part of the pipeline needs a restricted view.
/// This wrapper delegates identity, version, priority, best-effort and [run]
/// to the wrapped extension, but reports only [phases] from [resolvePhases].
///
/// Dependencies that point outside the slot are dropped from
/// [resolveRunsAfter]: they can only refer to extensions that are not part of
/// this host run, and phase order already covers dependencies in other phases.
/// {@endtemplate}
final class PhaseScopedPluginExtension implements PluginExtension {
  /// {@template jetleaf_tools_phase_scoped_plugin_extension_delegate}
  /// Extension whose work is executed.
  /// {@endtemplate}
  final PluginExtension _delegate;

  /// {@template jetleaf_tools_phase_scoped_plugin_extension_phases}
  /// Phases this view exposes to the host.
  /// {@endtemplate}
  final Set<PluginPhase> _phases;

  /// {@template jetleaf_tools_phase_scoped_plugin_extension_sibling_ids}
  /// Ids of every extension in the same host run.
  ///
  /// Used to keep only dependencies the resolver can actually see.
  /// {@endtemplate}
  final Set<String> _siblingIds;

  /// {@template jetleaf_tools_phase_scoped_plugin_extension_constructor}
  /// Creates a restricted view over [delegate].
  ///
  /// ### Parameters
  /// - [delegate]: the extension to run.
  /// - [phases]: the phases to expose; must be a subset of the delegate's.
  /// - [siblingIds]: ids present in the same host run.
  /// {@endtemplate}
  PhaseScopedPluginExtension(
    this._delegate,
    Set<PluginPhase> phases,
    this._siblingIds,
  ) : _phases = Set.unmodifiable(phases);

  @override
  String obtainId() => _delegate.obtainId();

  @override
  String readVersion() => _delegate.readVersion();

  @override
  PluginApiVersionRange readSupportedApiVersions() => _delegate.readSupportedApiVersions();

  @override
  Set<PluginPhase> resolvePhases() => _phases;

  @override
  List<String> resolveRunsAfter() =>
      _delegate.resolveRunsAfter().where(_siblingIds.contains).toList();

  @override
  int resolvePriority() => _delegate.resolvePriority();

  @override
  bool isBestEffort() => _delegate.isBestEffort();

  @override
  Future<void> run(PluginContext context) => _delegate.run(context);
}

/// {@template jetleaf_tools_run_plugin_phases}
/// Runs [extensions] for the phases in [phases] against [context].
///
/// Each extension is wrapped in a [PhaseScopedPluginExtension] restricted to
/// its intersection with [phases], so an extension that joins several pipeline
/// slots runs once per slot with only that slot's phases.
///
/// ### Parameters
/// - [extensions]: the configured extensions.
/// - [phases]: the pipeline slot to execute, usually [earlyPluginPhases] or
///   [latePluginPhases].
/// - [context]: the context handed to every extension.
/// - [onRunStart]: optional observer called before each extension runs.
/// - [onRunEnd]: optional observer called after each extension finishes.
///
/// ### Returns
/// `true` when at least one extension ran, `false` when nothing joined
/// [phases]. Callers use this to decide whether generated sources may exist.
///
/// ### Throws
/// The same errors as [PluginExtensionHost.run], including
/// [PluginExecutionException] for a non-best-effort failure.
/// {@endtemplate}
Future<bool> runPluginPhases({
  required List<PluginExtension> extensions,
  required Set<PluginPhase> phases,
  required PluginContext context,
  void Function(PluginExtension extension, PluginPhase phase)? onRunStart,
  void Function(PluginExtensionRun run)? onRunEnd,
}) async {
  final selectedById = <String, Set<PluginPhase>>{};
  for (final extension in extensions) {
    final selected = extension.resolvePhases().where(phases.contains).toSet();
    if (selected.isNotEmpty) selectedById[extension.obtainId()] = selected;
  }
  if (selectedById.isEmpty) return false;

  final siblingIds = selectedById.keys.toSet();
  final scoped = <PluginExtension>[
    for (final extension in extensions)
      if (selectedById.containsKey(extension.obtainId()))
        PhaseScopedPluginExtension(
          extension,
          selectedById[extension.obtainId()]!,
          siblingIds,
        ),
  ];

  final host = DefaultBuildExtensionHost(
    DefaultBuildExtensionRegistry(scoped),
    const DefaultBuildExtensionOrderResolver(),
    onRunStart: onRunStart,
    onRunEnd: onRunEnd,
  );
  final outcome = await host.run(context);

  for (final diagnostic in outcome.diagnostics) {
    print('  ${diagnostic.format()}');
  }

  return outcome.runs.isNotEmpty;
}

/// {@template jetleaf_tools_reindex_project}
/// Re-runs discovery and analysis over [projectRoot].
///
/// This is the same pass the proxy-emission stage performs: a fresh
/// [FileDiscovery] scan followed by a fresh [DeclarationBuilder] model. It is
/// used after an extension wrote sources so the new files become part of the
/// declarations, cache, reachability walk and AOT registry.
///
/// ### Parameters
/// - [projectRoot]: project being built.
/// - [packageName]: package name used to resolve `package:` URIs.
/// - [discovery]: the discovery instance used by the build.
///
/// ### Returns
/// The refreshed files and declarations.
/// {@endtemplate}
Future<BuildSourceIndex> reindexProject({
  required Directory projectRoot,
  required String packageName,
  required FileDiscovery discovery,
}) async {
  final files = await discovery.discover(
    skipTests: false,
    packagesToExclude: [],
    packagesToScan: [],
    filesToExclude: [],
  );
  final components = await DeclarationBuilder().build(
    files: files,
    packageName: packageName,
  );

  return BuildSourceIndex(files: files, components: components);
}

/// {@macro jetleaf_tools_build_command}
///
/// [args] are the raw CLI arguments; [root] overrides the project directory
/// and defaults to the current working directory.
///
/// The package name is read from `pubspec.yaml` (falling back to
/// [Constant.UNKNOWN_PACKAGE_NAME]) and is used to resolve `package:` URIs and
/// to name generated registries.
///
/// ### Phases
/// 1. **Discovery** — [FileDiscovery] lists project, test and dependency
///    sources.
/// 2. **Analysis** — [DeclarationBuilder] turns the files into declarations.
/// 3. **Proxy emission** — [AotProxyWriter] writes interceptor proxies for
///    stereotype components. When anything was written, discovery and
///    analysis run again so the proxies are part of the declarations, cache,
///    manifest and AOT registry; the reachability pass below must see them or
///    every proxy is pruned as unreachable.
/// 4. **Early extensions** — extensions joining [earlyPluginPhases]
///    (discovery, analysis, generation) run next, then the project/dependency
///    extension subprocess. Discovery and analysis run again when either wrote
///    sources, so generated files join the declarations before reachability.
/// 5. **Reachability** (unless `--skip-tree-shaking`) — [ReachabilityAnalyzer]
///    computes reachable and pruned paths and [writeReachabilityReport]
///    persists the report. Components are filtered only when the analysis
///    produced no unresolved imports; otherwise everything is kept.
/// 6. **Cache** — [CacheWriter] writes the declarations for the selected
///    fingerprint.
/// 7. **Manifest** — [RuntimeManifest] and [RuntimeManifestStore] record the
///    build identity, counts and entries for the launcher.
/// 8. **AOT registrar** — [AotRegistrarWriter] emits the compile-time pod
///    registrations.
/// 9. **Late extensions** — extensions joining [latePluginPhases] (pruning,
///    persistence, registration, finalization) run last, with the
///    reachability result in their context.
///
/// ### Returns
/// `0` on success. Failures propagate as exceptions rather than returning a
/// non-zero exit code.
Future<int> runBuild(List<String> args, {Directory? root}) async {
  final projectRoot = root ?? Directory.current;
  final pubspecFile = File('${projectRoot.path}/${Constant.PUBSPEC_YAML_FILE_NAME}');
  var packageName = Constant.UNKNOWN_PACKAGE_NAME;

  if (pubspecFile.existsSync()) {
    final content = pubspecFile.readAsStringSync();
    for (final line in content.split('\n')) {
      if (line.trimLeft().startsWith('name:')) {
        packageName = line.split(':').last.trim();
        break;
      }
    }
  }

  final forTests = args.contains('--test');
  final treeShaking = !args.contains('--skip-tree-shaking');
  const extensionFlag = '--extension=';
  final extensionIds = <String>[
    for (final arg in args)
      if (arg.startsWith(extensionFlag)) arg.substring(extensionFlag.length),
  ];

  print('Scanning $packageName ...');

  // 1. Discovery
  print('  Discovery ...');
  final discovery = FileDiscovery(projectRoot);
  var files = await discovery.discover(
    skipTests: false,
    packagesToExclude: [],
    packagesToScan: [],
    filesToExclude: [],
  );
  print('  Found ${files.dartFiles.length} files');

  // 2. Analysis
  print('  Analysis ...');
  var components = await DeclarationBuilder().build(
    files: files,
    packageName: packageName,
  );

  // 2.5 Emit Interceptable proxies for stereotype-annotated components, then
  // re-run discovery+analysis so the proxies are part of the declarations,
  // cache and AOT registry.
  final proxyCount = await AotProxyWriter().emitProjectProxies(
    projectRoot: projectRoot,
    packageName: packageName,
    log: print,
    components: components,
  );
  if (proxyCount > 0) {
    print('  Proxy emission: $proxyCount proxies written');
    final index = await reindexProject(
      projectRoot: projectRoot,
      packageName: packageName,
      discovery: discovery,
    );
    // The proxy files are written after the initial discovery — the
    // reachability pass below must see them, or every proxy is pruned as
    // unreachable (nothing imports them; they are reached only through the
    // AOT declaration cache).
    files = index.files;
    components = index.components;
  }

  // 2.6 Run extensions that can still change the source tree before
  // reachability, then fold their output back into the declaration model.
  // Built-in extensions are opt-in through --extension=<id>; project
  // extensions are discovered from the declarations.
  final extensions = extensionIds.isEmpty
    ? const <PluginExtension>[]
    : PluginExtensionCatalog.create(extensionIds);

  if (extensions.isNotEmpty) {
    print('  Discovered ${extensions.length} extension${extensions.length == 1 ? '' : 's'}');
    final analyzerService = SharedAnalyzerService(projectRoot);
    try {
      // Reachability is deliberately absent: it has not been computed yet,
      // and an early extension must treat every source as live.
      final context = PluginContextBuilder()
        .setProjectRoot(projectRoot)
        .setPackageName(packageName)
        .setMode(forTests ? PluginMode.test : PluginMode.build)
        .setArguments(args)
        .setLogger(LogFactory.getLog('build'))
        .setFiles(files)
        .setComponents(components)
        .setAnalyzer(analyzerService)
        .setPackages(DefaultPackageGraphService.fromDiscoveredFiles(files))
        .setArtifacts(FileArtifactSink(projectRoot))
        .setDiagnostics(CollectingDiagnosticSink())
        .build();

      final logListener = attachExtensionLogging(context.readLogger(), args);
      final ran = await runPluginPhases(
        extensions: extensions,
        phases: earlyPluginPhases,
        context: context,
        onRunStart: (extension, phase) {
          logListener?.activeExtensionId = extension.obtainId();
          print('  Running extension ${extension.obtainId()} (${phase.name}) ...');
        },
        onRunEnd: (run) => logListener?.activeExtensionId = null,
      );

      if (ran) {
        print('  Early extensions wrote sources; re-indexing ...');
        final index = await reindexProject(
          projectRoot: projectRoot,
          packageName: packageName,
          discovery: discovery,
        );
        files = index.files;
        components = index.components;
      }
    } finally {
      await analyzerService.dispose();
    }
  }

  // 2.7 Run extensions declared by the project itself. They are compiled into
  // a generated entrypoint so project code can be loaded without mirrors.
  // This belongs to the early slot: project extensions usually generate
  // sources that the reachability walk and AOT registrar must see.
  final projectExtensions = const ProjectExtensionDiscoverer().discover(components: components);
  final entrypoint = await const ProjectExtensionEntrypointWriter().write(
    projectRoot: projectRoot,
    extensions: projectExtensions,
  );

  if (entrypoint != null) {
    final generatedBefore = _generatedFileSnapshot(projectRoot);

    // Hand the declaration model to the subprocess so it does not repeat the
    // discovery and analysis the parent already did.
    final snapshot = await ProjectExtensionSnapshot.write(
      projectRoot: projectRoot,
      files: files,
      components: components,
    );

    var exitCode = -1;
    try {
      final process = await Process.start(
        Platform.resolvedExecutable,
        ['run', entrypoint.path, ...args, snapshot.argument],
        workingDirectory: projectRoot.path,
      );
      // Stream instead of buffering, so extension output is visible while it
      // runs rather than all at once when the process exits.
      final stdoutDone = stdout.addStream(process.stdout);
      final stderrDone = stderr.addStream(process.stderr);
      exitCode = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);
    } finally {
      await snapshot.delete();
    }

    if (exitCode != 0) {
      throw PluginException('Project build extensions failed with exit code $exitCode');
    }

    // The subprocess runs in its own isolate and may have written sources.
    // Re-index only when the generated tree actually changed, so no-op
    // extensions do not pay for a second discovery and analysis pass.
    final generatedAfter = _generatedFileSnapshot(projectRoot);
    if (!_sameGeneratedFiles(generatedBefore, generatedAfter)) {
      print('  Project extensions wrote sources; re-indexing ...');
      final index = await reindexProject(
        projectRoot: projectRoot,
        packageName: packageName,
        discovery: discovery,
      );
      files = index.files;
      components = index.components;
    }
  }

  final reachability = treeShaking
    ? await ReachabilityAnalyzer(
        projectRoot: projectRoot,
        files: files,
      ).analyze(includeTests: forTests)
    : null;
  if (reachability != null) {
    await writeReachabilityReport(projectRoot, reachability);
  }

  // 3. Write cache (via scanner hierarchy)
  print('  Writing cache ...');
  final fingerprint = CacheManager.generateFingerprint(skipTests: !forTests);

  final componentsToWrite = forTests
    ? components
    : components.where((c) => !c.getLibrary().getUri().contains('/test/')).toList();
  final filteredComponents = reachability == null || reachability.unresolvedImports.isNotEmpty
    ? componentsToWrite
    : componentsToWrite.where((component) => _isReachableComponent(
        component,
        reachability,
        files,
        projectRoot,
      ),
    ).toList();

  final cacheWriter = CacheWriter(projectRoot);
  final summary = await cacheWriter.writeWithComponents(
    components: filteredComponents,
    fingerprint: fingerprint,
    forTests: forTests,
  );

  final manifest = RuntimeManifest.fromComponents(
    fingerprint: fingerprint,
    forTests: forTests,
    treeShakingEnabled: treeShaking,
    treeShakingApplied: reachability != null && reachability.unresolvedImports.isEmpty && filteredComponents.length != componentsToWrite.length,
    components: filteredComponents,
    packages: summary.packages,
    assets: summary.assets,
    subclassIndex: summary.subClassEntries,
    annotatedMethods: summary.annotatedMethodEntries,
    runtimeHints: summary.runtimeHintEntries,
    prunedPaths: reachability?.prunedPaths ?? const [],
    unresolvedImports: reachability?.unresolvedImports ?? const [],
  );
  await RuntimeManifestStore.write(projectRoot, manifest);

  // 5. Write compile-time AOT Pod Registrar (Pure Dart AOT)
  final aotWriter = AotRegistrarWriter(
    projectRoot: projectRoot,
    packageName: packageName,
  );
  await aotWriter.writeAotRegistrar(
    components: filteredComponents,
    forTests: forTests,
  );

  // 6. Run extensions that consume the final build state (opt-in through
  // --extension=<id>). Reachability is available from the pruning phase on.
  if (extensions.isNotEmpty) {
    final analyzerService = SharedAnalyzerService(projectRoot);

    try {
      final contextBuilder = PluginContextBuilder()
        .setProjectRoot(projectRoot)
        .setPackageName(packageName)
        .setMode(forTests ? PluginMode.test : PluginMode.build)
        .setArguments(args)
        .setLogger(LogFactory.getLog('build'))
        .setFiles(files)
        .setComponents(filteredComponents)
        .setAnalyzer(analyzerService)
        .setPackages(DefaultPackageGraphService.fromDiscoveredFiles(files))
        .setArtifacts(FileArtifactSink(projectRoot))
        .setDiagnostics(CollectingDiagnosticSink());

      if (reachability != null) {
        contextBuilder.setReachability(reachability);
      }

      await runPluginPhases(
        extensions: extensions,
        phases: latePluginPhases,
        context: contextBuilder.build(),
      );
    } finally {
      await analyzerService.dispose();
    }
  }

  final libraryCount = filteredComponents.map((c) => c.getLibrary().getUri()).toSet().length;

  print(
    'Done: ${summary.components.length} components, $libraryCount libraries, '
    '${summary.packages.length} packages, ${summary.assets.length} assets',
  );
  print(
    'Cache: ${forTests ? "${Constant.WORKSPACE_DIR_NAME}/${Constant.TEST_DIR_NAME}/" : "${Constant.WORKSPACE_DIR_NAME}/"} '
    '(fingerprint: $fingerprint)',
  );
  print('Manifest: ${JetleafPaths.runtimeManifest(projectRoot).path}');
  return 0;
}

/// Whether [component]'s source survived reachability analysis.
///
/// [component] is a declaration whose library URI is a [String]; it is typed
/// dynamically because the caller treats declarations opaquely.
///
/// Resolution rules:
/// - `file:` URIs are compared as normalized absolute paths.
/// - `package:` URIs are resolved through [DiscoveredFiles.packageUris] and
///   checked first as package-root-relative, then as `lib/`-relative, because
///   package roots may hold `test/`, `tool/` or `bin/` sources directly.
/// - Anything unknown or unresolvable returns `true`, keeping the component.
///
/// Returns `false` only when the component's library is known and definitely
/// unreachable.
bool _isReachableComponent(dynamic component, ReachabilityResult reachability, DiscoveredFiles files, Directory projectRoot) {
  final uri = component.getLibrary().getUri() as String;
  if (uri.startsWith('file:')) {
    try {
      return reachability.reachablePaths.contains(
        p.normalize(File.fromUri(Uri.parse(uri)).absolute.path),
      );
    } catch (_) {
      return true;
    }
  }

  if (uri.startsWith(Constant.PACKAGE_URI_PREFIX)) {
    final parts = uri.substring(Constant.PACKAGE_URI_PREFIX.length).split('/');
    if (parts.isEmpty) return true;
    final root = files.packageUris[parts.first];
    if (root == null) return true;
    final rootPath = root.isAbsolute
      ? root.toFilePath()
      : p.join(projectRoot.path, root.path);
    final rel = parts.skip(1).join(p.separator);
    // Package roots may hold test/tool/bin sources directly (e.g.
    // `package:pkg/test/x_test.dart`) — prefer package-root-relative
    // locations when they exist, otherwise fall back to `lib/`.
    final candidates = <String>[p.join(rootPath, rel), p.join(rootPath, 'lib', rel)];
    for (final filePath in candidates) {
      if (reachability.reachablePaths.contains(p.normalize(File(filePath).absolute.path))) {
        return true;
      }
    }
    return false;
  }
  return true;
}

/// Snapshot of generated files under `lib/_jetleaf`, keyed by path with mtimes.
Map<String, int> _generatedFileSnapshot(Directory projectRoot) {
  final directory = Directory(
    p.join(projectRoot.path, 'lib', Constant.JETLEAF_GENERATED_DIR_NAME),
  );
  if (!directory.existsSync()) return const {};

  final snapshot = <String, int>{};
  for (final entity in directory.listSync(recursive: true)) {
    if (entity is File) {
      snapshot[entity.path] = entity.statSync().modified.millisecondsSinceEpoch;
    }
  }
  return snapshot;
}

/// Whether two generated-file snapshots are identical.
bool _sameGeneratedFiles(Map<String, int> before, Map<String, int> after) {
  if (before.length != after.length) return false;
  for (final entry in before.entries) {
    if (after[entry.key] != entry.value) return false;
  }
  return true;
}
