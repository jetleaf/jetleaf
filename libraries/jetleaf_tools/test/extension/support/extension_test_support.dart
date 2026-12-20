import 'dart:io';

import 'package:analyzer/dart/analysis/results.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_tools/jetleaf_tools.dart';

/// Configurable extension used by the build-extension tests.
final class RecordingExtension extends AbstractBuildExtension {
  final String id;
  final List<String> executions;
  final List<String> dependencies;
  final int priority;
  final bool fail;
  final bool bestEffort;
  final Set<BuildPhase> phases;
  final BuildApiVersionRange? range;

  const RecordingExtension({
    required this.id,
    required this.executions,
    this.dependencies = const [],
    this.priority = 0,
    this.fail = false,
    this.bestEffort = false,
    this.phases = const {BuildPhase.generation},
    this.range,
  });

  @override
  String obtainId() => id;

  @override
  List<String> resolveRunsAfter() => dependencies;

  @override
  int resolvePriority() => priority;

  @override
  bool isBestEffort() => bestEffort;

  @override
  Set<BuildPhase> resolvePhases() => phases;

  @override
  BuildApiVersionRange readSupportedApiVersions() =>
      range ?? super.readSupportedApiVersions();

  @override
  Future<void> run(BuildContext context) async {
    executions.add(id);
    if (fail) throw StateError('failure in $id');
  }
}

/// Analyzer service that never resolves anything, for host tests.
final class StubAnalyzerService implements AnalyzerService {
  @override
  Future<R> withResolvedUnit<R>(
    String path,
    Future<R> Function(ResolvedUnitResult unit) action,
  ) =>
      throw UnsupportedError('no analyzer in host tests');

  @override
  int readContextCount() => 0;

  @override
  Future<void> dispose() async {}
}

/// Creates a context with test-safe defaults.
BuildContext createTestContext({
  ArtifactSink? artifacts,
  DiagnosticSink? diagnostics,
  BuildMode mode = BuildMode.build,
}) =>
    BuildContextBuilder()
        .setProjectRoot(Directory.current)
        .setPackageName('test_app')
        .setMode(mode)
        .setArguments(const [])
        .setLogger(LogFactory.getLog('extension-test'))
        .setFiles(DiscoveredFiles())
        .setComponents(const [])
        .setAnalyzer(StubAnalyzerService())
        .setPackages(DefaultPackageGraphService(packageRoots: const {}))
        .setArtifacts(artifacts ?? InMemoryArtifactSink())
        .setDiagnostics(diagnostics ?? CollectingDiagnosticSink())
        .build();
