import 'dart:async';

import 'package:jetleaf_core/jetleaf_core.dart';

import '../../src/console.dart';
import '../../src/models.dart';
import '../../src/process_runner.dart';
import '../../src/registry_client.dart';
import '../../src/workspace_discovery.dart';

/// One recorded invocation of a [ProcessRunner].
class ProcessCall with EqualsAndHashCode {
  final String executable;
  final List<String> arguments;
  final String? workingDirectory;

  const ProcessCall({
    required this.executable,
    required this.arguments,
    this.workingDirectory,
  });

  bool get isDryRun => arguments.contains('--dry-run');

  bool get isPublish => arguments.contains('--force');

  @override
  List<Object?> equalizedProperties() => [
    executable,
    arguments,
    workingDirectory,
  ];
}

/// A [ProcessRunner] that records calls and scripts their outcomes.
class FakeProcessRunner implements ProcessRunner {
  final List<ProcessCall> calls = [];
  final FutureOr<ProcessOutcome> Function(ProcessCall call) handler;

  FakeProcessRunner([
    FutureOr<ProcessOutcome> Function(ProcessCall call)? handler,
  ]) : handler = handler ?? ((_) => const ProcessOutcome(exitCode: 0));

  @override
  Future<ProcessOutcome> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  }) async {
    final call = ProcessCall(
      executable: executable,
      arguments: List.unmodifiable(arguments),
      workingDirectory: workingDirectory,
    );
    calls.add(call);
    return handler(call);
  }

  List<ProcessCall> get dryRuns =>
      calls.where((call) => call.isDryRun).toList(growable: false);

  List<ProcessCall> get publishes =>
      calls.where((call) => call.isPublish).toList(growable: false);
}

/// A [RegistryClient] backed by an in-memory map.
class FakeRegistryClient implements RegistryClient {
  final Map<String, PackagePublication?> packages;
  final List<String> lookups = [];

  FakeRegistryClient([Map<String, PackagePublication?>? packages])
    : packages = packages ?? const {};

  @override
  Future<PackagePublication?> lookup(String packageName) async {
    lookups.add(packageName);
    return packages[packageName];
  }
}

/// A [PublishConsole] that captures output and replays scripted answers.
class FakeConsole implements PublishConsole {
  final List<String> messages = [];
  final List<String> warnings = [];
  final List<String> prompts = [];
  final List<String> _answers;

  FakeConsole({List<String> answers = const []}) : _answers = [...answers];

  @override
  void info(String message) => messages.add(message);

  @override
  void warn(String message) => warnings.add(message);

  @override
  Future<String> ask(String prompt) async {
    prompts.add(prompt);
    return _answers.isEmpty ? '' : _answers.removeAt(0);
  }
}

/// A [WorkspaceSource] that returns a prepared workspace.
class FakeWorkspaceSource implements WorkspaceSource {
  final Workspace workspace;
  int discoveries = 0;

  FakeWorkspaceSource(this.workspace);

  @override
  Workspace discover() {
    discoveries++;
    return workspace;
  }
}

/// Builds a [WorkspacePackage] for tests.
WorkspacePackage testPackage(
  String name, {
  String version = '1.0.0',
  String? directory,
  Map<String, String> dependencies = const {},
  Map<String, String> devDependencies = const {},
  bool publishable = true,
  bool isRoot = false,
}) {
  return WorkspacePackage(
    name: name,
    version: version,
    directory: directory ?? (isRoot ? '.' : 'packages/$name'),
    publishTo: publishable ? null : 'none',
    dependencies: dependencies,
    devDependencies: devDependencies,
    isWorkspaceRoot: isRoot,
  );
}

/// Builds a [Workspace] with a root package and [members].
Workspace testWorkspace(
  List<WorkspacePackage> members, {
  WorkspacePackage? root,
  String rootDirectory = '/workspace',
}) {
  return Workspace(
    rootDirectory: rootDirectory,
    root: root ?? testPackage('jetleaf', isRoot: true),
    members: members,
  );
}
