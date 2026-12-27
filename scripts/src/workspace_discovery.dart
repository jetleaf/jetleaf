import 'dart:io';

import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:meta/meta.dart';

import 'models.dart';

/// Produces the [Workspace] a publish run operates on.
///
/// The orchestrator depends on this seam so its tests can supply a workspace
/// directly instead of writing pubspec files to disk.
@internal
abstract interface class WorkspaceSource {
  /// Reads and returns the workspace.
  Workspace discover();
}

/// Reads the Jetleaf workspace from the root `pubspec.yaml`.
///
/// Discovery is deliberately pubspec-driven: the root file is the single source
/// of truth for members, and every member's own `pubspec.yaml` supplies the
/// name, version, `publish_to` flag and dependency constraints.
///
/// ### Throws
/// - [IllegalStateException] when the root or a member `pubspec.yaml` is
///   missing, when a package has no `name`, or when two packages share a name.
/// - [ParserException] when a pubspec is not valid YAML.
@internal
class WorkspaceDiscovery implements WorkspaceSource {
  /// Absolute path of the workspace root.
  final String rootDirectory;

  final YamlParser _parser;

  /// Creates a discovery reader for [rootDirectory].
  ///
  /// [parser] is injectable for tests; the default [YamlParser] comes from
  /// `jetleaf_core`.
  WorkspaceDiscovery(this.rootDirectory, {YamlParser? parser})
    : _parser = parser ?? YamlParser();

  @override
  Workspace discover() {
    final rootPubspec = File(_join(rootDirectory, 'pubspec.yaml'));
    if (!rootPubspec.existsSync()) {
      throw IllegalStateException('No pubspec.yaml found at ${rootPubspec.path}. Run from the Jetleaf workspace root.');
    }

    final rootMap = _readPubspec(rootPubspec);
    final root = _packageFrom(rootMap, directory: '.', isRoot: true);

    final rawWorkspace = rootMap['workspace'];
    final members = <WorkspacePackage>[];
    if (rawWorkspace is List) {
      for (final entry in rawWorkspace) {
        final directory = _normalize('$entry');
        final memberPubspec = File(
          _join(rootDirectory, _join(directory, 'pubspec.yaml')),
        );
        if (!memberPubspec.existsSync()) {
          throw IllegalStateException('Workspace member "$directory" has no pubspec.yaml at ${memberPubspec.path}.');
        }
        members.add(
          _packageFrom(
            _readPubspec(memberPubspec),
            directory: directory,
            isRoot: false,
          ),
        );
      }
    }

    final seen = <String, String>{root.name: root.directory};
    for (final member in members) {
      final existing = seen[member.name];
      if (existing != null) {
        throw IllegalStateException('Duplicate workspace package name "${member.name}" in "$existing" and "${member.directory}".');
      }
      seen[member.name] = member.directory;
    }

    return Workspace(
      rootDirectory: rootDirectory,
      root: root,
      members: members,
    );
  }

  Map<String, dynamic> _readPubspec(File file) {
    try {
      return _parser.parseFile(file.path);
    } on FileSystemException catch (error) {
      throw IllegalStateException('Could not read ${file.path}.', cause: error);
    }
  }

  WorkspacePackage _packageFrom(
    Map<String, dynamic> pubspec, {
    required String directory,
    required bool isRoot,
  }) {
    final rawName = pubspec['name'];
    if (rawName is! String || rawName.trim().isEmpty) {
      throw IllegalStateException('Missing "name" in $directory/pubspec.yaml.');
    }

    final rawVersion = pubspec['version'];
    final rawPublishTo = pubspec['publish_to'];

    return WorkspacePackage(
      name: rawName,
      version: rawVersion?.toString() ?? '0.0.0',
      directory: directory,
      publishTo: rawPublishTo?.toString(),
      dependencies: _constraints(pubspec['dependencies']),
      devDependencies: _constraints(pubspec['dev_dependencies']),
      isWorkspaceRoot: isRoot,
    );
  }

  Map<String, String> _constraints(Object? section) {
    if (section is! Map) return const {};
    final constraints = <String, String>{};
    section.forEach((key, value) {
      if (key is! String) return;
      constraints[key] = value is String ? value : (value?.toString() ?? '');
    });
    return Map<String, String>.unmodifiable(constraints);
  }

  String _join(String base, String relative) {
    if (relative == '.' || relative.isEmpty) return base;
    final trimmed = base.endsWith('/')
        ? base.substring(0, base.length - 1)
        : base;
    return '$trimmed/$relative';
  }

  String _normalize(String relative) {
    var normalized = relative.trim().replaceAll('\\', '/');
    while (normalized.startsWith('./')) {
      normalized = normalized.substring(2);
    }
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized.isEmpty ? '.' : normalized;
  }
}
