import 'dart:io';

import 'package:path/path.dart' as p;

import './project_extension_descriptor.dart';

/// {@template jetleaf_project_extension_entrypoint_writer}
/// Writes the entrypoint that runs a project's own build extensions.
///
/// The file lives under `.jetleaf/build/` and imports each extension library
/// directly. Running it through `dart run` compiles it in the project's package
/// context, which is the only way Dart can load project-defined extension code
/// without mirrors.
/// {@endtemplate}
final class ProjectExtensionEntrypointWriter {
  /// {@template jetleaf_project_extension_entrypoint_writer_entrypoint_path}
  /// Project-relative path of the generated entrypoint.
  ///
  /// It is `.jetleaf/build/extension_entrypoint.dart`, kept inside the build
  /// output directory so it is regenerated on every build and never checked
  /// in. The path is relative because it is joined with the project root,
  /// which can be anywhere on disk.
  /// {@endtemplate}
  static const String ENTRYPOINT_PATH =
      '.jetleaf/build/extension_entrypoint.dart';

  /// {@template jetleaf_project_extension_entrypoint_writer_constructor}
  /// Creates a stateless writer.
  ///
  /// The writer keeps no state: [write] receives the project root and the
  /// descriptors on every call, so one instance can serve several projects.
  ///
  /// ### See Also
  /// - [write]
  /// {@endtemplate}
  const ProjectExtensionEntrypointWriter();

  /// {@template jetleaf_project_extension_entrypoint_writer_write}
  /// Writes the entrypoint for [extensions] and returns the generated file.
  ///
  /// The generated program imports each extension library as `ext0`, `ext1`
  /// and so on, then builds a `<PluginExtension>[...]` list by calling each
  /// class's unnamed constructor. It delegates to `runProjectExtensions`, so
  /// running the file with `dart run` executes the extensions in the project's
  /// own package context.
  ///
  /// ### Parameters
  /// - [projectRoot]: directory the entrypoint is written under. It is joined
  ///   with [ENTRYPOINT_PATH]; missing parent directories are created.
  /// - [extensions]: descriptors to emit, in the order they are listed. Each
  ///   [ProjectExtensionDescriptor.libraryUri] must be importable from the
  ///   generated file.
  ///
  /// ### Returns
  /// The written [File], or `null` when [extensions] is empty.
  ///
  /// ### Behavior
  /// When [extensions] is empty, any previous entrypoint is deleted and
  /// `null` is returned, so a build without project extensions does not leave
  /// a stale program behind. The content is fully regenerated, never appended
  /// to, and flushed to disk before the method returns.
  ///
  /// ### Notes
  /// The file begins with a generated-file warning. Treat it as build output
  /// and do not edit it by hand.
  /// {@endtemplate}
  Future<File?> write({
    required Directory projectRoot,
    required List<ProjectExtensionDescriptor> extensions,
  }) async {
    final file = File(p.join(projectRoot.path, ENTRYPOINT_PATH));

    if (extensions.isEmpty) {
      if (await file.exists()) await file.delete();
      return null;
    }

    final buffer = StringBuffer()
      ..writeln('// GENERATED FILE. Do not edit.')
      ..writeln('// Runs project-defined build extensions through jetleaf_tools.')
      ..writeln("import 'dart:io';")
      ..writeln()
      ..writeln("import 'package:jetleaf_plugin/jetleaf_plugin.dart';")
      ..writeln("import 'package:jetleaf_tools/src/plugin/project/project_extension_runner.dart';");

    for (var i = 0; i < extensions.length; i++) {
      buffer.writeln("import '${extensions[i].libraryUri}' as ext$i;");
    }

    buffer
      ..writeln()
      ..writeln('Future<void> main(List<String> args) async {')
      ..writeln('  exitCode = await runProjectExtensions(')
      ..writeln('    args,')
      ..writeln('    projectRoot: Directory.current,')
      ..writeln('    extensions: <PluginExtension>[');
    for (var i = 0; i < extensions.length; i++) {
      buffer.writeln('      ext$i.${extensions[i].className}(),');
    }
    buffer
      ..writeln('    ],')
      ..writeln('  );')
      ..writeln('}');

    await file.parent.create(recursive: true);
    await file.writeAsString(buffer.toString(), flush: true);
    return file;
  }
}