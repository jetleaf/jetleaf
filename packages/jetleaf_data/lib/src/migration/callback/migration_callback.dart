// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import '../core/migration.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_migration_event}
/// The context passed to [MigrationCallback] hooks.
///
/// It carries only what the hook needs: the operation mode, and, depending on
/// the hook, the migration, the failure and the operations handle. Most fields
/// are optional, so check for `null` before using them.
///
/// | Hook | migration | error | operations |
/// | --- | --- | --- | --- |
/// | beforeMigrate / afterMigrate | no | no | yes |
/// | beforeEach / afterEach | yes | no | yes |
/// | onError | yes | yes | yes |
///
/// The `applied` history row is part of the model but the current engine does
/// not attach it to these hooks, so [getApplied] returns `null` in practice.
/// {@endtemplate}
final class MigrationCallbackContext with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationCallbackContext].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationCallbackContext> CLASS = Class<MigrationCallbackContext>(null, PackageNames.DATA);

  /// The migration for a per-migration hook, or `null` for a whole-run hook.
  final Migration? _migration;

  /// The history row, when the caller supplies one.
  ///
  /// The current engine never supplies one, so [getApplied] returns `null` for
  /// the lifecycle hooks.
  final AppliedMigration? _applied;

  /// The operation being executed.
  ///
  /// Always set, since the constructor requires it.
  final MigrationMode _mode;

  /// The failure for [MigrationCallback.onError], otherwise `null`.
  final Object? _error;

  /// The operations handle for running statements from a callback.
  final MigrationOperations? _operations;

  /// Creates a callback context.
  ///
  /// ### Parameters
  /// - [mode]: the operation being executed.
  /// - [migration]: the current migration, for per-migration hooks.
  /// - [applied]: the history row, if known.
  /// - [error]: the failure, for error hooks.
  /// - [operations]: a handle for running SQL or document statements.
  ///
  /// {@macro jetleaf_migration_event}
  const MigrationCallbackContext({
    required MigrationMode mode,
    Migration? migration,
    AppliedMigration? applied,
    Object? error,
    MigrationOperations? operations,
  })  : _migration = migration,
        _applied = applied,
        _mode = mode,
        _error = error,
        _operations = operations;

  /// Returns the migration being applied, if this is a per-migration hook.
  ///
  /// ### Returns
  /// The migration for [MigrationCallback.beforeEach],
  /// [MigrationCallback.afterEach] and [MigrationCallback.onError]; `null` for
  /// the whole-run hooks.
  Migration? getMigration() => _migration;

  /// Returns the history row associated with the event, if one was supplied.
  ///
  /// ### Returns
  /// The row, or `null`. The current migration engine does not attach it to the
  /// lifecycle hooks.
  AppliedMigration? getApplied() => _applied;

  /// Returns the operation being executed.
  ///
  /// ### Returns
  /// A [MigrationMode] such as `migrate`, `validate` or `undo`. It is always
  /// non-null: the constructor requires it, unlike the other values.
  MigrationMode getMode() => _mode;

  /// Returns the error raised by a failed migration, if any.
  ///
  /// ### Returns
  /// The thrown object for [MigrationCallback.onError], otherwise `null`.
  Object? getError() => _error;

  /// Returns the operations handle for running your own SQL or document
  /// statements from a callback.
  ///
  /// ### Returns
  /// The handle, or `null` when none was supplied.
  MigrationOperations? getOperations() => _operations;

  @override
  List<Object?> equalizedProperties() => [_migration, _applied, _mode, _error, _operations];
}

