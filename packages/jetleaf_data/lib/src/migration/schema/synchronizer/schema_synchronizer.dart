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

import '../../../exception/migration_exception.dart';

/// {@template jetleaf_ddl_auto_mode}
/// Controls how the schema layer synchronizes `@Entity` models with the
/// database schema during application startup, hot reload, or restart.
///
/// The value comes from the `jetleaf.data.ddl-auto` environment property.
/// `DefaultRepositoryContext` reads it with [parse] (defaulting to [update]
/// when the property is absent), skips synchronization for [none] and
/// [generate], and passes the rest to the [SchemaSynchronizer]. The migration
/// engine also reads it, because [generate] is handled there rather than by
/// `AutoSchemaSynchronizer`.
///
/// | Value | Effect |
/// | --- | --- |
/// | [none] | No automatic DDL. |
/// | [validate] | Fail when a table or column is missing. |
/// | [update] | Create missing tables, add missing columns and alter changed ones. |
/// | [updateDrop] | [update] plus dropping removed indexes, columns and tables. |
/// | [create] | Drop and recreate every entity table. |
/// | [createDrop] | [create] on startup, drop on shutdown. |
/// | [generate] | Write versioned migrations from the metadata diff. |
///
/// ### Usage Example
/// ```dart
/// final mode = DdlAutoMode.parse('update');
/// final synchronizer = AutoSchemaSynchronizer(
///   client: databaseClient,
///   dialect: const PostgreSqlDialect(),
///   mode: mode,
/// );
/// ```
///
/// ### See Also
/// - [SchemaSynchronizer]
/// - [SchemaSynchronizationResult]
/// {@endtemplate}
enum DdlAutoMode {
  /// {@template jetleaf_ddl_auto_mode_none}
  /// Disables automatic schema synchronization.
  ///
  /// `AutoSchemaSynchronizer.synchronize` returns an empty
  /// [SchemaSynchronizationResult] without inspecting or changing the
  /// database. Use it when migrations or an external tool own the schema.
  ///
  /// ### Notes
  /// - `AutoSchemaSynchronizer.dropAll` does not consult the mode, so a direct
  ///   call still drops tables; the repository context only calls it for
  ///   [createDrop].
  /// {@endtemplate}
  none,

  /// {@template jetleaf_ddl_auto_mode_validate}
  /// Checks that every mapped table and column exists, changing nothing.
  ///
  /// `AutoSchemaSynchronizer.synchronize` inspects each entity table and
  /// throws a [MigrationException] when the table is missing or when one of
  /// the metadata's columns is absent. No DDL is executed in this mode, which
  /// makes it suitable for CI or production where another process owns the
  /// schema.
  ///
  /// ### Notes
  /// - Column comparison is case-insensitive: metadata names are lowercased
  ///   and matched against the inspected names.
  /// - An inspection query that fails is treated like a missing table, so the
  ///   error message may say "table does not exist" even when the table exists
  ///   but could not be read.
  /// {@endtemplate}
  validate,

  /// {@template jetleaf_ddl_auto_mode_update}
  /// Aligns an existing table with the entity metadata without dropping
  /// anything.
  ///
  /// For each entity, `AutoSchemaSynchronizer.synchronize` inspects the live
  /// columns and diffs them against the metadata with the schema differ:
  /// - when the table does not exist, it runs `CREATE TABLE IF NOT EXISTS` and
  ///   creates the entity's indexes;
  /// - otherwise it issues `ALTER TABLE ... ADD COLUMN` for every new column,
  ///   `ALTER TABLE ... ALTER/MODIFY COLUMN` for a changed type or nullability
  ///   when the dialect supports it, and creates missing indexes.
  ///
  /// Removed columns, indexes and tables are left in place; use [updateDrop]
  /// when they must be removed. This is the default mode when
  /// `jetleaf.data.ddl-auto` is not set.
  ///
  /// ### Notes
  /// - An empty inspection result also means the inspection query failed, so
  ///   a create is attempted and relies on `IF NOT EXISTS`.
  /// - Altering a column can narrow a type or add `NOT NULL`; the metadata
  ///   asked for it, but review the change before running it on shared data.
  /// - If the dialect does not support `CREATE INDEX IF NOT EXISTS` and the
  ///   index already exists with a different definition, the driver may reject
  ///   the recreate statement.
  /// {@endtemplate}
  update,

