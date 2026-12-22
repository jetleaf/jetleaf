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
import 'package:jetleaf_core/logging.dart';

import '../../../dialect/base/database_dialect.dart';
import '../../../dialect/base/sql_dialect.dart';
import '../../../driver/pool/connection_factory.dart';
import '../../../driver/client/database_client.dart';
import '../../../exception/migration_exception.dart';
import '../../../mapping/default_entity_metadata_registry.dart';
import '../../../mapping/column_metadata.dart';
import '../../../mapping/entity_metadata.dart';
import '../../../mapping/entity_metadata_registry.dart';
import '../../../mapping/naming_strategies.dart';
import '../../../mapping/relationship_metadata.dart';

/// {@template jetleaf_ddl_auto_mode}
/// Controls how the schema layer synchronizes `@Entity` models with the
/// database schema during application startup, hot reload, or restart.
///
/// The value comes from the `jetleaf.data.ddl-auto` environment property.
/// `DefaultRepositoryContext` reads it with [parse] (defaulting to [update]
/// when the property is absent), skips synchronization for [none] and
/// [generate], and passes the rest to the [SchemaSynchronizer]. The migration
/// engine also reads it, because [generate] is handled there rather than by
/// [AutoSchemaSynchronizer].
///
/// | Value | Effect |
/// | --- | --- |
/// | [none] | No automatic DDL. |
/// | [validate] | Fail when a table or column is missing. |
/// | [update] | Create missing tables and add missing columns. |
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
  /// [AutoSchemaSynchronizer.synchronize] returns an empty
  /// [SchemaSynchronizationResult] without inspecting or changing the
  /// database. Use it when migrations or an external tool own the schema.
  ///
  /// ### Notes
  /// - [AutoSchemaSynchronizer.dropAll] does not consult the mode, so a direct
  ///   call still drops tables; the repository context only calls it for
  ///   [createDrop].
  /// {@endtemplate}
  none,

  /// {@template jetleaf_ddl_auto_mode_validate}
  /// Checks that every mapped table and column exists, changing nothing.
  ///
  /// [AutoSchemaSynchronizer.synchronize] inspects each entity table and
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
  /// Creates missing tables and adds newly introduced entity columns.
  ///
  /// For each entity, [AutoSchemaSynchronizer.synchronize] inspects the
  /// existing columns first:
  /// - when the inspection returns nothing, it runs `CREATE TABLE IF NOT
  ///   EXISTS` and creates the entity's indexes;
  /// - otherwise it issues `ALTER TABLE ... ADD COLUMN` for every mapped
  ///   column that is not present, logs each addition at info level, and
  ///   re-creates the entity's indexes.
  ///
  /// It never alters, renames or drops an existing column, and it leaves
  /// columns that are no longer mapped in place. This is the default mode when
  /// `jetleaf.data.ddl-auto` is not set.
  ///
  /// ### Notes
  /// - An empty inspection result also means the inspection query failed, so
  ///   a create is attempted and relies on `IF NOT EXISTS`.
  /// - Indexes on an existing table are created on every pass. If the dialect
  ///   does not support `CREATE INDEX IF NOT EXISTS` and the index already
  ///   exists, the underlying driver may reject the statement.
  /// {@endtemplate}
  update,

  /// {@template jetleaf_ddl_auto_mode_create}
  /// Drops existing entity tables and recreates them on startup.
  ///
  /// [AutoSchemaSynchronizer.synchronize] runs `DROP TABLE IF EXISTS` for each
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
  /// destroy it calls [AutoSchemaSynchronizer.dropAll] because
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
  /// [AutoSchemaSynchronizer]: its `synchronize` performs no DDL for this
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
  /// - [value]: one of `none`, `validate`, `update`, `create`, `create-drop`,
  ///   `createdrop` or `generate`.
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
      'create' => DdlAutoMode.create,
      'create-drop' || 'createdrop' => DdlAutoMode.createDrop,
      'generate' => DdlAutoMode.generate,
      _ => throw MigrationException(
          'Unsupported jetleaf.data.ddl-auto value "$value" — expected one of: none, validate, update, create, create-drop, generate',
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
/// call [dropAll] on shutdown. [AutoSchemaSynchronizer] is the default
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
/// - [AutoSchemaSynchronizer]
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
  /// - [AutoSchemaSynchronizer.CLASS]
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
  /// [DdlAutoMode.update] creates missing tables and columns,
  /// [DdlAutoMode.create] and [DdlAutoMode.createDrop] recreate tables, and
  /// [DdlAutoMode.none] and [DdlAutoMode.generate] do nothing. The order of
  /// [entityTypes] is preserved, so a table that depends on another should be
  /// listed after it.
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
  /// - [AutoSchemaSynchronizer.synchronize]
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
  /// - Non-[SqlDialect] dialects return immediately without touching the
  ///   database.
  /// {@endtemplate}
  Future<void> dropAll(Iterable<Type> entityTypes);
}