/// {@template jetleaf_migration_callback}
/// A lifecycle hook invoked around migration operations.
///
/// Callbacks are discovered as pods, filtered by [isDefault] when
/// `jetleaf.data.migration.skip-default-callbacks` is set, sorted in ascending
/// [getOrder], and awaited one at a time. They are the extension point for
/// logging, auditing, seeding data or running companion SQL before and after a
/// run.
///
/// ### Hook order
/// For one run:
/// 1. [beforeMigrate] once, before the migration loop.
/// 2. [beforeEach] before every migration.
/// 3. [afterEach] after every successful migration.
/// 4. [onError] when a migration fails.
/// 5. [afterMigrate] once, after the loop succeeds. It does not run when a
///    migration failed and [onError] ran.
///
/// ### Errors
/// Throwing from a hook aborts the run. An exception from [onError] replaces
/// the final `MigrationException`.
///
/// ### Defaults
/// Every hook is a no-op, so an implementation overrides only what it needs.
/// [AbstractMigrationCallback] exists for exactly that.
///
/// ### Notes
/// Hooks are not invoked when `dry-run` or `skip-executing-migrations` is
/// enabled, because the engine returns before the migration loop.
/// {@endtemplate}
abstract interface class MigrationCallback {
  /// Reflective [Class] handle for [MigrationCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationCallback> CLASS = Class<MigrationCallback>(null, PackageNames.DATA);

  /// Returns the execution order (lower runs first).
  ///
  /// ### Returns
  /// The sort key. The default is `0`; the engine sorts callbacks ascending
  /// with it. Callbacks with equal keys have no guaranteed relative order,
  /// because the sort is not stable.
  int getOrder() => 0;

  /// Returns `true` if this callback is provided by the framework rather than
  /// the application.
  ///
  /// ### Returns
  /// `false` by default. When
  /// `jetleaf.data.migration.skip-default-callbacks` is set, callbacks that
  /// return `true` are filtered out.
  bool isDefault() => false;

  /// Invoked once before the migration loop starts.
  ///
  /// The context has the mode and the operations handle, but no migration.
  Future<void> beforeMigrate(MigrationCallbackContext event) async {}

  /// Invoked once after the whole operation succeeds.
  ///
  /// The context has the mode and the operations handle. It is not called when
  /// a migration fails.
  Future<void> afterMigrate(MigrationCallbackContext event) async {}

  /// Invoked before a single migration is applied.
  ///
  /// The context carries the migration and the operations handle. It runs
  /// before the per-migration transaction opens.
  Future<void> beforeEach(MigrationCallbackContext event) async {}

  /// Invoked after a single migration is applied successfully.
  ///
  /// The context carries the migration and the operations handle. It runs
  /// after the per-migration transaction commits.
  Future<void> afterEach(MigrationCallbackContext event) async {}

  /// Invoked when a migration fails.
  ///
  /// The context carries the migration, the error and the operations handle.
  /// It runs after the transaction rollback and after a failed history row is
  /// recorded, before the `MigrationException` is thrown.
  Future<void> onError(MigrationCallbackContext event) async {}
}

/// {@template jetleaf_abstract_migration_callback}
/// A [MigrationCallback] whose hooks are all no-ops.
///
/// Extend it and override only the hooks you need instead of implementing the
/// whole interface. Ordering and default-callback behaviour stay at their
/// defaults unless you override them too.
///
/// ### Example
/// ```dart
/// @Service()
/// final class AuditCallback extends AbstractMigrationCallback {
///   @override
///   Future<void> afterMigrate(MigrationCallbackContext event) async {
///     // record that a migration run completed
///   }
/// }
/// ```
/// {@endtemplate}
abstract class AbstractMigrationCallback implements MigrationCallback {
  /// Reflective [Class] handle for [AbstractMigrationCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<AbstractMigrationCallback> CLASS = Class<AbstractMigrationCallback>(null, PackageNames.DATA);

  /// Creates a callback with no-op hooks.
  ///
  /// {@macro jetleaf_abstract_migration_callback}
  const AbstractMigrationCallback();

  @override
  int getOrder() => 0;

  @override
  bool isDefault() => false;

  @override
  Future<void> beforeMigrate(MigrationCallbackContext event) async {}

  @override
  Future<void> afterMigrate(MigrationCallbackContext event) async {}

  @override
  Future<void> beforeEach(MigrationCallbackContext event) async {}

  @override
  Future<void> afterEach(MigrationCallbackContext event) async {}

  @override
  Future<void> onError(MigrationCallbackContext event) async {}
}
