import 'dart:io';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_init_command_run_init}
/// Init command: creates the Jetleaf configuration file for a project.
///
/// This is the entry point the CLI dispatches to when the user runs the `init`
/// subcommand. It decides which directories are Dart projects, writes a
/// `Jetleaf` configuration file into each one that lacks it, and reports
/// progress on standard output. It never overwrites an existing configuration:
/// a project that already has one is reported and skipped, so running `init`
/// repeatedly is safe.
///
/// ### Parameters
/// - [args]: the raw CLI arguments after the executable name, typically
///   `['init', ...]`. The command name is always the first element and is
///   dropped before positional arguments are read, so the first remaining
///   non-flag argument is the target directory. When no target is given the
///   current working directory is used.
///
/// ### Flags
/// - `--recursive`: scan the target for every Dart project and initialize each
///   one instead of stopping at the target itself.
///
/// Only arguments beginning with `--` are collected as flags, so the `-r`
/// shorthand is not recognized: it is treated as a positional argument and can
/// even become the target directory. Use `--recursive`.
///
/// ### Behavior
/// - When the target directory does not exist, an error is written to stderr
///   and the process exits with code `1` via [exit].
/// - Without `--recursive`, a target that contains a `pubspec.yaml` is
///   initialized directly: an existing `Jetleaf` file yields
///   `Already initialized`, otherwise the file is written.
/// - When the target has no `pubspec.yaml` (or `--recursive` was passed), the
///   tree is scanned with [_findProjects] and each project is initialized or
///   skipped independently, followed by a summary count.
/// - Progress goes to stdout; the only error path is the missing directory.
///
/// ### Example
/// ```dart
/// runInit(['init']);              // initialize the current directory
/// runInit(['init', '--recursive']); // initialize every project below it
/// runInit(['init', 'path/to/app']); // initialize a specific project
/// ```
///
/// ### See Also
/// - [_findProjects]
/// - [_writeConfig]
/// {@endtemplate}
void runInit(List<String> args) {
  final flags = args.where((a) => a.startsWith('--')).toList();
  final positional = args.where((a) => !a.startsWith('--')).skip(1).toList();
  final recursive = flags.contains('--recursive') || flags.contains('-r');
  final targetDir = positional.isNotEmpty ? positional.first : Directory.current.path;

  final root = Directory(targetDir);
  if (!root.existsSync()) {
    stderr.writeln('Error: Directory not found: ${root.path}');
    exit(1);
  }

  final pubspecInTarget = File('${root.path}/${Constant.PUBSPEC_YAML_FILE_NAME}').existsSync();

  if (!recursive && pubspecInTarget) {
    final configPath = '${root.path}/Jetleaf';
    if (File(configPath).existsSync()) {
      print('Already initialized: ${root.path}');
      return;
    }

    print('Initializing ${root.path} ...');
    _writeConfig(root);
    print('Done.');
    return;
  }

  print('Scanning for Dart projects in ${root.path} ...\n');

  final projects = _findProjects(root);

  if (projects.isEmpty) {
    print('No Dart projects found (no pubspec.yaml found).');
    return;
  }

  print('Found ${projects.length} project(s):\n');

  int initialized = 0;
  int skipped = 0;

  for (final project in projects) {
    final configPath = '${project.path}/Jetleaf';
    if (File(configPath).existsSync()) {
      print('  ${_relativePath(root, project)} — already initialized, skipping');
      skipped++;
      continue;
    }

    _writeConfig(project);
    print('  ${_relativePath(root, project)} — initialized');
    initialized++;
  }

  print('\nDone: $initialized initialized, $skipped skipped.');
}