/// {@template jetleaf_schema_synchronization_result}
/// Immutable summary of the DDL actions executed by
/// [AutoSchemaSynchronizer.synchronize].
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
  /// An unmodifiable list, empty unless [DdlAutoMode.create] or
  /// [DdlAutoMode.createDrop] ran.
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

/// {@template jetleaf_auto_schema_synchronizer}
/// Default [SchemaSynchronizer] that aligns `@Entity` definitions with the
/// target database schema on startup, hot reload, or context restart.
///
/// It resolves each entity's [EntityMetadata] from a registry, renders DDL
/// with an [SqlDialect], and executes it over a [DatabaseClient] either
/// directly or leased from a [ConnectionFactory]. [DdlAutoMode.none],
/// [DdlAutoMode.validate], [DdlAutoMode.update], [DdlAutoMode.create] and
/// [DdlAutoMode.createDrop] are handled here; [DdlAutoMode.generate] is left
/// to the migration engine.
///
/// It is normally created by `DefaultSchemaSynchronizerFactory` rather than
/// directly, but constructing it is useful in tests or scripts.
///
/// ### Usage Example
/// ```dart
/// final synchronizer = AutoSchemaSynchronizer(
///   client: databaseClient,
///   dialect: const PostgreSqlDialect(),
///   mode: DdlAutoMode.update,
/// );
/// final result = await synchronizer.synchronize([User, Order]);
/// ```
///
/// ### See Also
/// - [DdlAutoMode]
/// - [SchemaSynchronizationResult]
/// - [SchemaSynchronizer]
/// {@endtemplate}
final class AutoSchemaSynchronizer with EqualsAndHashCode implements SchemaSynchronizer {
  /// {@template jetleaf_auto_schema_synchronizer_class}
  /// Reflective [Class] handle for [AutoSchemaSynchronizer].
  ///
  /// A [Class] is Jetleaf's descriptor of a Dart type. The repository context
  /// uses it to resolve the synchronizer by type when it configures migration
  /// support.
  ///
  /// ### See Also
  /// - [SchemaSynchronizer.CLASS]
  /// {@endtemplate}
  static final Class<AutoSchemaSynchronizer> CLASS = Class<AutoSchemaSynchronizer>(null, PackageNames.DATA);

  /// {@template jetleaf_auto_schema_synchronizer_client}
  /// Direct [DatabaseClient] used when no [ConnectionFactory] pool is
  /// supplied.
  ///
  /// Set from the constructor's `client` argument. The constructor asserts
  /// that either this or [_connectionFactory] is non-null. When it is set,
  /// [_withClient] runs every statement on the same client and never closes
  /// it; the caller owns its lifecycle.
  /// {@endtemplate}
  final DatabaseClient? _client;

  /// {@template jetleaf_auto_schema_synchronizer_connection_factory}
  /// [ConnectionFactory] used to lease and release connections per sync pass.
  ///
  /// Consulted only when [_client] is null. [_withClient] leases one
  /// connection for the pass and closes it when the pass completes, including
  /// when it throws, so the connection returns to the pool.
  /// {@endtemplate}
  final ConnectionFactory? _connectionFactory;

  /// {@template jetleaf_auto_schema_synchronizer_dialect}
  /// Target [DatabaseDialect] used to render DDL and introspection queries.
  ///
  /// Only [SqlDialect] implementations execute DDL. For any other dialect both
  /// [synchronize] and [dropAll] return without touching the database, so a
  /// document-store dialect is a silent no-op.
  /// {@endtemplate}
  final DatabaseDialect _dialect;

