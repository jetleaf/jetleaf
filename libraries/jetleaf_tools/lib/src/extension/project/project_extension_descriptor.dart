import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_project_extension_descriptor}
/// One build extension declared in the project being built.
///
/// The descriptor is what the generated entrypoint needs: the library that
/// declares the class and the class name. The class must have an unnamed
/// constructor without required parameters.
/// {@endtemplate}
final class ProjectExtensionDescriptor with EqualsAndHashCode {
  /// `package:` URI of the declaring library.
  final String libraryUri;

  /// Class name.
  final String className;

  /// {@macro jetleaf_project_extension_descriptor}
  const ProjectExtensionDescriptor({
    required this.libraryUri,
    required this.className,
  });

  /// {@macro jetleaf_project_extension_descriptor}
  @override
  List<Object?> equalizedProperties() => [libraryUri, className];
}