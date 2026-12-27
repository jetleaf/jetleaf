import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:meta/meta.dart';

import 'console.dart';
import 'dependency_graph.dart';
import 'models.dart';
import 'process_runner.dart';
import 'pub_ignore_shield.dart';
import 'registry_client.dart';
import 'workspace_discovery.dart';

/// One package's place in a publish plan, with its registry state.
@internal
class PublishPackageStatus with EqualsAndHashCode {
  /// The package being considered.
  final WorkspacePackage package;

  /// Whether [package]'s current version is already on pub.dev.
  final bool alreadyPublished;

  /// Creates a plan entry.
  const PublishPackageStatus({
    required this.package,
    required this.alreadyPublished,
  });

  /// A one-line description used in the printed summary.
  String get description =>
      '${package.name} ${package.version} - '
      '${alreadyPublished ? 'already published (skip)' : 'not published'}';

  @override
  List<Object?> equalizedProperties() => [package, alreadyPublished];
}

/// Coordinates the full multi-package publish flow.
///
/// The flow is deliberately fail-fast and side-effect ordered:
/// 1. Discover the workspace and reject unpinned Jetleaf constraints.
/// 2. Order packages topologically so dependencies publish first.
/// 3. `dart pub publish --dry-run` every package. One failure aborts before
///    anything is published.
/// 4. Ask pub.dev which versions already exist and print a summary.
/// 5. With confirmation (or `--yes`), `dart pub publish --force` each
///    unpublished package in order, stopping on the first failure.
@internal
class PublishOrchestrator {
  /// Where the workspace comes from.
  final WorkspaceSource workspaceSource;

  /// Runs `dart pub` commands.
  final ProcessRunner processRunner;

  /// Answers "is this version already published?".
  final RegistryClient registryClient;

  /// Writes progress, summaries and prompts.
  final PublishConsole console;

  /// Suspends the root `.pubignore` exclusions around child publishes.
  final PubIgnoreShield shield;

  /// The Dart executable used for pub commands.
  final String dartExecutable;

  /// Creates an orchestrator.
  const PublishOrchestrator({
    required this.workspaceSource,
    required this.processRunner,
    required this.registryClient,
    required this.console,
    required this.shield,
    this.dartExecutable = 'dart',
  });

  /// Runs the publish flow.
  ///
  /// ### Parameters
  /// - [assumeYes] skips the interactive confirmation.
  /// - [dryRun] stops after the summary, before the confirmation.
  ///
  /// ### Throws
  /// - [IllegalStateException] when a Jetleaf constraint is `any`, a dry run
  ///   fails, the registry cannot be queried, or a real publish fails.
  Future<void> run({bool assumeYes = false, bool dryRun = false}) async {
    final workspace = workspaceSource.discover();
    final rootDirectory = _trimTrailingSlash(workspace.rootDirectory);
    _reportSkipped(workspace);
    _validateJetleafConstraints(workspace);

    final graph = DependencyGraph.fromWorkspace(workspace);
    final ordered = [
      for (final name in graph.topologicalOrder())
        workspace.packageNamed(name)!,
    ];

    console.info(
      'Publish order (${ordered.length} package(s), dependencies first): '
      '${ordered.map((package) => package.name).join(' -> ')}',
    );

    for (final package in ordered) {
      console.info('Dry run: ${package.name} ${package.version} (${package.directory})');
      final outcome = await _runDart(
        const ['pub', 'publish', '--dry-run'],
        package,
        rootDirectory,
      );
      if (!outcome.succeeded) {
        throw IllegalStateException(
          'Dry run failed for ${package.name} ${package.version}; nothing was published.\n'
          '${_indent(outcome.combinedOutput)}',
        );
      }
    }

    final statuses = <PublishPackageStatus>[];
    for (final package in ordered) {
      final publication = await registryClient.lookup(package.name);
      statuses.add(
        PublishPackageStatus(
          package: package,
          alreadyPublished: publication?.contains(package.version) ?? false,
        ),
      );
    }

    _printSummary(statuses);

    final pending = statuses
        .where((status) => !status.alreadyPublished)
        .toList(growable: false);
    if (pending.isEmpty) {
      console.info('Every package version is already on pub.dev. Nothing to publish.');
      return;
    }

    if (dryRun) {
      console.info('--dry-run: stopping after the summary; nothing was published.');
      return;
    }

    if (!assumeYes) {
      final answer = (await console.ask('Run real publish? (y/N) ')).trim().toLowerCase();
      if (answer != 'y' && answer != 'yes') {
        console.info('Publish cancelled.');
        return;
      }
    }

    final published = <String>[];
    for (final status in pending) {
      final package = status.package;
      console.info('Publishing ${package.name} ${package.version} ...');
      final outcome = await _runDart(
        const ['pub', 'publish', '--force'],
        package,
        rootDirectory,
      );
      if (!outcome.succeeded) {
        final done = published.isEmpty ? 'nothing' : published.join(', ');
        throw IllegalStateException(
          'Publish failed for ${package.name} ${package.version}; published before the failure: $done.\n'
          '${_indent(outcome.combinedOutput)}',
        );
      }
      published.add('${package.name} ${package.version}');
    }

    console.info(
      'Published ${published.length} package(s): ${published.join(', ')}',
    );
  }