  /// {@template jetleaf_ddl_auto_mode_update_drop}
  /// Behaves like [update] and also drops schema objects that are no longer
  /// mapped.
  ///
  /// The schema differ orders removals after additions, so indexes are dropped
  /// before their columns and columns before their table. This mode is
  /// destructive: removed tables lose every row. It is meant for development
  /// and tests, not for shared data.
  ///
  /// ### Notes
  /// - Parsed from `update-drop` and `updatedrop`.
  /// - Synchronization receives the entity types that still exist, so a table
  ///   whose entity type was deleted from the model is not discovered and is
  ///   not dropped. Use [createDrop] or a migration for that table.
  /// - Element-collection and many-to-many join tables of a removed entity are
  ///   not dropped automatically either; use [createDrop] or a migration.
  /// {@endtemplate}
  updateDrop,

  /// {@template jetleaf_ddl_auto_mode_create}
  /// Drops existing entity tables and recreates them on startup.
  ///
  /// `AutoSchemaSynchronizer.synchronize` runs `DROP TABLE IF EXISTS` for each
  /// entity, then `CREATE TABLE IF NOT EXISTS` with its indexes. It is
  /// destructive: every row in the entity tables is lost, so it is meant for
  /// development and tests rather than shared data.
  ///
  /// ### See Also
  /// - [createDrop]
  /// {@endtemplate}
  create,

  /// {@template jetleaf_ddl_auto_mode_create_drop}
  /// Drops and recreates entity tables on startup, then drops them on
  /// shutdown.
  ///
  /// During startup it behaves like [create]. `DefaultRepositoryContext`
  /// remembers the synchronizer and the synchronized entity types, and on
  /// destroy it calls `AutoSchemaSynchronizer.dropAll` because
  /// [SchemaSynchronizer.getMode] returns this value. Tables are dropped in
  /// reverse order of the entity list.
  ///
  /// ### Notes
  /// - Parsed from both `create-drop` and `createdrop` by [DdlAutoMode.parse].
  /// - The final drop means data written during the run is discarded.
  /// {@endtemplate}
  createDrop,

  /// {@template jetleaf_ddl_auto_mode_generate}
  /// Emits versioned migrations from the difference between entity metadata
  /// and the last recorded schema snapshot, then applies them through the
  /// migration engine.
  ///
  /// This mode is driven by the migration engine, not by
  /// `AutoSchemaSynchronizer`: its `synchronize` performs no DDL for this
  /// value, and `DefaultRepositoryContext` skips schema synchronization
  /// entirely. It requires `jetleaf.data.migration.generate-location` to be
  /// writable so the generated script and snapshot can persist.
  ///
  /// ### See Also
  /// - [none]
  /// - [update]
  /// {@endtemplate}
  generate;

  /// {@template jetleaf_ddl_auto_mode_parse}
  /// Parses a [DdlAutoMode] from the `jetleaf.data.ddl-auto` configuration
  /// value.
  ///
  /// Matching is case-insensitive and ignores surrounding whitespace.
  /// `create-drop` and `createdrop` both map to [DdlAutoMode.createDrop].
  /// `DefaultRepositoryContext` calls this only when the property is set; an
  /// absent property defaults to [DdlAutoMode.update].
  ///
  /// ### Parameters
  /// - [value]: one of `none`, `validate`, `update`, `update-drop`,
  ///   `updatedrop`, `create`, `create-drop`, `createdrop` or `generate`.
  ///
  /// ### Returns
  /// The matching mode.
  ///
  /// ### Throws
  /// [MigrationException] when [value] does not match any supported mode; the
  /// message quotes the rejected value and lists the accepted values.
  ///
  /// ### Example
  /// ```dart
  /// DdlAutoMode.parse('UPDATE');     // DdlAutoMode.update
  /// DdlAutoMode.parse('create-drop'); // DdlAutoMode.createDrop
  /// ```
  /// {@endtemplate}
  static DdlAutoMode parse(String value) {
    return switch (value.trim().toLowerCase()) {
      'none' => DdlAutoMode.none,
      'validate' => DdlAutoMode.validate,
      'update' => DdlAutoMode.update,
      'update-drop' || 'updatedrop' => DdlAutoMode.updateDrop,
      'create' => DdlAutoMode.create,
      'create-drop' || 'createdrop' => DdlAutoMode.createDrop,
      'generate' => DdlAutoMode.generate,
      _ => throw MigrationException(
          'Unsupported jetleaf.data.ddl-auto value "$value" — expected one of: none, validate, update, update-drop, create, create-drop, generate',
        ),
    };
  }
}

