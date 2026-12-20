import 'dart:io';

import 'package:path/path.dart' as p;

import '../manager/cacheable_manager.dart';
import '../writer/cacheable_writer.dart';
import 'package:jetleaf_core/lang.dart';
import '../../builder/reachability.dart';
import '../../builder/runtime_manifest.dart';
import '../../aot/aot_registrar_writer.dart';
import '../../aot/aot_data_proxy_writer.dart';
import '../../repository/validator/analysis_context_repository_source_validator.dart';
import 'declaration_builder.dart';
import 'discovered_files.dart';
import 'file_discovery.dart';
import '../../aot/aot_proxy_writer.dart';
import '../../extension/analyzer_service.dart';
import '../../extension/artifact_sink.dart';
import '../../extension/build_extension_exception.dart';
import '../../extension/build_extension_host.dart';
import '../../extension/build_extension_order_resolver.dart';
import '../../extension/build_extension_registry.dart';
import '../../extension/builtin/build_extension_catalog.dart';
import '../../extension/context/build_context_builder.dart';
import '../../extension/core/build_mode.dart';
import '../../extension/diagnostic_sink.dart';
import '../../extension/package_graph_service.dart';
import '../../extension/project/project_extension_discoverer.dart';
import '../../extension/project/project_extension_entrypoint_writer.dart';
import 'package:jetleaf_core/logging.dart';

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
/// 4. **Reachability** (unless `--skip-tree-shaking`) — [ReachabilityAnalyzer]
///    computes reachable and pruned paths and [writeReachabilityReport]
///    persists the report. Components are filtered only when the analysis
///    produced no unresolved imports; otherwise everything is kept.
/// 5. **Cache** — [CacheWriter] writes the declarations for the selected
///    fingerprint.
/// 6. **Manifest** — [RuntimeManifest] and [RuntimeManifestStore] record the
///    build identity, counts and entries for the launcher.
/// 7. **AOT registrar** — [AotRegistrarWriter] emits the compile-time pod
///    registrations.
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
  var declarationBuilder = DeclarationBuilder();
  var components = await declarationBuilder.build(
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
  final dataProxyCount = await AotDataProxyWriter(
    validator: const AnalysisContextRepositorySourceValidator(),
  ).emitProjectDataProxies(
    projectRoot: projectRoot,
    packageName: packageName,
    log: print,
  );
  if (proxyCount > 0 || dataProxyCount > 0) {
    print('  Proxy emission: ${proxyCount + dataProxyCount} proxies written');
    declarationBuilder = DeclarationBuilder();
    final filesWithProxies = await discovery.discover(
      skipTests: false,
      packagesToExclude: [],
      packagesToScan: [],
      filesToExclude: [],
    );
    components = await declarationBuilder.build(
      files: filesWithProxies,
      packageName: packageName,
    );
    // The proxy files are written after the initial discovery — the
    // reachability pass below must see them, or every proxy is pruned as
    // unreachable (nothing imports them; they are reached only through the
    // AOT declaration cache).
    files = filesWithProxies;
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

  // 6. Run pluggable build extensions (opt-in through --extension=<id>).
  if (extensionIds.isNotEmpty) {
    final extensions = BuildExtensionCatalog.create(extensionIds);
    final analyzerService = SharedAnalyzerService(projectRoot);

    try {
      final contextBuilder = BuildContextBuilder()
          .setProjectRoot(projectRoot)
          .setPackageName(packageName)
          .setMode(forTests ? BuildMode.test : BuildMode.build)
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

      final host = DefaultBuildExtensionHost(
        DefaultBuildExtensionRegistry(extensions),
        const DefaultBuildExtensionOrderResolver(),
      );
      final outcome = await host.run(contextBuilder.build());

      for (final diagnostic in outcome.diagnostics) {
        print('  ${diagnostic.format()}');
      }
    } finally {
      await analyzerService.dispose();
    }
  }

  // 7. Run extensions declared by the project itself. They are compiled into
  //    a generated entrypoint so project code can be loaded without mirrors.
  final projectExtensions = const ProjectExtensionDiscoverer().discover(
    components: components,
    packageName: packageName,
  );
  final entrypoint = await const ProjectExtensionEntrypointWriter().write(
    projectRoot: projectRoot,
    extensions: projectExtensions,
  );

  if (entrypoint != null) {
    final result = await Process.run(
      Platform.resolvedExecutable,
      ['run', entrypoint.path, ...args],
      workingDirectory: projectRoot.path,
    );
    stdout.write(result.stdout);
    stderr.write(result.stderr);

    if (result.exitCode != 0) {
      throw BuildExtensionException(
        'Project build extensions failed with exit code ${result.exitCode}',
      );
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