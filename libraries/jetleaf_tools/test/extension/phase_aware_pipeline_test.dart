import 'dart:io';

import 'package:analyzer/dart/analysis/results.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:jetleaf_tools/src/builder/reachability.dart';
import 'package:jetleaf_tools/src/cache/indexer/build_command.dart';
import 'package:jetleaf_tools/src/cache/indexer/discovered_files.dart';
import 'package:jetleaf_tools/src/cache/indexer/file_discovery.dart';
import 'package:jetleaf_tools/src/plugin/context/plugin_context_builder.dart';
import 'package:jetleaf_tools/src/plugin/output/artifact_sink.dart';
import 'package:jetleaf_tools/src/plugin/output/diagnostic_sink.dart';
import 'package:jetleaf_tools/src/plugin/services/package_graph_service.dart';
import 'package:test/test.dart';

/// Analyzer service that never resolves anything, for pipeline tests.
final class _StubAnalyzerService implements AnalyzerService {
  @override
  Future<R> withResolvedUnit<R>(
    String path,
    Future<R> Function(ResolvedUnitResult unit) action,
  ) =>
      throw UnsupportedError('no analyzer in pipeline tests');

  @override
  int readContextCount() => 0;

  @override
  Future<void> dispose() async {}
}

/// Writes a generated Dart library through the context's artifact sink.
final class _SourceGeneratingExtension extends AbstractPluginExtension {
  final String relativePath;
  final String content;

  const _SourceGeneratingExtension({
    required this.relativePath,
    required this.content,
  });

  @override
  String obtainId() => 'source-generator';

  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.generation};

  @override
  Future<void> run(PluginContext context) async {
    await context.obtainArtifacts().write(
      relativePath: relativePath,
      content: content,
      owner: obtainId(),
    );
  }
}

/// Records the reachability result visible each time it runs.
final class _ReachabilityProbeExtension extends AbstractPluginExtension {
  final Set<PluginPhase> phases;
  final List<PluginReachability?> seen = [];

  _ReachabilityProbeExtension(this.phases);

  @override
  String obtainId() => 'reachability-probe';

  @override
  Set<PluginPhase> resolvePhases() => phases;

  @override
  Future<void> run(PluginContext context) async {
    seen.add(context.readReachability());
  }
}

PluginContext _context({
  required Directory projectRoot,
  required DiscoveredFiles files,
  required List<ClassDeclaration> components,
  required ArtifactSink artifacts,
  ReachabilityResult? reachability,
}) {
  final builder = PluginContextBuilder()
      .setProjectRoot(projectRoot)
      .setPackageName('test_app')
      .setMode(PluginMode.build)
      .setArguments(const [])
      .setLogger(LogFactory.getLog('extension-test'))
      .setFiles(files)
      .setComponents(components)
      .setAnalyzer(_StubAnalyzerService())
      .setPackages(DefaultPackageGraphService(packageRoots: const {}))
      .setArtifacts(artifacts)
      .setDiagnostics(CollectingDiagnosticSink());

  if (reachability != null) builder.setReachability(reachability);

  return builder.build();
}

void main() {
  group('phase-aware build pipeline', () {
    late Directory projectRoot;

    setUp(() {
      projectRoot = Directory.systemTemp.createTempSync('phase_aware_pipeline_');
      Directory('${projectRoot.path}/lib').createSync(recursive: true);
      File('${projectRoot.path}/lib/main.dart')
          .writeAsStringSync('class Existing {}\n');
    });

    tearDown(() {
      if (projectRoot.existsSync()) {
        projectRoot.deleteSync(recursive: true);
      }
    });

    test('a generation extension writes a file the next declaration pass sees',
        () async {
      final discovery = FileDiscovery(projectRoot);
      final initial = await reindexProject(
        projectRoot: projectRoot,
        packageName: 'test_app',
        discovery: discovery,
      );

      expect(initial.components.map((component) => component.getName()),
          contains('Existing'));
      expect(initial.components.map((component) => component.getName()),
          isNot(contains('GeneratedService')));

      final ran = await runPluginPhases(
        extensions: const [
          _SourceGeneratingExtension(
            relativePath: 'lib/generated_service.dart',
            content: 'class GeneratedService {}\n',
          ),
        ],
        phases: earlyPluginPhases,
        context: _context(
          projectRoot: projectRoot,
          files: initial.files,
          components: initial.components,
          artifacts: FileArtifactSink(projectRoot),
        ),
      );
      expect(ran, isTrue);

      final refreshed = await reindexProject(
        projectRoot: projectRoot,
        packageName: 'test_app',
        discovery: discovery,
      );

      expect(
        refreshed.files.getScannableDartFiles().map((file) => file.path),
        contains(endsWith('generated_service.dart')),
      );
      expect(
        refreshed.components
            .where((component) => component.getName() == 'GeneratedService'),
        hasLength(1),
      );
    });

    test('an extension with no early phase does not trigger the early pass',
        () async {
      final probe = _ReachabilityProbeExtension({PluginPhase.registration});

      final ran = await runPluginPhases(
        extensions: [probe],
        phases: earlyPluginPhases,
        context: _context(
          projectRoot: projectRoot,
          files: DiscoveredFiles(),
          components: const [],
          artifacts: InMemoryArtifactSink(),
        ),
      );

      expect(ran, isFalse);
      expect(probe.seen, isEmpty);
    });

    test('a post-registration extension receives reachability', () async {
      final reachability = ReachabilityResult(
        reachablePaths: const {'/tmp/main.dart'},
        roots: const ['lib/main.dart'],
        unresolvedImports: const [],
        prunedPaths: const [],
      );
      final probe = _ReachabilityProbeExtension({PluginPhase.registration});

      final ran = await runPluginPhases(
        extensions: [probe],
        phases: latePluginPhases,
        context: _context(
          projectRoot: projectRoot,
          files: DiscoveredFiles(),
          components: const [],
          artifacts: InMemoryArtifactSink(),
          reachability: reachability,
        ),
      );

      expect(ran, isTrue);
      expect(probe.seen, hasLength(1));
      expect(probe.seen.single, same(reachability));
    });

    test('an extension joining both slots runs once per slot', () async {
      final probe = _ReachabilityProbeExtension({
        PluginPhase.generation,
        PluginPhase.registration,
      });

      await runPluginPhases(
        extensions: [probe],
        phases: earlyPluginPhases,
        context: _context(
          projectRoot: projectRoot,
          files: DiscoveredFiles(),
          components: const [],
          artifacts: InMemoryArtifactSink(),
        ),
      );

      // Only generation belongs to the early slot: without the phase-scoped
      // view the host would also run the registration phase here.
      expect(probe.seen, hasLength(1));
      expect(probe.seen.single, isNull);

      final reachability = ReachabilityResult(
        reachablePaths: const {'/tmp/main.dart'},
        roots: const ['lib/main.dart'],
        unresolvedImports: const [],
        prunedPaths: const [],
      );

      await runPluginPhases(
        extensions: [probe],
        phases: latePluginPhases,
        context: _context(
          projectRoot: projectRoot,
          files: DiscoveredFiles(),
          components: const [],
          artifacts: InMemoryArtifactSink(),
          reachability: reachability,
        ),
      );

      expect(probe.seen, hasLength(2));
      expect(probe.seen.last, same(reachability));
    });
  });
}
