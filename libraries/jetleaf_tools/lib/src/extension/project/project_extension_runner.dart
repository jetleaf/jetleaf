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

/// {@template jetleaf_project_extension_runner_run_project_extensions}
/// Runs project-defined extensions in the project's own package context.
///
/// This is the body of the generated `.jetleaf/build/extension_entrypoint.dart`.
/// Because the entrypoint imports the extension libraries directly, running it
/// gives Dart a program that can instantiate project code without mirrors. The
/// function rebuilds the declaration model for [projectRoot], assembles a real
/// [BuildContext], and hands [extensions] to the extension host.
///
/// ### Parameters
/// - [args]: raw command-line arguments. `--test` selects [BuildMode.test];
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
/// Files are discovered with `skipTests: false` and no package or file
/// exclusions, so the declaration model covers the whole project tree.
/// Diagnostics from the run are printed before returning. The shared analyzer
/// is disposed in a `finally` block, so it is released even when the host
/// throws.
/// {@endtemplate}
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