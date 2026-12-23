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

import 'package:jetleaf_core/lang.dart';

import 'package:jetleaf_data/jetleaf_data.dart';

/// {@template jetleaf_sql_script_migration_callback}
/// A [MigrationCallback] that executes SQL script files from the migration
/// locations.
///
/// For each hook it looks for one conventionally named script, reads it if
/// present, splits it into statements and runs them through the context's
/// operations handle ([MigrationCallbackContext.getOperations]). Every script
/// is optional; a missing file means the hook does nothing.
///
/// ### Recognized script names
/// | Hook | Default file |
/// | --- | --- |
/// | beforeMigrate | `beforeMigrate.sql` |
/// | afterMigrate | `afterMigrate.sql` |
/// | beforeEach | `beforeEachMigrate.sql` |
/// | afterEach | `afterEachMigrate.sql` |
/// | onError | `afterMigrateError.sql` |
///
/// The names are configurable through the `scripts` constructor parameter,
/// which defaults to [DEFAULT_SCRIPTS].
///
/// ### Execution rules
/// - Every configured location is searched, in order; a script found in two
///   locations runs twice.
/// - A location the loader does not support, or that lacks the file, is
///   skipped.
/// - Statements run sequentially, in the order the splitter returns them.
/// - The callback opens no transaction of its own and reports as a
///   non-default callback.
/// - A failing statement aborts the callback and propagates.
///
/// ### Usage Example
/// ```dart
/// @Pod()
/// MigrationCallback sqlCallbacks(MigrationResourceLoader loader) =>
///     SqlScriptMigrationCallback(
///       loader: loader,
///       locations: const ['db/migration'],
///     );
/// ```
/// {@endtemplate}
final class SqlScriptMigrationCallback implements MigrationCallback {
  /// {@template jetleaf_sql_script_migration_callback_class}
  /// Reflective [Class] handle for [SqlScriptMigrationCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs the runtime
  /// type with the owning package, [PackageNames.DATA], so the pod registry can
  /// compare and look up the callback with `Class<T>()` instead of
  /// `dart:mirrors`.
  ///
  /// It holds no instance state and is shared by every instance of the type.
  /// {@endtemplate}
  static final Class<SqlScriptMigrationCallback> CLASS = Class<SqlScriptMigrationCallback>(null, PackageNames.DATA);

  /// {@template jetleaf_sql_script_migration_callback_default_scripts}
  /// Default hook-to-file mapping.
  ///
  /// Keys match the [MigrationCallback] method names (`beforeMigrate`,
  /// `afterMigrate`, `beforeEach`, `afterEach`, `onError`) and are the hook
  /// names [_run] receives; the values are script file names resolved under
  /// each configured location.
  ///
  /// The constructor's `scripts` argument replaces this whole map, it does not
  /// merge with it. To change one entry, spread it:
  ///
  /// ```dart
  /// scripts: {...SqlScriptMigrationCallback.DEFAULT_SCRIPTS, 'onError': 'myError.sql'},
  /// ```
  /// {@endtemplate}
  static const Map<String, String> DEFAULT_SCRIPTS = {
    'beforeMigrate': 'beforeMigrate.sql',
    'afterMigrate': 'afterMigrate.sql',
    'beforeEach': 'beforeEachMigrate.sql',
    'afterEach': 'afterEachMigrate.sql',
    'onError': 'afterMigrateError.sql',
  };

  /// {@template jetleaf_sql_script_migration_callback_loader}
  /// The loader that resolves, lists and reads the script files.
  ///
  /// For every location, [_run] asks it through
  /// [MigrationResourceLoader.supports], [MigrationResourceLoader.list] and
  /// [MigrationResourceLoader.read], so the callback works with any resource
  /// scheme the loader understands and skips locations it does not.
  /// {@endtemplate}
  final MigrationResourceLoader _loader;

  /// {@template jetleaf_sql_script_migration_callback_locations}
  /// Locations searched for scripts, in order.
  ///
  /// [_run] walks the list for every hook and executes each match, so a script
  /// that exists in two locations runs twice. The list is stored as given and
  /// not copied.
  /// {@endtemplate}
  final List<String> _locations;