/// {@template jetleaf_schema_synchronizer}
/// Contract for reconciling `@Entity` metadata with the physical database
/// schema.
///
/// A synchronizer receives the entity types registered for a repository
/// context and aligns their tables, columns and indexes with the database
/// according to [getMode]. `DefaultRepositoryContext` obtains one from a
/// `SchemaSynchronizerFactory` during startup (and after structural changes or
/// hot reload), runs [synchronize], and keeps it so that `create-drop` mode can
/// call [dropAll] on shutdown. `AutoSchemaSynchronizer` is the default
/// implementation; applications can replace it by registering another
/// factory.
///
/// ### Contract and invariants
/// - Implementations must be safe to call repeatedly on startup and hot
///   reload; callers do not coordinate concurrent runs.
/// - [synchronize] is a no-op, returning an empty result, when there is
///   nothing to do (mode [DdlAutoMode.none], no entity types, or a dialect
///   that cannot execute DDL).
/// - [dropAll] is the shutdown counterpart of [DdlAutoMode.createDrop] and is
///   not guarded by the mode itself.
///
/// ### See Also
/// - [DdlAutoMode]
/// - [SchemaSynchronizationResult]
/// - `AutoSchemaSynchronizer`
/// {@endtemplate}
abstract interface class SchemaSynchronizer {
  /// {@template jetleaf_schema_synchronizer_class}
  /// Reflective [Class] handle for [SchemaSynchronizer].
  ///
  /// A [Class] is Jetleaf's descriptor of a Dart type, carrying the runtime
  /// [Type] and owning package. The context uses it to look up
  /// synchronizer-related pods by type rather than by name.
  ///
  /// ### See Also
  /// - `AutoSchemaSynchronizer.CLASS`
  /// {@endtemplate}
  static final Class<SchemaSynchronizer> CLASS = Class<SchemaSynchronizer>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_synchronizer_get_mode}
  /// Returns the configured [DdlAutoMode].
  ///
  /// The mode decides what [synchronize] does: nothing, validation, creation,
  /// updates or migration generation. The repository context reads it before
  /// synchronizing (to skip [DdlAutoMode.none] and [DdlAutoMode.generate]) and
  /// again on shutdown to decide whether [dropAll] is needed.
  ///
  /// ### Returns
  /// The mode supplied when the synchronizer was created; it does not change
  /// during the synchronizer's lifetime.
  /// {@endtemplate}
  DdlAutoMode getMode();

  /// {@template jetleaf_schema_synchronizer_synchronize}
  /// Synchronizes the schema for [entityTypes].
  ///
  /// What runs depends on [getMode]: [DdlAutoMode.validate] only checks,
  /// [DdlAutoMode.update] creates missing tables, adds columns and alters
  /// changed ones, [DdlAutoMode.updateDrop] additionally drops removed
  /// indexes, columns and tables, [DdlAutoMode.create] and
  /// [DdlAutoMode.createDrop] recreate tables, and [DdlAutoMode.none] and
  /// [DdlAutoMode.generate] do nothing. The order of [entityTypes] is
  /// preserved, so a table that depends on another should be listed after it.
  ///
  /// ### Parameters
  /// - [entityTypes]: the entity classes whose tables should exist. An empty
  ///   iterable is a no-op.
  ///
  /// ### Returns
  /// A [SchemaSynchronizationResult] listing the tables and indexes created,
  /// the columns added, the tables dropped and the DDL statements executed in
  /// order. It is empty when nothing ran.
  ///
  /// ### Throws
  /// [MigrationException] in [DdlAutoMode.validate] when a table or column is
  /// missing. Errors from the driver or dialect propagate for the other
  /// modes.
  ///
  /// ### See Also
  /// - [SchemaSynchronizationResult]
  /// - `AutoSchemaSynchronizer.synchronize`
  /// {@endtemplate}
  Future<SchemaSynchronizationResult> synchronize(Iterable<Type> entityTypes);

  /// {@template jetleaf_schema_synchronizer_drop_all}
  /// Drops the tables for [entityTypes], in reverse order.
  ///
  /// Used by `create-drop` mode during context shutdown, after the synchronizer
  /// has already synchronized these types. Reversing the list mirrors create
  /// order, so tables that depend on others are dropped first. The statement
  /// is `DROP TABLE IF EXISTS`, so types without a resolvable table are
  /// skipped by the dialect rather than failing.
  ///
  /// ### Parameters
  /// - [entityTypes]: the entity classes whose tables should be removed. An
  ///   empty iterable is a no-op.
  ///
  /// ### Returns
  /// A future that completes when every drop statement has executed.
  ///
  /// ### Notes
  /// - The mode is not checked here; the caller decides when to invoke it.
  /// - Non-`SqlDialect` dialects return immediately without touching the
  ///   database.
  /// {@endtemplate}
  Future<void> dropAll(Iterable<Type> entityTypes);
}