  /// {@template jetleaf_auto_schema_synchronizer_metadata_registry}
  /// Registry used to resolve [EntityMetadata] for each `@Entity` type.
  ///
  /// Set from the constructor's `metadataRegistry` argument, defaulting to
  /// [DefaultEntityMetadataRegistry.instance]. Metadata supplies the table
  /// name, columns and indexes the synchronizer renders.
  /// {@endtemplate}
  final EntityMetadataRegistry _metadataRegistry;

  /// {@template jetleaf_auto_schema_synchronizer_mode}
  /// Configured synchronization mode controlling DDL execution behavior.
  ///
  /// Exposed by [getMode] and read on every [synchronize] call. It is fixed at
  /// construction and not changed afterwards.
  /// {@endtemplate}
  final DdlAutoMode _mode;

  /// {@template jetleaf_auto_schema_synchronizer_logger}
  /// Logger for emitting schema synchronization diagnostics.
  ///
  /// Resolved from [LogFactory] for [AutoSchemaSynchronizer]. It is used to
  /// report added columns at info level, and the message is only emitted when
  /// [Log.getIsInfoEnabled] is true.
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog(AutoSchemaSynchronizer);

  /// {@template jetleaf_auto_schema_synchronizer_constructor}
  /// Creates a synchronizer bound to a client or a connection pool.
  ///
  /// Prefer a [DatabaseClient] when the caller already owns one, and a
  /// [ConnectionFactory] when connections should be leased per pass. The
  /// dialect is the only mandatory resource besides one of those two.
  ///
  /// ### Parameters
  /// - [client]: a direct database client.
  /// - [connectionFactory]: a pool leased per sync pass when [client] is null.
  /// - [dialect]: the target dialect; required.
  /// - [metadataRegistry]: source of entity metadata. Defaults to
  ///   [DefaultEntityMetadataRegistry.instance].
  /// - [mode]: synchronization mode. Defaults to [DdlAutoMode.update].
  ///
  /// ### Throws
  /// An [AssertionError] when both [client] and [connectionFactory] are null.
  /// Dart only evaluates assertions in checked mode, so a release build can
  /// construct an unusable instance; the failure then surfaces later as a null
  /// dereference on the first sync pass.
  ///
  /// ### Example
  /// ```dart
  /// final synchronizer = AutoSchemaSynchronizer(
  ///   connectionFactory: connectionPool,
  ///   dialect: const PostgreSqlDialect(),
  ///   mode: DdlAutoMode.validate,
  /// );
  /// ```
  /// {@endtemplate}
  AutoSchemaSynchronizer({
    DatabaseClient? client,
    ConnectionFactory? connectionFactory,
    required DatabaseDialect dialect,
    EntityMetadataRegistry? metadataRegistry,
    DdlAutoMode mode = DdlAutoMode.update,
  })  : assert(client != null || connectionFactory != null, 'Either client or connectionFactory must be provided'),
        _client = client,
        _connectionFactory = connectionFactory,
        _dialect = dialect,
        _metadataRegistry = metadataRegistry ?? DefaultEntityMetadataRegistry.instance,
        _mode = mode;

  @override
  DdlAutoMode getMode() => _mode;

  /// {@template jetleaf_auto_schema_synchronizer_collection_table}
  /// Resolves the physical table and columns of an element collection.
  ///
  /// Defaults mirror the mapping conventions: the table is
  /// `<owner table>_<property>`, the join column is
  /// `<owner table>_<owner id>`, and the value column is the property name.
  ///
  /// ### Parameters
  /// - [owner]: metadata of the owning entity.
  /// - [relationship]: the element-collection relationship.
  ///
  /// ### Returns
  /// A record with the table name, join column and value column.
  /// {@endtemplate}
  ({String table, String joinColumn, String valueColumn}) _collectionTableFor(
    EntityMetadata<dynamic> owner,
    RelationshipMetadata relationship,
  ) {
    final ownerTable = owner.getTableName();
    final ownerId = owner.getIdColumn()?.getName() ?? 'id';
    return (
      table: relationship.resolveCollectionTable(ownerTable),
      joinColumn: relationship.resolveJoinColumn(ownerTable, ownerId),
      valueColumn: relationship.resolveValueColumn(),
    );
  }