/// {@template jetleaf_tools_init_command_find_projects}
/// Recursively finds Dart project roots under [root].
///
/// A Dart project is identified by the presence of a `pubspec.yaml` file, so
/// the parent directory of every such file is a candidate root. The scan is
/// driven by the filesystem rather than by a naming convention, which lets
/// `init --recursive` work on monorepos and nested examples alike.
///
/// ### Parameters
/// - [root]: the directory to walk recursively.
///
/// ### Returns
/// The list of project directories, sorted by path so output and processing
/// order are deterministic across runs. Empty when no `pubspec.yaml` exists.
///
/// ### Behavior
/// Generated and vendored trees are pruned by inspecting each candidate's path
/// relative to [root]: entries whose relative path starts with, or contains,
/// `.dart_tool`, `build` or `node_modules` are skipped. Both the leading form
/// (`build/...`) and the nested form (`.../build/...`) are checked, so a
/// `pubspec.yaml` buried inside those directories never causes initialization.
///
/// The walk itself is not pruned before descending; excluded files are filtered
/// as they are encountered.
///
/// ### See Also
/// - [runInit]
/// {@endtemplate}
List<Directory> _findProjects(Directory root) {
  final projects = <Directory>[];

  for (final entity in root.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith(Constant.PUBSPEC_YAML_FILE_NAME)) {
      final rel = entity.path.substring(root.path.length + 1);
      if (rel.startsWith('.dart_tool') ||
          rel.startsWith('build') ||
          rel.startsWith('node_modules') ||
          rel.contains('/.dart_tool/') ||
          rel.contains('/build/') ||
          rel.contains('/node_modules/')) {
        continue;
      }
      projects.add(Directory(entity.parent.path));
    }
  }

  projects.sort((a, b) => a.path.compareTo(b.path));
  return projects;
}

/// {@template jetleaf_tools_init_command_write_config}
/// Writes the `Jetleaf` configuration file at the root of [project].
///
/// The file is a small YAML document, produced through [_toYaml], that records
/// the package name, the enabled extensions and the Jetleaf framework packages
/// the project depends on. It is what the builder and the devtool read at
/// startup to know what to index and watch.
///
/// ### Parameters
/// - [project]: the project root. Its `pubspec.yaml` is read when present and
///   `Jetleaf` is written into the same directory, overwriting any existing
///   file (callers check for existence first when overwriting must be avoided).
///
/// ### pubspec parsing
/// The `pubspec.yaml` text is scanned line by line and parsed conservatively:
/// - the first `name:` line supplies the configuration name; when there is no
///   pubspec or no name line, [Constant.UNKNOWN_PACKAGE_NAME] (`unknown`) is
///   used;
/// - while inside a `dependencies:` or `dev_dependencies:` block, a line that
///   is indented by exactly two spaces, contains a `:`, and mentions
///   `jetleaf` contributes its key as a framework package. Commented keys and
///   duplicates are ignored, and a change of indentation or a new top-level key
///   ends the block;
/// - when no framework package is found, the list falls back to `['jetleaf']`.
///
/// ### Emitted configuration
/// - `version: 1` and `name`;
/// - an `extensions.builder` block with `enabled`, `autoIndex`,
///   `indexOnStartup`, `watchPaths` (`lib/`, `bin/`, `test/`) and
///   `excludePaths` (`.dart_tool/`, `build/`, `.jetleaf/`);
/// - an `extensions.devtool` block with `enabled`, `daemonPort: 9876`,
///   `autoHotReload` and `showTerminal`;
/// - a `framework.packages` list.
///
/// ### See Also
/// - [runInit]
/// - [_toYaml]
/// {@endtemplate}
void _writeConfig(Directory project) {
  final pubspecFile = File('${project.path}/${Constant.PUBSPEC_YAML_FILE_NAME}');
  var packageName = Constant.UNKNOWN_PACKAGE_NAME;
  final jetleafDeps = <String>[];

  if (pubspecFile.existsSync()) {
    final lines = pubspecFile.readAsStringSync().split('\n');
    var inDeps = false;
    var inDevDeps = false;

    for (final line in lines) {
      final trimmed = line.trimLeft();

      if (trimmed.startsWith('name:')) {
        packageName = line.split(':').last.trim();
      }

      if (trimmed == 'dependencies:') {
        inDeps = true;
        inDevDeps = false;
        continue;
      }
      if (trimmed == 'dev_dependencies:') {
        inDeps = false;
        inDevDeps = true;
        continue;
      }

      if (inDeps || inDevDeps) {
        if (!line.startsWith(' ') && trimmed.contains(':')) {
          inDeps = false;
          inDevDeps = false;
        } else if (line.startsWith('  ') && !line.startsWith('    ') &&
            trimmed.contains(':') && trimmed.contains('jetleaf')) {
          final depName = trimmed.split(':').first.trim();
          if (!depName.startsWith('#') && !jetleafDeps.contains(depName)) {
            jetleafDeps.add(depName);
          }
        }
      }
    }
  }

  final config = {
    'version': 1,
    'name': packageName,
    'extensions': {
      'builder': {
        'enabled': true,
        'autoIndex': true,
        'indexOnStartup': true,
        'watchPaths': ['lib/', 'bin/', 'test/'],
        'excludePaths': [
          '.dart_tool/',
          'build/',
          '${Constant.WORKSPACE_DIR_NAME}/',
        ],
      },
      'devtool': {
        'enabled': true,
        'daemonPort': 9876,
        'autoHotReload': true,
        'showTerminal': true,
      },
    },
    'framework': {
      'packages': jetleafDeps.isNotEmpty ? jetleafDeps : ['jetleaf'],
    },
  };

  final yamlContent = _toYaml(config);
  File('${project.path}/Jetleaf').writeAsStringSync(yamlContent);
}