/// {@template jetleaf_schema_synchronization_result}
/// Immutable summary of the DDL actions executed by
/// `AutoSchemaSynchronizer.synchronize`.
///
/// The synchronizer accumulates each action as it runs and builds one result
/// per call, so callers can log, assert on, or persist what changed without
/// re-querying the database. It records tables created
/// ([getTablesCreated]), columns added via `ALTER TABLE` ([getColumnsAdded]),
/// indexes created ([getIndexesCreated]), tables dropped ([getTablesDropped]),
/// and the full ordered list of executed SQL statements
/// ([getStatementsExecuted]).
///
/// Equality is value-based over the five lists, so two results with the same
/// contents compare equal.
///
/// ### Usage Example
/// ```dart
/// final result = await synchronizer.synchronize([User, Order]);
/// print('Created tables: ${result.getTablesCreated()}');
/// print('Added columns: ${result.getColumnsAdded()}');
/// ```
///
/// ### See Also
/// - [SchemaSynchronizer.synchronize]
/// {@endtemplate}
final class SchemaSynchronizationResult with EqualsAndHashCode {
  /// {@template jetleaf_schema_synchronization_result_class}
  /// Reflective [Class] handle for [SchemaSynchronizationResult].
  ///
  /// A [Class] describes a Dart type to the pod container. It is useful when a
  /// result is inspected reflectively, for example in diagnostics that walk the
  /// pods or types of a context.
  ///
  /// ### See Also
  /// - [SchemaSynchronizationResult]
  /// {@endtemplate}
  static final Class<SchemaSynchronizationResult> CLASS = Class<SchemaSynchronizationResult>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_synchronization_result_tables_created}
  /// Physical table names created during synchronization.
  ///
  /// Backing store for [getTablesCreated]; a table is appended when its
  /// `CREATE TABLE` statement succeeds. The list is made unmodifiable by the
  /// constructor, so it cannot change after the result is built.
  /// {@endtemplate}
  final List<String> _tablesCreated;

  /// {@template jetleaf_schema_synchronization_result_columns_added}
  /// `table.column` identifiers added via `ALTER TABLE ... ADD COLUMN`.
  ///
  /// Backing store for [getColumnsAdded]. Each entry joins the table name and
  /// the column name with a dot, in the order the columns were added. The list
  /// is unmodifiable.
  /// {@endtemplate}
  final List<String> _columnsAdded;

  /// {@template jetleaf_schema_synchronization_result_indexes_created}
  /// Physical index names created during synchronization.
  ///
  /// Backing store for [getIndexesCreated], filled after each successful
  /// `CREATE INDEX` statement. The list is unmodifiable.
  /// {@endtemplate}
  final List<String> _indexesCreated;

  /// {@template jetleaf_schema_synchronization_result_tables_dropped}
  /// Physical table names dropped prior to recreation.
  ///
  /// Backing store for [getTablesDropped], filled in [DdlAutoMode.create] and
  /// [DdlAutoMode.createDrop]. The list is unmodifiable.
  /// {@endtemplate}
  final List<String> _tablesDropped;

  /// {@template jetleaf_schema_synchronization_result_statements_executed}
  /// Ordered list of DDL statements executed during synchronization.
  ///
  /// Backing store for [getStatementsExecuted]. Statements appear in
  /// execution order, interleaving drops, creates, index creates and column
  /// alters. The list is unmodifiable.
  /// {@endtemplate}
  final List<String> _statementsExecuted;

  /// {@template jetleaf_schema_synchronization_result_constructor}
  /// Creates a result from the accumulated DDL actions.
  ///
  /// The synchronizer builds this at the end of a pass. Each list is copied
  /// into an unmodifiable view, so later changes to the arguments do not affect
  /// the result. All parameters are optional and default to empty lists, which
  /// produces an "nothing happened" result.
  ///
  /// ### Parameters
  /// - [tablesCreated]: physical table names created.
  /// - [columnsAdded]: `table.column` identifiers added.
  /// - [indexesCreated]: physical index names created.
  /// - [tablesDropped]: physical table names dropped.
  /// - [statementsExecuted]: the DDL statements in execution order.
  ///
  /// ### Example
  /// ```dart
  /// final result = SchemaSynchronizationResult(
  ///   tablesCreated: ['users'],
  ///   statementsExecuted: ['CREATE TABLE IF NOT EXISTS users (...)'],
  /// );
  /// ```
  /// {@endtemplate}
  SchemaSynchronizationResult({
    List<String> tablesCreated = const [],
    List<String> columnsAdded = const [],
    List<String> indexesCreated = const [],
    List<String> tablesDropped = const [],
    List<String> statementsExecuted = const [],
  })  : _tablesCreated = List.unmodifiable(tablesCreated),
        _columnsAdded = List.unmodifiable(columnsAdded),
        _indexesCreated = List.unmodifiable(indexesCreated),
        _tablesDropped = List.unmodifiable(tablesDropped),
        _statementsExecuted = List.unmodifiable(statementsExecuted);

  /// {@template jetleaf_schema_synchronization_result_get_tables_created}
  /// Returns the table names created during synchronization.
  ///
  /// ### Returns
  /// An unmodifiable list, empty when no table was created.
  /// {@endtemplate}
  List<String> getTablesCreated() => _tablesCreated;

  /// {@template jetleaf_schema_synchronization_result_get_columns_added}
  /// Returns the `table.column` identifiers added via `ALTER TABLE`.
  ///
  /// ### Returns
  /// An unmodifiable list, empty when no column was added.
  /// {@endtemplate}
  List<String> getColumnsAdded() => _columnsAdded;

  /// {@template jetleaf_schema_synchronization_result_get_indexes_created}
  /// Returns the index names created during synchronization.
  ///
  /// ### Returns
  /// An unmodifiable list, empty when no index was created.
  /// {@endtemplate}
  List<String> getIndexesCreated() => _indexesCreated;

  /// {@template jetleaf_schema_synchronization_result_get_tables_dropped}
  /// Returns the table names dropped during synchronization.
  ///
  /// ### Returns
  /// An unmodifiable list, empty unless [DdlAutoMode.create],
  /// [DdlAutoMode.createDrop] or a destructive [DdlAutoMode.updateDrop] ran.
  /// {@endtemplate}
  List<String> getTablesDropped() => _tablesDropped;

  /// {@template jetleaf_schema_synchronization_result_get_statements_executed}
  /// Returns all DDL statements executed during synchronization, in order.
  ///
  /// ### Returns
  /// An unmodifiable list suitable for logging or replaying the pass.
  /// {@endtemplate}
  List<String> getStatementsExecuted() => _statementsExecuted;

  @override
  List<Object?> equalizedProperties() => [
        _tablesCreated,
        _columnsAdded,
        _indexesCreated,
        _tablesDropped,
        _statementsExecuted,
      ];
}