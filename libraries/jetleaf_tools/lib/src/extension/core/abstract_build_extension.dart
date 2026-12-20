import 'build_api_version.dart';
import '../context/build_context.dart';
import 'build_extension.dart';
import 'build_phase.dart';

/// {@template jetleaf_abstract_build_extension}
/// Reusable base for build extensions.
///
/// Supplies conservative defaults so a concrete extension only overrides what
/// it changes:
/// - version `1.0.0`;
/// - the host's current SPI range;
/// - the `generation` phase;
/// - no ordering dependencies;
/// - priority `0` and non-best-effort.
///
/// [BuildExtension.obtainId] and [run] stay abstract: every extension must
/// define its identity and what it does. A subclass that needs a different
/// phase, priority or dependency list overrides only that method.
///
/// ### See Also
/// - [BuildExtension]
/// - [BuildPhase]
/// - [BuildApiVersion]
/// {@endtemplate}
abstract class AbstractBuildExtension implements BuildExtension {
  /// {@template jetleaf_abstract_build_extension_constructor}
  /// Creates an extension with the base defaults.
  ///
  /// The constructor is `const` and takes no arguments, so subclasses can be
  /// declared as `const` instances when they only hold immutable state. It
  /// registers nothing: an extension joins a build only when the extension
  /// registry returns it to the host.
  ///
  /// ### Example
  /// ```dart
  /// final class MyExtension extends AbstractBuildExtension {
  ///   const MyExtension();
  ///
  ///   @override
  ///   String obtainId() => 'my-extension';
  ///
  ///   @override
  ///   Future<void> run(BuildContext context) async {}
  /// }
  /// ```
  /// {@endtemplate}
  const AbstractBuildExtension();

  @override
  String readVersion() => '1.0.0';

  @override
  BuildApiVersionRange readSupportedApiVersions() => BuildApiVersion.CURRENT_RANGE;

  @override
  Set<BuildPhase> resolvePhases() => const {BuildPhase.generation};

  @override
  List<String> resolveRunsAfter() => const [];

  @override
  int resolvePriority() => 0;

  @override
  bool isBestEffort() => false;

  @override
  Future<void> run(BuildContext context);
}
