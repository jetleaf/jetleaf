import 'dart:io';

import 'package:path/path.dart' as p;

import 'project_extension_descriptor.dart';

/// {@template jetleaf_project_extension_entrypoint_writer}
/// Writes the entrypoint that runs a project's own build extensions.
///
/// The file lives under `.jetleaf/build/` and imports each extension library
/// directly. Running it through `dart run` compiles it in the project's package
/// context, which is the only way Dart can load project-defined extension code
/// without mirrors.
/// {@endtemplate}
final class ProjectExtensionEntrypointWriter {
  /// Project-relative path of the generated entrypoint.
  static const String ENTRYPOINT_PATH =
      '.jetleaf/build/extension_entrypoint.dart';

  /// {@macro jetleaf_project_extension_entrypoint_writer}
  const ProjectExtensionEntrypointWriter();

  /// Writes the entrypoint for [extensions] and returns it.
  ///
  /// Returns `null` and removes any previous entrypoint when [extensions] is
  /// empty.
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
      ..writeln("import 'package:jetleaf_tools/jetleaf_tools.dart';");

    for (var i = 0; i < extensions.length; i++) {
      buffer.writeln("import '${extensions[i].libraryUri}' as ext$i;");
    }

    buffer
      ..writeln()
      ..writeln('Future<void> main(List<String> args) async {')
      ..writeln('  exitCode = await runProjectExtensions(')
      ..writeln('    args,')
      ..writeln('    projectRoot: Directory.current,')
      ..writeln('    extensions: <BuildExtension>[');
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