  /// {@template jetleaf_auto_schema_synchronizer_create_collection_table}
  /// Renders the `CREATE TABLE` statement for an element-collection table.
  ///
  /// The join column takes the owner id column type and the value column the
  /// element type. Both are `NOT NULL`. No primary key is declared because an
  /// ordered `List` element collection may legitimately contain duplicates.
  ///
  /// ### Parameters
  /// - [dialect]: the SQL dialect rendering names and types.
  /// - [owner]: metadata of the owning entity.
  /// - [relationship]: the element-collection relationship.
  ///
  /// ### Returns
  /// The DDL statement, or `null` when the owner has no id column.
  /// {@endtemplate}
  String? _createCollectionTableSql(
    SqlDialect dialect,
    EntityMetadata<dynamic> owner,
    RelationshipMetadata relationship,
  ) {
    final ownerId = owner.getIdColumn();
    if (ownerId == null) return null;

    final names = _collectionTableFor(owner, relationship);
    final ownerType = dialect.getTypeMapper().getColumnType(ownerId);
    final valueType = dialect.getTypeMapper().getColumnType(
      ColumnMetadata(
        name: names.valueColumn,
        property: relationship.getProperty(),
        fieldType: relationship.getTargetEntity(),
      ),
    );

    final keyType = relationship.isMapCollection()
        ? dialect.getTypeMapper().getColumnType(
            ColumnMetadata(
              name: relationship.resolveMapKeyColumn(),
              property: relationship.getProperty(),
              fieldType: relationship.getMapKeyType()!,
            ),
          )
        : null;

    final keyColumn = keyType == null
        ? ''
        : '${dialect.escapeIdentifier(relationship.resolveMapKeyColumn())} $keyType NOT NULL, ';

    return 'CREATE TABLE IF NOT EXISTS ${dialect.escapeIdentifier(names.table)} ('
      '${dialect.escapeIdentifier(names.joinColumn)} $ownerType NOT NULL, '
      '$keyColumn'
      '${dialect.escapeIdentifier(names.valueColumn)} $valueType NOT NULL)';
  }

  /// {@template jetleaf_auto_schema_synchronizer_drop_collection_table}
  /// Renders `DROP TABLE IF EXISTS` for an element-collection table.
  ///
  /// ### Parameters
  /// - [dialect]: the SQL dialect rendering identifiers.
  /// - [owner]: metadata of the owning entity.
  /// - [relationship]: the element-collection relationship.
  ///
  /// ### Returns
  /// The DDL statement.
  /// {@endtemplate}
  String _dropCollectionTableSql(
    SqlDialect dialect,
    EntityMetadata<dynamic> owner,
    RelationshipMetadata relationship,
  ) {
    final names = _collectionTableFor(owner, relationship);
    return 'DROP TABLE IF EXISTS ${dialect.escapeIdentifier(names.table)}';
  }

  /// {@template jetleaf_auto_schema_synchronizer_join_table}
  /// Resolves the join table and columns of an owning many-to-many.
  ///
  /// Defaults mirror the fetching conventions:
  /// `<owner table>_<target table>` for the table,
  /// `<owner table>_<owner id>` for the owner column and
  /// `<target table>_<target id>` for the target column.
  ///
  /// ### Parameters
  /// - [owner]: metadata of the owning entity.
  /// - [relationship]: the many-to-many relationship.
  ///
  /// ### Returns
  /// The resolved names and id columns, or `null` when either side has no id.
  /// {@endtemplate}
  ({String table, String ownerColumn, String targetColumn, ColumnMetadata ownerId, ColumnMetadata targetId})?
      _joinTableFor(EntityMetadata<dynamic> owner, RelationshipMetadata relationship) {
    final ownerId = owner.getIdColumn();
    final target = _metadataRegistry.getForType(relationship.getTargetEntity());
    final targetId = target.getIdColumn();
    if (ownerId == null || targetId == null) return null;

    return (
      table: relationship.getJoinTable() ?? '${SnakeCaseNamingStrategy.toSnakeCase(owner.getTableName())}_${SnakeCaseNamingStrategy.toSnakeCase(target.getTableName())}',
      ownerColumn: relationship.getJoinColumn() ?? '${owner.getTableName()}_${ownerId.getName()}',
      targetColumn: relationship.getInverseJoinColumn() ?? '${target.getTableName()}_${targetId.getName()}',
      ownerId: ownerId,
      targetId: targetId,
    );
  }

