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

/// {@template jetleaf_data_migration_callback_migration_callback_context}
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
///
/// The class is immutable: every value is set by the constructor and exposed
/// through a getter. Equality includes the mode, so two contexts with the same
/// migration but different modes are not equal.
///
/// ### See Also
/// - [MigrationCallback]
/// - [MigrationMode]
/// - [MigrationOperations]
/// {@endtemplate}
final class MigrationCallbackContext with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_callback_migration_callback_context_class}
  /// Reflective [Class] handle for [MigrationCallbackContext].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// It is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MigrationCallbackContext> CLASS = Class<MigrationCallbackContext>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_callback_migration_callback_context_migration}
  /// The migration for a per-migration hook, or `null` for a whole-run hook.
  ///
  /// It is set for [MigrationCallback.beforeEach],
  /// [MigrationCallback.afterEach] and [MigrationCallback.onError], and stays
  /// `null` for [MigrationCallback.beforeMigrate] and
  /// [MigrationCallback.afterMigrate]. Read it through [getMigration].
  /// {@endtemplate}
  final Migration? _migration;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_applied}
  /// The history row, when the caller supplies one.
  ///
  /// The current engine never supplies one, so [getApplied] returns `null` for
  /// the lifecycle hooks. It is kept so a caller that has the row at hand can
  /// pass it without changing the hook signature.
  /// {@endtemplate}
  final AppliedMigration? _applied;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_mode}
  /// The operation being executed.
  ///
  /// Always set, since the constructor requires it, and read through
  /// [getMode]. It tells a hook whether it runs during `migrate`, `undo`,
  /// `validate`, `repair` or another [MigrationMode].
  /// {@endtemplate}
  final MigrationMode _mode;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_error}
  /// The failure for [MigrationCallback.onError], otherwise `null`.
  ///
  /// It holds the object thrown by the failed migration, after the transaction
  /// has rolled back. Read it through [getError]; it is `null` for every hook
  /// except `onError`.
  /// {@endtemplate}
  final Object? _error;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_operations}
  /// The operations handle for running statements from a callback.
  ///
  /// It exposes the same SQL and document operations the migration itself uses,
  /// so a hook can run companion statements, seed data or record an audit row.
  /// Read it through [getOperations]; it may be `null` when none was supplied.
  /// {@endtemplate}
  final MigrationOperations? _operations;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_constructor}
  /// Creates a callback context.
  ///
  /// Only [mode] is required; the remaining values default to `null` and are
  /// `null` for hooks that do not receive them.
  ///
  /// ### Parameters
  /// - [mode]: the operation being executed.
  /// - [migration]: the current migration, for per-migration hooks.
  /// - [applied]: the history row, if known.
  /// - [error]: the failure, for error hooks.
  /// - [operations]: a handle for running SQL or document statements.
  ///
  /// ### Example
  /// ```dart
  /// final event = MigrationCallbackContext(
  ///   mode: MigrationMode.migrate,
  ///   migration: migration,
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [MigrationCallbackContext]
  /// {@endtemplate}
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

  /// {@template jetleaf_data_migration_callback_migration_callback_context_get_migration}
  /// Returns the migration being applied, if this is a per-migration hook.
  ///
  /// ### Returns
  /// The migration for [MigrationCallback.beforeEach],
  /// [MigrationCallback.afterEach] and [MigrationCallback.onError]; `null` for
  /// the whole-run hooks.
  /// {@endtemplate}
  Migration? getMigration() => _migration;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_get_applied}
  /// Returns the history row associated with the event, if one was supplied.
  ///
  /// ### Returns
  /// The row, or `null`. The current migration engine does not attach it to the
  /// lifecycle hooks.
  /// {@endtemplate}
  AppliedMigration? getApplied() => _applied;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_get_mode}
  /// Returns the operation being executed.
  ///
  /// ### Returns
  /// A [MigrationMode] such as `migrate`, `validate` or `undo`. It is always
  /// non-null: the constructor requires it, unlike the other values.
  /// {@endtemplate}
  MigrationMode getMode() => _mode;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_get_error}
  /// Returns the error raised by a failed migration, if any.
  ///
  /// ### Returns
  /// The thrown object for [MigrationCallback.onError], otherwise `null`.
  /// {@endtemplate}
  Object? getError() => _error;

  /// {@template jetleaf_data_migration_callback_migration_callback_context_get_operations}
  /// Returns the operations handle for running your own SQL or document
  /// statements from a callback.
  ///
  /// ### Returns
  /// The handle, or `null` when none was supplied.
  ///
  /// ### See Also
  /// - [MigrationOperations]
  /// {@endtemplate}
  MigrationOperations? getOperations() => _operations;

  @override
  List<Object?> equalizedProperties() => [_migration, _applied, _mode, _error, _operations];
}

