import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_project_extension_descriptor}
/// One build extension declared in the project being built.
///
/// The descriptor is what the generated entrypoint needs: the library that
/// declares the class and the class name. The class must have an unnamed
/// constructor without required parameters.
/// {@endtemplate}
final class ProjectExtensionDescriptor with EqualsAndHashCode {
  /// {@template jetleaf_project_extension_descriptor_library_uri}
  /// The `package:` URI of the library that declares the extension class.
  ///
  /// The generated entrypoint imports this URI, so it must be importable from
  /// the project being built: either the root package or one of its resolved
  /// dependencies. It is a `package:` URI rather than a relative path because
  /// the entrypoint lives under `.jetleaf/build/`, where a relative import
  /// would resolve against the wrong directory.
  ///
  /// ### See Also
  /// - [className]
  /// {@endtemplate}
  final String libraryUri;

  /// {@template jetleaf_project_extension_descriptor_class_name}
  /// The simple name of the extension class inside [libraryUri].
  ///
  /// The entrypoint writes `extN.<className>()`, so the class must be public
  /// and have an unnamed constructor callable with no arguments. A name that
  /// the library does not export fails when the generated entrypoint is
  /// compiled, not at discovery time.
  ///
  /// ### See Also
  /// - [libraryUri]
  /// {@endtemplate}
  final String className;

  /// {@template jetleaf_project_extension_descriptor_constructor}
  /// Creates a descriptor for one declared extension.
  ///
  /// Instances are value objects: the class mixes in [EqualsAndHashCode] over
  /// both fields, so two descriptors naming the same library and class are
  /// equal.
  ///
  /// ### Parameters
  /// - [libraryUri]: `package:` URI of the declaring library.
  /// - [className]: name of the extension class in that library.
  /// {@endtemplate}
  const ProjectExtensionDescriptor({
    required this.libraryUri,
    required this.className,
  });

  @override
  List<Object?> equalizedProperties() => [libraryUri, className];
}