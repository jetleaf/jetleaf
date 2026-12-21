// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'dart:io';

import '../cache/indexer/proxy_emitter.dart';
import '../utils/workspace.dart';
import './jl_command.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_cli_proxy_command}
/// The `jl proxy` subcommand: emits interceptable `$$JLInterfaced$$` proxies
/// for stereotype-annotated pods only, without running the rest of the build.
///
/// Proxies are normally written as one stage of `jl build`. This command runs
/// just the proxy-emission pass (`emitProxiesForProject`) so the generated
/// files under `<projectRoot>/lib/_jetleaf/proxies/` can be inspected or
/// committed without rebuilding the runtime manifest, cache or AOT registry.
/// Nothing is cached, tree-shaken or registered here.
///
/// The command requires a package root (a directory containing
/// `pubspec.yaml`), accepts `--root` and `--verbose`, and at a pub workspace
/// root fans out to every member, failing if any member failed.
///
/// ### Notes
/// - Only stereotype-annotated classes (for example `@Service`,
///   `@RestController` or `@Configuration`) are considered; plain classes are
///   ignored by the emitter.
/// - `-h` or `--help` prints [usage] and returns `0` without emitting anything.
///
/// ### See Also
/// - [JlCommand]
/// - [Workspace]
/// {@endtemplate}
final class ProxyCommand extends JlCommand {
  /// {@template jetleaf_tools_cli_proxy_command_constructor}
  /// Creates the stateless `jl proxy` command.
  ///
  /// Every option is parsed from the arguments of each run, so the command
  /// holds no per-invocation state and can be a shared const instance.
  /// {@endtemplate}
  const ProxyCommand();

  @override
  String get name => 'proxy';

  @override
  String get description =>
      'Emit interceptable proxies for stereotype-annotated components.';

  @override
  String get usage => '''
Usage: jl proxy [options]

Discovers stereotype-annotated classes (e.g. @Service, @RestController,
@Configuration) under lib/ and writes one JLInterfaced proxy per proxiable
class into <projectRoot>/lib/_jetleaf/proxies/.

Proxies are normally written by `jl build` on every build. `jl proxy` runs
only the proxy emission pass — useful when you want to inspect or commit the
generated proxies without rebuilding the whole runtime manifest.

Options:
  --root <dir>     Project directory (default: current directory). A pub
                   workspace root (pubspec.yaml declares `workspace:`)
                   emits proxies for every member in sequence.
  --verbose        Stream scan and generation logs.
  -h, --help       Show this help.
''';

  @override
  Future<int> run(List<String> args) async {
    if (args.contains('-h') || args.contains('--help')) {
      print(usage);
      return 0;
    }

    final root = _flagValue(args, '--root') ?? Directory.current.path;
    final directory = Directory(root);
    if (!directory.existsSync()) {
      stderr.writeln('Error: root not found: $root');
      return 1;
    }
    if (!File('${directory.path}/${Constant.PUBSPEC_YAML_FILE_NAME}').existsSync()) {
      stderr.writeln('Error: not a package: ${directory.path} (expected pubspec.yaml)');
      return 1;
    }

    final verbose = args.contains('--verbose');

    // Workspace fan-out: `jl proxy` at a workspace root emits for each member.
    if (Workspace.isRoot(directory)) {
      var failures = 0;
      for (final member in Workspace.members(directory)) {
        print('==> Proxies for workspace member: ${member.path}');
        final result = await _emit(member, verbose);
        if (result == null) failures++;
      }
      return failures == 0 ? 0 : 1;
    }

    final result = await _emit(directory, verbose);
    return result == null ? 1 : 0;
  }

  /// {@template jetleaf_tools_cli_proxy_command_emit}
  /// Runs the proxy-emission pass for a single package rooted at [root].
  ///
  /// This is the per-directory worker behind [ProxyCommand.run]: the CLI calls
  /// it once for a single package, or once per workspace member. It forwards
  /// [verbose] to `emitProxiesForProject`, prints the number of proxies
  /// written, and turns an emitter failure into a `null` result after writing
  /// the error and stack trace to stderr.
  ///
  /// ### Parameters
  /// - [root]: package root; it must already contain a `pubspec.yaml`.
  /// - [verbose]: when `true`, the emitter streams scan and generation logs.
  ///
  /// ### Returns
  /// The number of proxies written, or `null` when emission failed. A count of
  /// `0` is a success: nothing needed a proxy.
  /// {@endtemplate}
  Future<int?> _emit(Directory root, bool verbose) async {
    try {
      final result = await emitProxiesForProject(
        projectRoot: root,
        verbose: verbose,
      );
      print('  Proxy emission: ${result.written} proxies written');
      return result.written;
    } catch (error, stack) {
      stderr.writeln('Error: proxy emission failed: $error');
      stderr.writeln(stack);
      return null;
    }
  }

  /// {@template jetleaf_tools_cli_proxy_command_flag_value}
  /// Reads a `--flag <value>` or `--flag=<value>` option from [args].
  ///
  /// Static so it can be used without an instance; the command parses `--root`
  /// with it while leaving the rest of the arguments to the emitter.
  ///
  /// ### Parameters
  /// - [args]: raw command arguments, scanned from left to right.
  /// - [flag]: flag name including the leading dashes.
  ///
  /// ### Returns
  /// The first matching value, or `null` when the flag is absent or has no
  /// value.
  ///
  /// ### Notes
  /// The value is returned verbatim and is not validated, so a following flag
  /// can be returned as the value. Only the first occurrence wins.
  /// {@endtemplate}
  static String? _flagValue(List<String> args, String flag) {
    for (var i = 0; i < args.length; i++) {
      final a = args[i];
      if (a == flag && i + 1 < args.length) return args[i + 1];
      if (a.startsWith('$flag=')) return a.substring(flag.length + 1);
    }
    return null;
  }
}