  Future<ProcessOutcome> _runDart(
    List<String> arguments,
    WorkspacePackage package,
    String rootDirectory,
  ) {
    return shield.protect(
      package.directory,
      () => processRunner.run(
        dartExecutable,
        arguments,
        workingDirectory: _absoluteDirectory(package.directory, rootDirectory),
      ),
    );
  }

  String _absoluteDirectory(String directory, String rootDirectory) {
    if (directory == '.') return rootDirectory;
    return '$rootDirectory/$directory';
  }

  String _trimTrailingSlash(String path) =>
      path.endsWith('/') ? path.substring(0, path.length - 1) : path;

  void _reportSkipped(Workspace workspace) {
    final skipped = workspace.packages
        .where((package) => !package.isPublishable)
        .toList(growable: false);
    if (skipped.isEmpty) return;
    console.info(
      'Skipping ${skipped.length} package(s) with publish_to: none: '
      '${skipped.map((package) => package.name).join(', ')}',
    );
  }

  void _validateJetleafConstraints(Workspace workspace) {
    final jetleafNames = workspace.packageNames;
    final violations = <String>[];

    for (final package in workspace.publishablePackages) {
      void check(Map<String, String> section, String sectionName) {
        for (final entry in section.entries) {
          if (!_isJetleafPackage(entry.key, jetleafNames)) continue;
          if (entry.value.trim() == 'any') {
            violations.add('${package.directory}/pubspec.yaml: $sectionName.${entry.key}: any');
          }
        }
      }

      check(package.dependencies, 'dependencies');
      check(package.devDependencies, 'dev_dependencies');
    }

    if (violations.isNotEmpty) {
      throw IllegalStateException(
        'Unpinned Jetleaf dependencies found. Replace "any" with a version constraint:\n'
        '${_indent(violations.join('\n'))}',
      );
    }
  }

  bool _isJetleafPackage(String name, Set<String> workspaceNames) =>
      workspaceNames.contains(name) ||
      name == 'jetleaf' ||
      name.startsWith('jetleaf_') ||
      name == 'jtl' ||
      name == 'jetson';

  void _printSummary(List<PublishPackageStatus> statuses) {
    console.info('Publish summary (dependency order):');
    for (var index = 0; index < statuses.length; index++) {
      console.info('  ${index + 1}. ${statuses[index].description}');
    }

    final skipped = statuses.where((status) => status.alreadyPublished).length;
    if (skipped > 0) {
      console.info('$skipped package(s) already published and will be skipped.');
    }
  }

  String _indent(String text) =>
      text.split('\n').map((line) => '  $line').join('\n');
}
