import 'dart:io';

import 'package:jetleaf_core/logging.dart';

import '../../cache/indexer/declaration_builder.dart';
import '../../cache/indexer/file_discovery.dart';
import '../analyzer_service.dart';
import '../artifact_sink.dart';
import '../build_extension_registry.dart';
import '../build_extension_host.dart';
import '../build_extension_order_resolver.dart';
import '../context/build_context_builder.dart';
import '../core/build_extension.dart';
import '../core/build_mode.dart';
import '../diagnostic_sink.dart';
import '../package_graph_service.dart';

/// Runs project-defined extensions in the project's own package context.
///
/// This is the body of the generated `.jetleaf/build/extension_entrypoint.dart`.
/// It rebuilds the declaration model with the project's package configuration,
/// creates a real [BuildContext], and runs [extensions] through the extension
/// host.
///
/// Returns `0` on success and `1` when an extension failed (best-effort
/// failures are reported but still return `1`).
Future<int> runProjectExtensions(
  List<String> args, {
  required Directory projectRoot,
  required List<BuildExtension> extensions,
}) async {
  final packageName = _readPackageName(projectRoot);
  final forTests = args.contains('--test');
  final discovery = FileDiscovery(projectRoot);
  final files = await discovery.discover(
    skipTests: false,
    packagesToExclude: const [],
    packagesToScan: const [],
    filesToExclude: const [],
  );
  final components = await DeclarationBuilder().build(
    files: files,
    packageName: packageName,
  );

  final analyzer = SharedAnalyzerService(projectRoot);
  try {
    final context = BuildContextBuilder()
        .setProjectRoot(projectRoot)
        .setPackageName(packageName)
        .setMode(forTests ? BuildMode.test : BuildMode.build)
        .setArguments(args)
        .setLogger(LogFactory.getLog('extensions'))
        .setFiles(files)
        .setComponents(components)
        .setAnalyzer(analyzer)
        .setPackages(DefaultPackageGraphService.fromDiscoveredFiles(files))
        .setArtifacts(FileArtifactSink(projectRoot))
        .setDiagnostics(CollectingDiagnosticSink())
        .build();

    final host = DefaultBuildExtensionHost(
      DefaultBuildExtensionRegistry(extensions),
      const DefaultBuildExtensionOrderResolver(),
    );
    final outcome = await host.run(context);

    for (final diagnostic in outcome.diagnostics) {
      print(diagnostic.format());
    }

    return outcome.hasFailures() ? 1 : 0;
  } finally {
    await analyzer.dispose();
  }
}

/// Reads the root package name from `pubspec.yaml`.
String _readPackageName(Directory projectRoot) {
  final pubspec = File('${projectRoot.path}/pubspec.yaml');
  if (!pubspec.existsSync()) return 'unknown';

  for (final line in pubspec.readAsLinesSync()) {
    if (line.trimLeft().startsWith('name:')) {
      return line.split(':').last.trim();
    }
  }
  return 'unknown';
}