import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:meta/meta.dart';

/// A single package discovered in the Jetleaf Dart workspace.
///
/// The workspace root package ([isWorkspaceRoot] is `true`, [directory] is `.`)
/// and every entry listed under `workspace:` in the root `pubspec.yaml` become
/// one of these. The class keeps only the fields publishing needs: identity,
/// location, and the two dependency sections.
///
/// ### Notes
/// - [publishTo] is the raw `publish_to` value, normalised to a string. A value
///   of `none` means the package must never be sent to pub.dev.
/// - Dependency constraints are stored verbatim; `any` is preserved so the
///   orchestrator can reject it before a dry run.
@internal
class WorkspacePackage with EqualsAndHashCode {
  /// The package name declared in its `pubspec.yaml`.
  final String name;

  /// The package version declared in its `pubspec.yaml`.
  final String version;

  /// Directory relative to the workspace root, using `/` separators. The root
  /// package uses `.`.
  final String directory;

  /// The raw `publish_to` value, or `null` when the key is absent.
  final String? publishTo;

  /// Constraints from the `dependencies` section, keyed by package name.
  final Map<String, String> dependencies;

  /// Constraints from the `dev_dependencies` section, keyed by package name.
  final Map<String, String> devDependencies;

  /// Whether this package is the workspace root (the one owning the
  /// `workspace:` list).
  final bool isWorkspaceRoot;

  /// Creates a workspace package descriptor.
  const WorkspacePackage({
    required this.name,
    required this.version,
    required this.directory,
    required this.dependencies,
    required this.devDependencies,
    this.publishTo,
    this.isWorkspaceRoot = false,
  });

  /// Whether `dart pub publish` is allowed to package this workspace member.
  ///
  /// Only an explicit `publish_to: none` disables publishing; any other value
  /// (or an absent key) leaves the package publishable.
  bool get isPublishable => publishTo != 'none';

  /// Whether this package declares a runtime dependency on [packageName].
  bool dependsOn(String packageName) => dependencies.containsKey(packageName);

  @override
  List<Object?> equalizedProperties() => [
    name,
    version,
    directory,
    publishTo,
    dependencies,
    devDependencies,
    isWorkspaceRoot,
  ];
}

/// The discovered Jetleaf workspace: the root package plus its members.
///
/// ### Notes
/// - [packages] keeps declaration order: the root first, then the members in
///   the order written in the root `workspace:` list. The dependency graph uses
///   that order as its deterministic tie-breaker.
@internal
class Workspace with EqualsAndHashCode {
  /// Absolute path of the workspace root directory.
  final String rootDirectory;

  /// The package defined by the root `pubspec.yaml`.
  final WorkspacePackage root;

  /// Workspace members listed in the root `workspace:` section.
  final List<WorkspacePackage> members;

  /// Creates a workspace snapshot.
  const Workspace({
    required this.rootDirectory,
    required this.root,
    required this.members,
  });

  /// The root package followed by every member, in declaration order.
  List<WorkspacePackage> get packages => [root, ...members];

  /// The subset of [packages] that `dart pub publish` may package.
  List<WorkspacePackage> get publishablePackages => packages
      .where((package) => package.isPublishable)
      .toList(growable: false);

  /// Every workspace package name, including the root.
  Set<String> get packageNames => {
    for (final package in packages) package.name,
  };

  /// Looks up a package by name, or `null` when it is not part of the
  /// workspace.
  WorkspacePackage? packageNamed(String name) {
    for (final package in packages) {
      if (package.name == name) return package;
    }
    return null;
  }

  @override
  List<Object?> equalizedProperties() => [rootDirectory, root, members];
}

/// Command-line options accepted by `scripts/publish_all.dart`.
///
/// ### Notes
/// - [yes] skips the interactive confirmation.
/// - [dryRun] stops after the summary, before any real publish.
/// - [help] prints usage and exits.
@internal
class PublishOptions with EqualsAndHashCode {
  /// Whether to publish without asking `Run real publish?`.
  final bool yes;

  /// Whether to stop after the dry runs and the summary.
  final bool dryRun;

  /// Whether to print usage instead of running.
  final bool help;

  /// Creates an option set.
  const PublishOptions({
    this.yes = false,
    this.dryRun = false,
    this.help = false,
  });

  /// Parses [arguments] into a [PublishOptions].
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when an unknown flag is passed.
  static PublishOptions parse(List<String> arguments) {
    var yes = false;
    var dryRun = false;
    var help = false;

    for (final argument in arguments) {
      switch (argument) {
        case '-y':
        case '--yes':
          yes = true;
        case '--dry-run':
          dryRun = true;
        case '-h':
        case '--help':
          help = true;
        default:
          throw IllegalArgumentException('Unknown publish option: $argument');
      }
    }

    return PublishOptions(yes: yes, dryRun: dryRun, help: help);
  }

  @override
  List<Object?> equalizedProperties() => [yes, dryRun, help];
}