  /// {@template jetleaf_auto_schema_synchronizer_create_join_table}
  /// Renders the `CREATE TABLE` statement for a many-to-many join table.
  ///
  /// Both columns are `NOT NULL` and typed from their entity id columns. No
  /// primary key is declared so a duplicated link is tolerated rather than
  /// failing the whole write.
  ///
  /// ### Parameters
  /// - [dialect]: the SQL dialect rendering names and types.
  /// - [owner]: metadata of the owning entity.
  /// - [relationship]: the many-to-many relationship.
  ///
  /// ### Returns
  /// The DDL statement, or `null` when the join table cannot be resolved.
  /// {@endtemplate}
  String? _createJoinTableSql(
    SqlDialect dialect,
    EntityMetadata<dynamic> owner,
    RelationshipMetadata relationship,
  ) {
    final join = _joinTableFor(owner, relationship);
    if (join == null) return null;

    final ownerType = dialect.getTypeMapper().getColumnType(join.ownerId);
    final targetType = dialect.getTypeMapper().getColumnType(join.targetId);

    return 'CREATE TABLE IF NOT EXISTS ${dialect.escapeIdentifier(join.table)} ('
      '${dialect.escapeIdentifier(join.ownerColumn)} $ownerType NOT NULL, '
      '${dialect.escapeIdentifier(join.targetColumn)} $targetType NOT NULL)';
  }

  /// {@template jetleaf_auto_schema_synchronizer_drop_join_table}
  /// Renders `DROP TABLE IF EXISTS` for a many-to-many join table.
  ///
  /// ### Parameters
  /// - [dialect]: the SQL dialect rendering identifiers.
  /// - [owner]: metadata of the owning entity.
  /// - [relationship]: the many-to-many relationship.
  ///
  /// ### Returns
  /// The DDL statement.
  /// {@endtemplate}
  String _dropJoinTableSql(
    SqlDialect dialect,
    EntityMetadata<dynamic> owner,
    RelationshipMetadata relationship,
  ) {
    final join = _joinTableFor(owner, relationship);
    final target = _metadataRegistry.getForType(relationship.getTargetEntity());
    final table = join?.table ??
      relationship.getJoinTable() ??
      '${SnakeCaseNamingStrategy.toSnakeCase(owner.getTableName())}_${SnakeCaseNamingStrategy.toSnakeCase(target.getTableName())}';
    return 'DROP TABLE IF EXISTS ${dialect.escapeIdentifier(table)}';
  }

  /// {@template jetleaf_auto_schema_synchronizer_relationship_columns}
  /// Materializes the foreign-key columns of owning to-one associations as
  /// ordinary [ColumnMetadata].
  ///
  /// Update and validate modes work column by column, so they need the same
  /// name and type the DDL create path renders. Each entry uses the target
  /// entity's id column type and the relationship's optional flag for
  /// nullability. Entries whose name duplicates an explicitly mapped column,
  /// or whose target has no id column, are skipped.
  ///
  /// ### Parameters
  /// - [metadata]: the entity whose associations are resolved.
  ///
  /// ### Returns
  /// A lazy sequence of synthetic column descriptors, possibly empty.
  /// {@endtemplate}
  Iterable<ColumnMetadata> _relationshipColumns(EntityMetadata<dynamic> metadata) sync* {
    final discriminator = metadata.getDiscriminatorColumn();
    if (discriminator != null &&
        metadata.getDiscriminatorValue() != null &&
        metadata.getColumnByName(discriminator) == null) {
      yield ColumnMetadata(name: discriminator, property: discriminator, fieldType: String);
    }

    for (final relationshipColumn in metadata.getRelationshipColumns()) {
      final target = _metadataRegistry.getForType(relationshipColumn.getTargetEntity());
      final targetId = target.getIdColumn();
      if (targetId == null) continue;

      final name = relationshipColumn.resolveName(targetId.getName());
      if (metadata.getColumnByName(name) != null) continue;

      yield ColumnMetadata(
        name: name,
        property: relationshipColumn.getProperty(),
        fieldType: targetId.getFieldType(),
        nullable: relationshipColumn.isNullable(),
      );
    }
  }

