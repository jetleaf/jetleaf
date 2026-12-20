import 'package:jetleaf_core/lang.dart';

import 'project_extension_descriptor.dart';

/// {@template jetleaf_project_extension_discoverer}
/// Finds `BuildExtension` implementations declared in the project itself.
///
/// Only classes from `package:<rootPackage>/` are considered, so framework
/// extensions and dependency extensions are not re-run by the project. A class
/// qualifies when it is concrete and its supertype chain reaches
/// `BuildExtension`.
/// {@endtemplate}
final class ProjectExtensionDiscoverer {
  /// {@macro jetleaf_project_extension_discoverer}
  const ProjectExtensionDiscoverer();

  /// Returns the project's extensions sorted by class name.
  ///
  /// Classes without an unnamed constructor that can be called with no
  /// arguments are left out; the generated entrypoint could not instantiate
  /// them.
  List<ProjectExtensionDescriptor> discover({
    required List<ClassDeclaration> components,
    required String packageName,
  }) {
    final byName = {for (final component in components) component.getName(): component};
    final descriptors = <ProjectExtensionDescriptor>[];

    for (final component in components) {
      if (component.getIsAbstract()) continue;

      final uri = component.getLibrary().getUri();
      if (!uri.startsWith('package:$packageName/')) continue;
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

  /// Whether [component] or one of its supertypes is `BuildExtension`.
  bool _reachesBuildExtension(
    ClassDeclaration component,
    Map<String, ClassDeclaration> byName,
    Set<String> visited,
  ) {
    if (!visited.add(component.getName())) return false;

    final superClass = component.getSuperClass();
    if (superClass != null) {
      if (superClass.getName() == 'BuildExtension') return true;
      final declaration = byName[superClass.getName()];
      if (declaration != null &&
          _reachesBuildExtension(declaration, byName, visited)) {
        return true;
      }
    }

    for (final interface in component.getInterfaces()) {
      if (interface.getName() == 'BuildExtension') return true;
      final declaration = byName[interface.getName()];
      if (declaration != null &&
          _reachesBuildExtension(declaration, byName, visited)) {
        return true;
      }
    }

    return false;
  }

  /// Whether [component] has an unnamed constructor with no required
  /// parameters.
  bool _hasUsableConstructor(ClassDeclaration component) {
    final constructors = component.getConstructors();
    if (constructors.isEmpty) return true;

    final unnamed = constructors.where((constructor) => constructor.getName().isEmpty);
    return unnamed.any(
      (constructor) =>
          !constructor.getParameters().any((parameter) => parameter.getIsRequired()),
    );
  }
}