  /// {@template jetleaf_sql_script_migration_callback_scripts}
  /// Hook-to-file mapping used by [_run].
  ///
  /// It is the constructor's `scripts` argument, defaulting to
  /// [DEFAULT_SCRIPTS]. A hook with no entry is a no-op. The map is read on
  /// every call rather than copied, so a mutation made before a hook runs is
  /// observed.
  /// {@endtemplate}
  final Map<String, String> _scripts;

  /// {@template jetleaf_sql_script_migration_callback_splitter}
  /// Splits script text into executable statements.
  ///
  /// Defaults to `const SqlStatementSplitter()`. The splitter is stateless, so
  /// one instance is reused across hooks and locations.
  /// {@endtemplate}
  final SqlStatementSplitter _splitter;

  /// {@template jetleaf_sql_script_migration_callback_order}
  /// Callback priority returned by `getOrder()`.
  ///
  /// Lower values run first. Defaults to `0`. The value is returned unchanged
  /// by the callback's ordering override, so it controls where the engine
  /// places this callback among the others.
  /// {@endtemplate}
  final int _order;

  /// {@template jetleaf_sql_script_migration_callback_constructor}
  /// Creates the callback.
  ///
  /// All arguments are stored as given; nothing is validated or copied.
  ///
  /// ### Parameters
  /// - [loader]: required; reads script files.
  /// - [locations]: required; the locations to search, in order.
  /// - [scripts]: hook-to-file mapping; replaces [DEFAULT_SCRIPTS] entirely.
  /// - [splitter]: statement splitter; defaults to `const SqlStatementSplitter()`.
  /// - [order]: callback ordering, lower first; defaults to `0`.
  ///
  /// {@macro jetleaf_sql_script_migration_callback}
  /// {@endtemplate}
  const SqlScriptMigrationCallback({
    required MigrationResourceLoader loader,
    required List<String> locations,
    Map<String, String> scripts = DEFAULT_SCRIPTS,
    SqlStatementSplitter splitter = const SqlStatementSplitter(),
    int order = 0,
  })  : _loader = loader,
        _locations = locations,
        _scripts = scripts,
        _splitter = splitter,
        _order = order;

  @override
  int getOrder() => _order;

  @override
  bool isDefault() => false;

  /// {@template jetleaf_sql_script_migration_callback_run}
  /// Runs one hook's script.
  ///
  /// Steps:
  /// 1. Reads the operations handle from [event] and the file name from
  ///    [_scripts]. If either is missing, it returns.
  /// 2. For each location in [_locations]:
  ///    - skips it when the loader does not support it;
  ///    - lists its files and skips it when the script is absent;
  ///    - reads the script, splits it into statements, and awaits
  ///      `operations.execute` for each.
  ///
  /// Statements from several locations run in location order. Errors from the
  /// loader, the splitter or the database propagate.
  ///
  /// ### Parameters
  /// - [hook]: the internal hook name (`beforeMigrate`, ...).
  /// - [event]: the callback context; its
  ///   [MigrationCallbackContext.getOperations] supplies the handle.
  /// {@endtemplate}
  Future<void> _run(String hook, MigrationCallbackContext event) async {
    final operations = event.getOperations();
    final fileName = _scripts[hook];
    if (operations == null || fileName == null) return;

    for (final location in _locations) {
      if (!_loader.supports(location)) continue;

      final names = await _loader.list(location);
      if (!names.contains(fileName)) continue;

      final content = await _loader.read(location, fileName);
      for (final statement in _splitter.split(content)) {
        await operations.execute(statement);
      }
    }
  }

  @override
  Future<void> beforeMigrate(MigrationCallbackContext event) => _run('beforeMigrate', event);

  @override
  Future<void> afterMigrate(MigrationCallbackContext event) => _run('afterMigrate', event);

  @override
  Future<void> beforeEach(MigrationCallbackContext event) => _run('beforeEach', event);

  @override
  Future<void> afterEach(MigrationCallbackContext event) => _run('afterEach', event);

  @override
  Future<void> onError(MigrationCallbackContext event) => _run('onError', event);
}