  @override
  Future<SchemaSynchronizationResult> synchronize(Iterable<Type> entityTypes) async {
    if (_mode == DdlAutoMode.none) {
      return SchemaSynchronizationResult();
    }

    final dialect = _dialect;
    if (dialect is! SqlDialect) {
      return SchemaSynchronizationResult();
    }

    final types = entityTypes.toList(growable: false);
    if (types.isEmpty) {
      return SchemaSynchronizationResult();
    }

    return _withClient((client) async {
      final tablesCreated = <String>[];
      final columnsAdded = <String>[];
      final indexesCreated = <String>[];
      final tablesDropped = <String>[];
      final statements = <String>[];

      for (final entityType in types) {
        final metadata = _metadataRegistry.getForType(entityType);
        final tableName = metadata.getTableName();

        switch (_mode) {
          case DdlAutoMode.none:
          case DdlAutoMode.generate:
            break;

          case DdlAutoMode.create:
          case DdlAutoMode.createDrop:
            final dropSql = dialect.buildDropTableQuery(metadata);
            await client.execute(dropSql);
            tablesDropped.add(tableName);
            statements.add(dropSql);

            await _createTableAndIndexes(client, dialect, metadata, tablesCreated, indexesCreated, statements);

          case DdlAutoMode.update:
            final existingColumns = await _inspectExistingColumns(client, dialect, metadata);
            if (existingColumns.isEmpty) {
              await _createTableAndIndexes(client, dialect, metadata, tablesCreated, indexesCreated, statements);
            } else {
              for (final column in [...metadata.getColumns(), ..._relationshipColumns(metadata)]) {
                if (!existingColumns.contains(column.getName().toLowerCase())) {
                  final alterSql = dialect.buildAddColumnQuery(metadata, column);
                  await client.execute(alterSql);
                  columnsAdded.add('$tableName.${column.getName()}');
                  statements.add(alterSql);
                  if (_logger.getIsInfoEnabled()) {
                    _logger.info('Added column ${column.getName()} to table $tableName');
                  }
                }
              }

              final existingIndexes = await _inspectExistingIndexes(client, dialect, metadata);
              for (final index in metadata.getIndexes()) {
                if (existingIndexes.contains(index.getName().toLowerCase())) continue;

                final indexSql = dialect.buildCreateIndexQuery(metadata, index);
                try {
                  await client.execute(indexSql);
                  indexesCreated.add(index.getName());
                  statements.add(indexSql);
                } on Object catch (error) {
                  _logger.warn('Could not create index ${index.getName()} on $tableName: $error');
                }
              }
            }

          case DdlAutoMode.validate:
            final existingColumns = await _inspectExistingColumns(
              client,
              dialect,
              metadata,
              rethrowOnError: true,
            );
            if (existingColumns.isEmpty) {
              throw MigrationException('Schema validation failed: table "$tableName" does not exist');
            }
            for (final column in [...metadata.getColumns(), ..._relationshipColumns(metadata)]) {
              if (!existingColumns.contains(column.getName().toLowerCase())) {
                throw MigrationException(
                  'Schema validation failed: column "${column.getName()}" missing on table "$tableName"',
                );
              }
            }

            final existingIndexes = await _inspectExistingIndexes(client, dialect, metadata);
            for (final index in metadata.getIndexes()) {
              if (!existingIndexes.contains(index.getName().toLowerCase())) {
                throw MigrationException(
                  'Schema validation failed: index "${index.getName()}" missing on table "$tableName"',
                );
              }
            }
        }

        if (_mode == DdlAutoMode.update || _mode == DdlAutoMode.create || _mode == DdlAutoMode.createDrop) {
          for (final relationship in metadata.getRelationships()) {
            if (!relationship.isElementCollection()) continue;

            if (_mode == DdlAutoMode.create || _mode == DdlAutoMode.createDrop) {
              final dropSql = _dropCollectionTableSql(dialect, metadata, relationship);
              await client.execute(dropSql);
              statements.add(dropSql);
            }

            final createSql = _createCollectionTableSql(dialect, metadata, relationship);
            if (createSql == null) continue;

            await client.execute(createSql);
            statements.add(createSql);
            tablesCreated.add(_collectionTableFor(metadata, relationship).table);
          }

          for (final relationship in metadata.getRelationships()) {
            if (relationship.isElementCollection() || relationship.getType() != RelationshipType.manyToMany || relationship.getMappedBy() != null) {
              continue;
            }

            if (_mode == DdlAutoMode.create || _mode == DdlAutoMode.createDrop) {
              final dropSql = _dropJoinTableSql(dialect, metadata, relationship);
              await client.execute(dropSql);
              statements.add(dropSql);
            }

            final createSql = _createJoinTableSql(dialect, metadata, relationship);
            if (createSql == null) continue;

            await client.execute(createSql);
            statements.add(createSql);
            final join = _joinTableFor(metadata, relationship);
            if (join != null) tablesCreated.add(join.table);
          }
        }
      }

      return SchemaSynchronizationResult(
        tablesCreated: tablesCreated,
        columnsAdded: columnsAdded,
        indexesCreated: indexesCreated,
        tablesDropped: tablesDropped,
        statementsExecuted: statements,
      );
    });
  }

