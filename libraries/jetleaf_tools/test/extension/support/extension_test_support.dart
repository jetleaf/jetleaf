// test/extension/support/extension_test_support.dart

import 'dart:io';

import 'package:analyzer/dart/analysis/results.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:jetleaf_tools/jetleaf_tools.dart';
import 'package:jetleaf_tools/src/plugin/context/plugin_context_builder.dart';
import 'package:jetleaf_tools/src/plugin/output/artifact_sink.dart';
import 'package:jetleaf_tools/src/plugin/output/diagnostic_sink.dart';
import 'package:jetleaf_tools/src/plugin/services/package_graph_service.dart';

// Re-export the public SPI and the internal implementations the tests exercise.
export 'package:jetleaf_plugin/jetleaf_plugin.dart';
export 'package:jetleaf_tools/src/plugin/catalog/build_summary_extension.dart';
export 'package:jetleaf_tools/src/plugin/catalog/plugin_extension_catalog.dart';
export 'package:jetleaf_tools/src/plugin/context/default_plugin_context.dart';
export 'package:jetleaf_tools/src/plugin/context/plugin_context_builder.dart';
export 'package:jetleaf_tools/src/plugin/host/plugin_extension_host.dart';
export 'package:jetleaf_tools/src/plugin/output/artifact_sink.dart';
export 'package:jetleaf_tools/src/plugin/output/diagnostic_sink.dart';
export 'package:jetleaf_tools/src/plugin/registry/plugin_extension_loader.dart';
export 'package:jetleaf_tools/src/plugin/registry/plugin_extension_order_resolver.dart';
export 'package:jetleaf_tools/src/plugin/registry/plugin_extension_registry.dart';
export 'package:jetleaf_tools/src/plugin/services/package_graph_service.dart';

/// Configurable extension used by the build-extension tests.
final class RecordingExtension extends AbstractPluginExtension {
  final String id;
  final List<String> executions;
  final List<String> dependencies;
  final int priority;
  final bool fail;
  final bool bestEffort;
  final Set<PluginPhase> phases;
  final PluginApiVersionRange? range;

  const RecordingExtension({
    required this.id,
    required this.executions,
    this.dependencies = const [],
    this.priority = 0,
    this.fail = false,
    this.bestEffort = false,
    this.phases = const {PluginPhase.generation},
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
  Set<PluginPhase> resolvePhases() => phases;

  @override
  PluginApiVersionRange readSupportedApiVersions() =>
      range ?? super.readSupportedApiVersions();

  @override
  Future<void> run(PluginContext context) async {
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
PluginContext createTestContext({
  ArtifactSink? artifacts,
  DiagnosticSink? diagnostics,
  PluginMode mode = PluginMode.build,
}) =>
    PluginContextBuilder()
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
