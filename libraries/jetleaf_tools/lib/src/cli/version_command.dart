import 'dart:io';

import './jl_command.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template version_command}
/// Prints the `jetleaf_build` package version.
///
/// Resolves `pubspec.yaml` by walking up from the running script, so both
/// `dart run jetleaf_tools:jl` and compiled `jl` binaries report correctly.
///
/// {@endtemplate}
final class VersionCommand extends JlCommand {
  /// {@macro version_command}
  const VersionCommand();

  @override
  String get name => 'version';

  @override
  String get description => 'Print the jetleaf_tools version.';

  @override
  String get usage => '''
Usage: jl version

Description:
  $description
''';

  @override
  Future<int> run(List<String> args) async {
    print('jl ${await _version()}');
    return 0;
  }

  /// Reads the `version:` field near the running script.
  ///
  /// Walks up to four levels from `Platform.script` (covers
  /// `bin/jl.dart` through pub-cache snapshot layouts).
  ///
  /// **Returns:** the version string, or `unknown` when unreadable.
  Future<String> _version() async {
    try {
      // bin/jl.dart -> libraries/jetleaf_tools/bin -> walk up to package root.
      var dir = Directory(Platform.script.toFilePath()).parent;
      for (var i = 0; i < 4; i++) {
        final pubspec = File('${dir.path}/${Constant.PUBSPEC_YAML_FILE_NAME}');
        if (await pubspec.exists()) {
          for (final line in await pubspec.readAsLines()) {
            final t = line.trim();
            if (t.startsWith('version:')) {
              return t.split(':').last.trim();
            }
          }
        }
        dir = dir.parent;
      }
    } catch (_) {}
    return Constant.UNKNOWN_PACKAGE_NAME;
  }
}