  @override
  Future<void> dropAll(Iterable<Type> entityTypes) async {
    final dialect = _dialect;
    if (dialect is! SqlDialect) {
      return;
    }

    final types = entityTypes.toList(growable: false);
    if (types.isEmpty) {
      return;
    }

    await _withClient((client) async {
      for (final entityType in types.reversed) {
        final metadata = _metadataRegistry.getForType(entityType);
        for (final relationship in metadata.getRelationships()) {
          if (relationship.isElementCollection()) {
            await client.execute(_dropCollectionTableSql(dialect, metadata, relationship));
          } else if (relationship.getType() == RelationshipType.manyToMany && relationship.getMappedBy() == null) {
            await client.execute(_dropJoinTableSql(dialect, metadata, relationship));
          }
        }
        await client.execute(dialect.buildDropTableQuery(metadata));
      }
    });
  }

  /// {@template jetleaf_auto_schema_synchronizer_create_table_and_indexes}
  /// Creates a table and its indexes for [metadata].
  ///
  /// Executes `CREATE TABLE IF NOT EXISTS` through
  /// [SqlDialect.buildCreateTableQuery], then one `CREATE INDEX` statement per
  /// index via [SqlDialect.buildCreateIndexQuery]. Every executed statement is
  /// appended to [statements], and the created table and index names are
  /// appended to [tablesCreated] and [indexesCreated].
  ///
  /// Used by [synchronize] in [DdlAutoMode.create], [DdlAutoMode.createDrop]
  /// and when [DdlAutoMode.update] finds no existing table.
  ///
  /// ### Parameters
  /// - [client]: the connection that executes the DDL.
  /// - [dialect]: the SQL dialect that renders the statements.
  /// - [metadata]: the entity whose table is created.
  /// - [tablesCreated], [indexesCreated], [statements]: accumulators mutated
  ///   in place for the caller's final result.
  /// {@endtemplate}
  Future<void> _createTableAndIndexes(
    DatabaseClient client,
    SqlDialect dialect,
    EntityMetadata<dynamic> metadata,
    List<String> tablesCreated,
    List<String> indexesCreated,
    List<String> statements,
  ) async {
    final createSql = dialect.buildCreateTableQuery(metadata);
    await client.execute(createSql);
    tablesCreated.add(metadata.getTableName());
    statements.add(createSql);

    for (final index in metadata.getIndexes()) {
      final indexSql = dialect.buildCreateIndexQuery(metadata, index);
      await client.execute(indexSql);
      indexesCreated.add(index.getName());
      statements.add(indexSql);
    }
  }

