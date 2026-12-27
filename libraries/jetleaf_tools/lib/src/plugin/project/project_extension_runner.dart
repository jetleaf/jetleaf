import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';

import '../../cache/indexer/declaration_builder.dart';
import '../../cache/indexer/discovered_files.dart';
import '../../cache/indexer/file_discovery.dart';
import '../services/analyzer_service.dart';
import '../output/artifact_sink.dart';
import '../output/extension_log_session.dart';
import '../registry/plugin_extension_registry.dart';
import './project_extension_snapshot.dart';
import '../host/plugin_extension_host.dart';
import '../registry/plugin_extension_order_resolver.dart';
import '../context/plugin_context_builder.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import '../output/diagnostic_sink.dart';
import '../services/package_graph_service.dart';

/// {@template jetleaf_project_extension_runner_run_project_extensions}
/// Runs project-defined extensions in the project's own package context.
///
/// This is the body of the generated `.jetleaf/build/extension_entrypoint.dart`.
/// Because the entrypoint imports the extension libraries directly, running it
/// gives Dart a program that can instantiate project code without mirrors. The
/// function rebuilds the declaration model for [projectRoot], assembles a real
/// [PluginContext], and hands [extensions] to the extension host.
///
/// ### Parameters
/// - [args]: raw command-line arguments. `--test` selects [PluginMode.test];
///   every argument is also forwarded to the context.
/// - [projectRoot]: root of the project to build. The package name is read
///   from its `pubspec.yaml`, and the working tree is scanned from it.
/// - [extensions]: extension instances to run, already constructed by the
///   entrypoint.
///
/// ### Returns
/// `0` when the host reports no failures, `1` otherwise. A best-effort
/// extension that fails is reported in the diagnostics but still makes the
/// result `1`.
///
/// ### Behavior
/// When a [ProjectExtensionSnapshot] is passed, its discovery result and
/// declarations are reused; otherwise files are discovered with
/// `skipTests: false` and no package or file exclusions, so the declaration
/// model covers the whole project tree. Diagnostics from the run are printed
/// before returning. The shared analyzer is disposed in a `finally` block, so
/// it is released even when the host throws.
/// {@endtemplate}
Future<int> runProjectExtensions(
  List<String> args, {
  required Directory projectRoot,
  required List<PluginExtension> extensions,
}) async {
  print('  Discovered ${extensions.length} extension${extensions.length == 1 ? '' : 's'}');

  final packageName = _readPackageName(projectRoot);
  final forTests = args.contains('--test');

  // The parent build may hand over its declaration model; reuse it instead of
  // repeating discovery and analysis in this process.
  final snapshot = ProjectExtensionSnapshot.fromArguments(args);
  final cached = snapshot == null ? null : await snapshot.read();

  final DiscoveredFiles files;
  final List<ClassDeclaration> components;
  if (cached != null) {
    files = cached.files;
    components = cached.components;
  } else {
    final discovery = FileDiscovery(projectRoot);
    files = await discovery.discover(
      skipTests: false,
      packagesToExclude: const [],
      packagesToScan: const [],
      filesToExclude: const [],
    );
    components = await DeclarationBuilder().build(
      files: files,
      packageName: packageName,
    );
  }

  // Internal hand-off arguments are not part of the extension-facing context.
  final extensionArgs = args
    .where((arg) => !arg.startsWith(ProjectExtensionSnapshot.argumentFlag))
    .toList();

  final analyzer = SharedAnalyzerService(projectRoot);
  try {
    final context = PluginContextBuilder()
      .setProjectRoot(projectRoot)
      .setPackageName(packageName)
      .setMode(forTests ? PluginMode.test : PluginMode.build)
      .setArguments(extensionArgs)
      .setLogger(LogFactory.getLog('extensions'))
      .setFiles(files)
      .setComponents(components)
      .setAnalyzer(analyzer)
      .setPackages(DefaultPackageGraphService.fromDiscoveredFiles(files))
      .setArtifacts(FileArtifactSink(projectRoot))
      .setDiagnostics(CollectingDiagnosticSink())
      .build();

    final logListener = attachExtensionLogging(context.readLogger(), extensionArgs);
    final host = DefaultBuildExtensionHost(
      DefaultBuildExtensionRegistry(extensions),
      const DefaultBuildExtensionOrderResolver(),
      onRunStart: (extension, phase) {
        logListener?.activeExtensionId = extension.obtainId();
        print('  Running extension ${extension.obtainId()} (${phase.name}) ...');
      },
      onRunEnd: (run) => logListener?.activeExtensionId = null,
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

/// {@template jetleaf_project_extension_runner_read_package_name}
/// Reads the root package name from the project's `pubspec.yaml`.
///
/// The file is read line by line and the first line whose trimmed start is
/// `name:` wins; the value after the last `:` is trimmed. This is a
/// deliberately small parser, not a YAML reader: it only needs the top-level
/// package name.
///
/// ### Parameters
/// - [projectRoot]: directory containing `pubspec.yaml`.
///
/// ### Returns
/// The package name, or `'unknown'` when the file is missing or has no
/// `name:` line. Callers use the value only for labels and generated paths, so
/// the fallback is harmless rather than an error.
/// {@endtemplate}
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