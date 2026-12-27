import 'package:jetleaf_core/lang.dart';

import './project_extension_descriptor.dart';

/// {@template jetleaf_project_extension_discoverer}
/// Finds `PluginExtension` implementations declared in the project or its
/// dependencies.
///
/// The build scans the project together with its resolved packages, so an
/// extension shipped by a dependency or dev dependency is discovered the same
/// way as one in the root package. Two exclusions keep that predictable:
/// `jetleaf_tools`' own built-ins are not auto-run (use `--extension=<id>`),
/// and `test/` sources are ignored even in a test-mode scan.
///
/// A class qualifies when it is concrete and its supertype chain reaches
/// `PluginExtension`.
/// {@endtemplate}
final class ProjectExtensionDiscoverer {
  /// {@template jetleaf_project_extension_discoverer_constructor}
  /// Creates a stateless discoverer.
  ///
  /// Discovery is a pure function of the declarations passed to [discover],
  /// so the instance holds no configuration and can be shared, recreated or
  /// reused freely.
  ///
  /// ### See Also
  /// - [discover]
  /// {@endtemplate}
  const ProjectExtensionDiscoverer();

  /// {@template jetleaf_project_extension_discoverer_discover}
  /// Finds usable extensions among [components] and returns them sorted.
  ///
  /// The build passes every declaration indexed for the project and its
  /// resolved packages. A declaration is kept only when all of the following
  /// hold:
  /// - it is concrete;
  /// - its library is not part of `jetleaf_tools`;
  /// - it is not under a `test/` directory;
  /// - its supertype chain reaches `PluginExtension`;
  /// - it exposes an unnamed constructor with no required parameters.
  ///
  /// ### Parameters
  /// - [components]: declarations to inspect, typically from the build's
  ///   declaration index. Their order does not matter because the result is
  ///   sorted.
  ///
  /// ### Returns
  /// One [ProjectExtensionDescriptor] per qualifying class, sorted by class
  /// name with [String.compareTo]. The list is empty when nothing qualifies.
  ///
  /// ### Behavior
  /// Exclusions are checked before the supertype walk, so excluded
  /// declarations cost nothing. The walk is recursive over superclasses and
  /// interfaces and stops at a class it has already visited, so a cyclic type
  /// graph terminates.
  ///
  /// ### Notes
  /// Abstract classes are skipped even when a concrete subclass exists,
  /// because the subclass is discovered on its own. A class that declares no
  /// constructors is treated as having the implicit unnamed one.
  /// {@endtemplate}
  List<ProjectExtensionDescriptor> discover({required List<ClassDeclaration> components}) {
    final byName = {for (final component in components) component.getName(): component};
    final descriptors = <ProjectExtensionDescriptor>[];

    for (final component in components) {
      if (component.getIsAbstract()) continue;

      final uri = component.getLibrary().getUri();
      if (uri.startsWith('package:jetleaf_tools/')) continue;
      if (uri.contains('/test/')) continue;
      if (!_reachesBuildExtension(component, byName, <String>{})) continue;
      if (!_hasUsableConstructor(component)) continue;

      descriptors.add(
        ProjectExtensionDescriptor(
          libraryUri: uri,
          className: component.getName(),
        ),
      );
    }

    descriptors.sort((a, b) => a.className.compareTo(b.className));
    return descriptors;
  }

  /// {@template jetleaf_project_extension_discoverer_reaches_build_extension}
  /// Whether [component] extends or implements `PluginExtension`, directly or
  /// through another declaration.
  ///
  /// The walk checks the superclass first, then every interface, comparing
  /// simple class names. A name matches immediately when it is literally
  /// `PluginExtension`; otherwise the declaration is looked up in [byName] and
  /// walked in turn.
  ///
  /// ### Parameters
  /// - [component]: declaration to test.
  /// - [byName]: every declaration in the scan keyed by class name, used to
  ///   follow a supertype to its own declaration.
  /// - [visited]: names already walked on this path. It is mutated and makes
  ///   the recursion terminate on cyclic type graphs.
  ///
  /// ### Returns
  /// `true` when the chain reaches `PluginExtension`, `false` otherwise.
  /// {@endtemplate}
  bool _reachesBuildExtension(ClassDeclaration component, Map<String, ClassDeclaration> byName, Set<String> visited) {
    if (!visited.add(component.getName())) return false;

    final superClass = component.getSuperClass();
    if (superClass != null) {
      if (superClass.getName() == 'PluginExtension') return true;
      final declaration = byName[superClass.getName()];
      if (declaration != null && _reachesBuildExtension(declaration, byName, visited)) {
        return true;
      }
    }

    for (final interface in component.getInterfaces()) {
      if (interface.getName() == 'PluginExtension') return true;
      final declaration = byName[interface.getName()];
      if (declaration != null && _reachesBuildExtension(declaration, byName, visited)) {
        return true;
      }
    }

    return false;
  }

  /// {@template jetleaf_project_extension_discoverer_has_usable_constructor}
  /// Whether [component] can be instantiated with no arguments.
  ///
  /// The generated entrypoint writes `ClassName()`, so the class needs an
  /// unnamed constructor whose parameters are all optional or defaulted.
  ///
  /// ### Parameters
  /// - [component]: declaration to test.
  ///
  /// ### Returns
  /// `true` when the class declares no constructors (Dart then supplies an
  /// implicit unnamed one), or when at least one unnamed constructor has no
  /// required parameter. Named constructors never qualify, and an unnamed
  /// constructor with a required parameter makes the class unusable.
  /// {@endtemplate}
  bool _hasUsableConstructor(ClassDeclaration component) {
    final constructors = component.getConstructors();
    if (constructors.isEmpty) return true;

    final unnamed = constructors.where((constructor) => constructor.getName().isEmpty);
    return unnamed.any(
      (constructor) => !constructor.getParameters().any((parameter) => parameter.getIsRequired()),
    );
  }
}