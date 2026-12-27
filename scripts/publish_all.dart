import 'dart:io';

import 'package:jetleaf_core/jetleaf_core.dart';

import 'src/console.dart';
import 'src/models.dart';
import 'src/process_runner.dart';
import 'src/pub_ignore_shield.dart';
import 'src/publish_orchestrator.dart';
import 'src/registry_client.dart';
import 'src/workspace_discovery.dart';

/// Publishes every publishable package in the Jetleaf workspace, in dependency
/// order.
///
/// It first dry-runs each package, then prints the order, versions and the
/// versions that pub.dev already has. A real publish only starts after the
/// `Run real publish? (y/N)` confirmation, or immediately with `--yes`.
///
/// Usage:
///   dart run scripts/publish_all.dart [--yes] [--dry-run]
///
/// See `scripts/README.md` for the full description.
Future<void> main(List<String> arguments) async {
  final PublishOptions options;
  try {
    options = PublishOptions.parse(arguments);
  } on RuntimeException catch (error) {
    stderr.writeln(error.getMessage());
    stderr.writeln(_usage);
    exitCode = 1;
    return;
  }

  if (options.help) {
    stdout.writeln(_usage);
    return;
  }

  final root = Directory.current.path;
  final orchestrator = PublishOrchestrator(
    workspaceSource: WorkspaceDiscovery(root),
    processRunner: const SystemProcessRunner(),
    registryClient: PubDevRegistryClient(),
    console: const SystemPublishConsole(),
    shield: RootPubIgnoreShield(root),
  );

  try {
    await orchestrator.run(assumeYes: options.yes, dryRun: options.dryRun);
  } on RuntimeException catch (error) {
    stderr.writeln(error.getMessage());
    exitCode = 1;
  }
}

const _usage = '''
Usage: dart run scripts/publish_all.dart [options]

Publishes every publishable package in the Jetleaf workspace in dependency
order: dependencies are published before the packages that depend on them.

Options:
  -y, --yes    Publish without asking for confirmation.
      --dry-run  Run dry runs and print the summary, then stop.
  -h, --help   Show this help.''';