/// {@template jetleaf_tools_init_command_to_yaml}
/// Serializes [map] to the small YAML subset used by the `Jetleaf` file.
///
/// A full YAML emitter is unnecessary here because the configuration is a
/// fixed, trusted structure of maps, lists, strings and scalars. This routine
/// covers exactly those shapes and keeps the output stable and readable.
///
/// ### Parameters
/// - [map]: the value tree to serialize. Nested values may themselves be maps,
///   lists, strings or scalars.
/// - [indent]: the current nesting depth, two spaces per level. It is applied
///   recursively and callers normally omit it (default `0`).
///
/// ### Returns
/// The YAML text. Nested maps are emitted as an indented block under their
/// key, lists as `- item` lines, strings are wrapped in double quotes, and any
/// other value is written with `toString`.
///
/// ### Notes
/// This is not a general YAML serializer: it does not escape quotes inside
/// strings and treats only `Map<String, dynamic>` values as nested maps (a map
/// with a different static type falls through to the scalar branch). It is
/// intended only for the configuration produced by [_writeConfig].
///
/// ### See Also
/// - [_writeConfig]
/// {@endtemplate}
String _toYaml(Map<String, dynamic> map, {int indent = 0}) {
  final buf = StringBuffer();
  final pad = '  ' * indent;

  for (final entry in map.entries) {
    final key = entry.key;
    final value = entry.value;

    if (value is Map<String, dynamic>) {
      buf.writeln('$pad$key:');
      buf.write(_toYaml(value, indent: indent + 1));
    } else if (value is List) {
      buf.writeln('$pad$key:');
      for (final item in value) {
        buf.writeln('$pad  - $item');
      }
    } else if (value is String) {
      buf.writeln('$pad$key: "$value"');
    } else {
      buf.writeln('$pad$key: $value');
    }
  }

  return buf.toString();
}

/// {@template jetleaf_tools_init_command_relative_path}
/// Returns [target]'s path relative to [base] for display.
///
/// Progress lines during a recursive init are easier to read when they show
/// `packages/foo` instead of the full absolute path, so this helper trims the
/// shared prefix before printing.
///
/// ### Parameters
/// - [base]: the root the path is measured against.
/// - [target]: the directory to describe.
///
/// ### Returns
/// The portion of [target]'s path after [base], with a single leading
/// separator removed. When [target] is not inside [base], its path is returned
/// unchanged (it may be absolute).
///
/// ### Notes
/// The check is a plain string prefix test, not a path-component comparison: a
/// sibling such as `/root/app2` would be treated as inside `/root/app`. It is
/// sufficient for the paths produced by [_findProjects], which always descend
/// from the base.
///
/// ### See Also
/// - [runInit]
/// {@endtemplate}
String _relativePath(Directory base, Directory target) {
  final basePath = base.path;
  if (target.path.startsWith(basePath)) {
    final rel = target.path.substring(basePath.length);
    return rel.startsWith('/') ? rel.substring(1) : rel;
  }
  return target.path;
}