  /// {@template jetleaf_auto_schema_synchronizer_inspect_existing_columns}
  /// Returns the lowercase names of the columns that already exist for
  /// [metadata]'s table.
  ///
  /// Runs [SqlDialect.buildInspectColumnsQuery] through [client] and reads
  /// `column_name`, `COLUMN_NAME` or `name` from every returned row, lowercasing
  /// each name so comparisons with metadata column names are
  /// case-insensitive. [DdlAutoMode.update] and [DdlAutoMode.validate] use it
  /// to detect a missing table or newly added entity fields.
  ///
  /// ### Returns
  /// The existing column names in lowercase, or an empty set when the table
  /// does not exist.
  ///
  /// ### Notes
  /// An empty set is also returned when the query itself fails: the error is
  /// swallowed, so callers cannot distinguish a missing table from an
  /// inspection failure. In [DdlAutoMode.validate] both cases surface as a
  /// "table does not exist" [MigrationException]; in [DdlAutoMode.update] both
  /// lead to a create attempt that relies on `IF NOT EXISTS`.
  /// {@endtemplate}
  Future<Set<String>> _inspectExistingColumns(
    DatabaseClient client,
    SqlDialect dialect,
    EntityMetadata<dynamic> metadata, {
    bool rethrowOnError = false,
  }) async {
    try {
      final result = await client.query(dialect.buildInspectColumnsQuery(metadata));
      final columns = <String>{};
      for (final row in result.getRows()) {
        final name = row['column_name'] ?? row['COLUMN_NAME'] ?? row['name'];
        if (name != null) {
          columns.add(name.toString().toLowerCase());
        }
      }
      return columns;
    } on Object catch (error) {
      if (rethrowOnError) {
        throw MigrationException('Could not inspect table "${metadata.getTableName()}": $error', error);
      }
      return const <String>{};
    }
  }

  /// {@template jetleaf_auto_schema_synchronizer_inspect_existing_indexes}
  /// Returns the lowercase names of the indexes that already exist for
  /// [metadata]'s table.
  ///
  /// Runs [SqlDialect.buildInspectIndexesQuery] through [client] and reads
  /// `index_name`, `INDEX_NAME` or `name` from every returned row, lowercasing
  /// each name so comparisons with metadata index names are case-insensitive.
  /// [DdlAutoMode.update] uses it to create only the indexes an entity
  /// declares but the table lacks.
  ///
  /// ### Returns
  /// The existing index names in lowercase, or an empty set when the table does
  /// not exist or the query fails. Failures are swallowed, so an empty set does
  /// not distinguish the two; a create attempt follows either way and relies on
  /// the dialect's error handling.
  /// {@endtemplate}
  Future<Set<String>> _inspectExistingIndexes(
    DatabaseClient client,
    SqlDialect dialect,
    EntityMetadata<dynamic> metadata,
  ) async {
    try {
      final result = await client.query(dialect.buildInspectIndexesQuery(metadata));
      final indexes = <String>{};
      for (final row in result.getRows()) {
        final name = row['index_name'] ?? row['INDEX_NAME'] ?? row['name'];
        if (name != null) {
          indexes.add(name.toString().toLowerCase());
        }
      }
      return indexes;
    } on Object {
      return const <String>{};
    }
  }

  /// {@template jetleaf_auto_schema_synchronizer_with_client}
  /// Runs [action] with a [DatabaseClient].
  ///
  /// Uses [_client] directly when it is set. Otherwise leases a connection from
  /// [_connectionFactory] and closes it in a `finally` block, so the
  /// connection is returned to the pool even when [action] throws. Both
  /// [synchronize] and [dropAll] funnel their database work through it.
  ///
  /// ### Parameters
  /// - [action]: the work to run against the resolved client.
  ///
  /// ### Returns
  /// Whatever [action] returns.
  /// {@endtemplate}
  Future<T> _withClient<T>(Future<T> Function(DatabaseClient client) action) async {
    final direct = _client;
    if (direct != null) {
      return action(direct);
    }
    final leased = await _connectionFactory!.getConnection();
    try {
      return await action(leased);
    } finally {
      await leased.close();
    }
  }

  @override
  List<Object?> equalizedProperties() => [_dialect, _metadataRegistry, _mode];
}