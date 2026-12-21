import 'dart:io';

import '../cache/indexer/build_command.dart' as builder;
import '../utils/workspace.dart';
import './jl_command.dart';

/// {@template jetleaf_tools_cli_build_command}
/// The `jl build` subcommand: builds declaration caches, indexes, runtime
/// hints and the production runtime manifest for a Jetleaf project.
///
/// The command is a thin CLI shell around `runBuild` from
/// `src/cache/indexer/build_command.dart`. It owns only the options the shell
/// needs to interpret (`--root` and `-h`/`--help`), resolves the project
/// directory, and forwards every remaining argument unchanged so the build
/// pipeline keeps control of `--test`, `--skip-tree-shaking` and
/// `--extension=<id>`.
///
/// When the resolved directory is a pub workspace root (its `pubspec.yaml`
/// declares a `workspace:` list), the command fans out: it builds each member
/// in sequence, prints a separator per member, and reports success only when
/// every member succeeded. Running it inside a member directory behaves like a
/// normal single-project build.
///
/// ### Contract and invariants
/// - [JlCommand.run] returns a process exit code and does not throw: a build
///   failure is caught, written to stderr with its stack trace, and reported
///   as `1`.
/// - A `--root` directory that does not exist is reported before any build
///   work starts.
/// - `-h` or `--help` prints [usage] and returns `0` without building.
///
/// ### See Also
/// - [JlCommand]
/// - [Workspace]
/// {@endtemplate}
final class BuildCommand extends JlCommand {
  /// {@template jetleaf_tools_cli_build_command_constructor}
  /// Creates the stateless `jl build` command.
  ///
  /// The command stores nothing: options are read from the argument list of
  /// each run, so one const instance can serve any number of invocations.
  /// {@endtemplate}
  const BuildCommand();

  @override
  String get name => 'build';

  @override
  String get description =>
      'Build Jetleaf caches and the production runtime manifest.';

  @override
  String get usage => '''
Usage: jl build [options]

Builds declaration metadata, indexes, runtime hints, and a production
runtime manifest under .jetleaf/build/.

Options:
  --root <dir>          Project root (default: current directory). A pub
                        workspace root (pubspec.yaml declares `workspace:`)
                        builds every member in sequence.
  --test                Include test declarations in the manifest.
  --skip-tree-shaking   Generate a complete manifest without optimization.
  --show-extension-logs[=true|<extensionId>]
                        Print logs emitted by build extensions. Without a
                        value (or with `true`) every extension is shown; with
                        an extension id only that extension is shown.
  -h, --help            Show this help.
''';

  @override
  Future<int> run(List<String> args) async {
    if (args.contains('-h') || args.contains('--help')) {
      print(usage);
      return 0;
    }
    final root = _flagValue(args, '--root') ?? Directory.current.path;
    final directory = Directory(root).absolute;
    if (!directory.existsSync()) {
      stderr.writeln('Error: root not found: $root');
      return 1;
    }
    try {
      // Workspace fan-out: `jl build` at a workspace root builds each member
      // in turn and fails if any member fails.
      if (Workspace.isRoot(directory)) {
        var failures = 0;
        for (final member in Workspace.members(directory)) {
          print('==> Building workspace member: ${member.path}');
          final exitCode = await builder.runBuild(args, root: member);
          if (exitCode != 0) {
            failures++;
            stderr.writeln('==> member build failed: ${member.path} (exit $exitCode)');
          }
        }
        return failures == 0 ? 0 : 1;
      }
      return await builder.runBuild(args, root: directory);
    } catch (error, stack) {
      stderr.writeln('Error: Jetleaf build failed: $error');
      stderr.writeln(stack);
      return 1;
    }
  }

  /// {@template jetleaf_tools_cli_build_command_flag_value}
  /// Reads the value of [flag] from [args], accepting both `--flag value` and
  /// `--flag=value`.
  ///
  /// It exists so the command can pull `--root` out of the argument list while
  /// leaving every other argument untouched for the build pipeline, which
  /// parses its own options.
  ///
  /// ### Parameters
  /// - [args]: raw CLI arguments, scanned from left to right.
  /// - [flag]: option name including its leading dashes, for example `--root`.
  ///
  /// ### Returns
  /// The first value found for [flag], or `null` when the option is absent or
  /// never has a value.
  ///
  /// ### Notes
  /// The value is returned verbatim and is not validated: a following option
  /// such as `--test` is treated as the value. Only the first occurrence wins;
  /// later repetitions are ignored.
  /// {@endtemplate}
  String? _flagValue(List<String> args, String flag) {
    for (var i = 0; i < args.length; i++) {
      if (args[i] == flag && i + 1 < args.length) {
        return args[i + 1];
      }
      if (args[i].startsWith('$flag=')) {
        return args[i].substring(flag.length + 1);
      }
    }
    return null;
  }
}