/// {@template jetleaf_data_migration_callback_migration_callback}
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
///
/// ### See Also
/// - [AbstractMigrationCallback]
/// - [MigrationCallbackContext]
/// {@endtemplate}
abstract interface class MigrationCallback implements Ordered {
  /// {@template jetleaf_data_migration_callback_migration_callback_class}
  /// Reflective [Class] handle for [MigrationCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// It is registered under [PackageNames.DATA] and describes the hook
  /// contract, so registered implementations are discovered through it.
  /// {@endtemplate}
  static final Class<MigrationCallback> CLASS = Class<MigrationCallback>(null, PackageNames.DATA);

  @override
  int getOrder() => 0;

  /// {@template jetleaf_data_migration_callback_migration_callback_is_default}
  /// Returns `true` if this callback is provided by the framework rather than
  /// the application.
  ///
  /// ### Returns
  /// `false` by default. When
  /// `jetleaf.data.migration.skip-default-callbacks` is set, callbacks that
  /// return `true` are filtered out.
  /// {@endtemplate}
  bool isDefault() => false;

  /// {@template jetleaf_data_migration_callback_migration_callback_before_migrate}
  /// Invoked once before the migration loop starts.
  ///
  /// The context has the mode and the operations handle, but no migration.
  ///
  /// ### Parameters
  /// - [event]: the run context; [MigrationCallbackContext.getMigration]
  ///   returns `null` here.
  ///
  /// ### Behavior
  /// An exception thrown here aborts the run before any migration executes.
  /// {@endtemplate}
  Future<void> beforeMigrate(MigrationCallbackContext event) async {}

  /// {@template jetleaf_data_migration_callback_migration_callback_after_migrate}
  /// Invoked once after the whole operation succeeds.
  ///
  /// The context has the mode and the operations handle. It is not called when
  /// a migration fails.
  ///
  /// ### Parameters
  /// - [event]: the run context, with no migration attached.
  /// {@endtemplate}
  Future<void> afterMigrate(MigrationCallbackContext event) async {}

  /// {@template jetleaf_data_migration_callback_migration_callback_before_each}
  /// Invoked before a single migration is applied.
  ///
  /// The context carries the migration and the operations handle. It runs
  /// before the per-migration transaction opens.
  ///
  /// ### Parameters
  /// - [event]: the per-migration context; [MigrationCallbackContext.getMigration]
  ///   returns the migration about to run.
  /// {@endtemplate}
  Future<void> beforeEach(MigrationCallbackContext event) async {}

  /// {@template jetleaf_data_migration_callback_migration_callback_after_each}
  /// Invoked after a single migration is applied successfully.
  ///
  /// The context carries the migration and the operations handle. It runs
  /// after the per-migration transaction commits.
  ///
  /// ### Parameters
  /// - [event]: the per-migration context for the migration that just
  ///   committed.
  /// {@endtemplate}
  Future<void> afterEach(MigrationCallbackContext event) async {}

  /// {@template jetleaf_data_migration_callback_migration_callback_on_error}
  /// Invoked when a migration fails.
  ///
  /// The context carries the migration, the error and the operations handle.
  /// It runs after the transaction rollback and after a failed history row is
  /// recorded, before the `MigrationException` is thrown.
  ///
  /// ### Parameters
  /// - [event]: the failure context; [MigrationCallbackContext.getError]
  ///   returns the thrown object and [MigrationCallbackContext.getMigration]
  ///   the migration that failed.
  ///
  /// ### Notes
  /// An exception thrown from this hook replaces the `MigrationException` that
  /// would otherwise be reported.
  /// {@endtemplate}
  Future<void> onError(MigrationCallbackContext event) async {}
}

/// {@template jetleaf_data_migration_callback_abstract_migration_callback}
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
///
/// ### See Also
/// - [MigrationCallback]
/// - [MigrationCallbackContext]
/// {@endtemplate}
abstract class AbstractMigrationCallback implements MigrationCallback {
  /// {@template jetleaf_data_migration_callback_abstract_migration_callback_class}
  /// Reflective [Class] handle for [AbstractMigrationCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// It is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<AbstractMigrationCallback> CLASS = Class<AbstractMigrationCallback>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_callback_abstract_migration_callback_constructor}
  /// Creates a callback with no-op hooks.
  ///
  /// The constructor has no parameters and takes no configuration: a subclass
  /// customizes behaviour by overriding hooks, not by passing values here. It
  /// is `const`, so a stateless subclass can be a compile-time constant.
  /// {@endtemplate}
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