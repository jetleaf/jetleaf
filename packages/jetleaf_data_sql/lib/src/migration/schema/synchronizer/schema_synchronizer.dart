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
import 'package:jetleaf_core/logging.dart';

import 'package:jetleaf_data/jetleaf_data.dart';
import '../../../dialect/base/sql_dialect.dart';
import '../diff/default_schema_differ.dart';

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
  /// ordinary [ColumnMetadata], plus the discriminator when the table owns it.
  ///
  /// Update and validate modes work column by column, so they need the same
  /// name and type the DDL create path renders. Each entry uses the target
  /// entity's id column type and the relationship's optional flag for
  /// nullability. Entries whose name duplicates an explicitly mapped column,
  /// or whose target has no id column, are skipped.
  ///
  /// The discriminator is only yielded for a single-table hierarchy or a
  /// non-hierarchical entity. Joined and table-per-class tables do not store
  /// it: their read plans synthesize it from joins or union literals.
  ///
  /// ### Parameters
  /// - [metadata]: the entity whose associations are resolved.
  ///
  /// ### Returns
  /// A lazy sequence of synthetic column descriptors, possibly empty.
  /// {@endtemplate}
  Iterable<ColumnMetadata> _relationshipColumns(EntityMetadata<dynamic> metadata) sync* {
    final strategy = metadata.getInheritanceStrategy();
    final discriminator = strategy == null || strategy == InheritanceType.singleTable
        ? metadata.getDiscriminatorColumn()
        : null;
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
          case DdlAutoMode.updateDrop:
            await _synchronizeExisting(
              client,
              dialect,
              metadata,
              destructive: _mode == DdlAutoMode.updateDrop,
              columnsAdded: columnsAdded,
              indexesCreated: indexesCreated,
              tablesDropped: tablesDropped,
              statements: statements,
              tablesCreated: tablesCreated,
            );

          case DdlAutoMode.validate:
            await _validateExisting(client, dialect, metadata);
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

  /// {@template jetleaf_auto_schema_synchronizer_synchronize_existing}
  /// Aligns one existing table with the entity metadata.
  ///
  /// The live table is inspected, turned into a [SchemaSnapshot] and diffed
  /// against the snapshot built from [metadata] with [DefaultSchemaDiffer].
  /// Additions and alterations are applied in the differ's order; removals are
  /// applied only when [destructive] is `true`, which is the `update-drop`
  /// mode. Every statement is appended to [statements] and the corresponding
  /// name to the matching result list.
  ///
  /// ### Parameters
  /// - [client], [dialect]: the connection and SQL dialect.
  /// - [metadata]: the entity being synchronized.
  /// - [destructive]: whether removals may run.
  /// - [tablesCreated], [columnsAdded], [indexesCreated], [tablesDropped],
  ///   [statements]: accumulators from the caller.
  /// {@endtemplate}
  Future<void> _synchronizeExisting(
    DatabaseClient client,
    SqlDialect dialect,
    EntityMetadata<dynamic> metadata, {
    required bool destructive,
    required List<String> tablesCreated,
    required List<String> columnsAdded,
    required List<String> indexesCreated,
    required List<String> tablesDropped,
    required List<String> statements,
  }) async {
    final tableName = metadata.getTableName();
    final inspected = await _inspectLiveColumns(client, dialect, metadata);
    if (inspected.isEmpty) {
      await _createTableAndIndexes(client, dialect, metadata, tablesCreated, indexesCreated, statements);
      return;
    }

    final expected = _expectedColumns(metadata, dialect);
    final liveColumns = _liveColumnsFor(inspected, expected);
    final liveIndexes = await _inspectExistingIndexes(client, dialect, metadata);
    final diff = const DefaultSchemaDiffer().diff(
      SchemaSnapshot(tables: {
        tableName.toLowerCase(): SchemaTable(
          name: tableName,
          columns: liveColumns,
          indexes: {
            for (final name in liveIndexes) name: SchemaIndex(name: name, columnList: ''),
          },
        ),
      }),
      _expectedSnapshot(metadata, dialect),
    );

    for (final change in diff.getChanges()) {
      switch (change.getKind()) {
        case SchemaChangeKind.createTable:
          await _createTableAndIndexes(client, dialect, metadata, tablesCreated, indexesCreated, statements);

        case SchemaChangeKind.addColumn:
          final column = _columnByName(metadata, change.getCurrentColumn()!.getName());
          if (column == null) continue;
          final alterSql = dialect.buildAddColumnQuery(metadata, column);
          await client.execute(alterSql);
          columnsAdded.add('$tableName.${column.getName()}');
          statements.add(alterSql);
          if (_logger.getIsInfoEnabled()) {
            _logger.info('Added column ${column.getName()} to table $tableName');
          }

        case SchemaChangeKind.alterColumn:
          await _alterColumn(
            client,
            dialect,
            metadata,
            change,
            columnsAdded: columnsAdded,
            statements: statements,
          );

        case SchemaChangeKind.addIndex:
          final indexName = change.getCurrentIndex()!.getName();
          if (liveIndexes.contains(indexName.toLowerCase())) continue;
          final index = metadata.getIndexes().where((candidate) => candidate.getName() == indexName).firstOrNull;
          if (index == null) continue;
          final indexSql = dialect.buildCreateIndexQuery(metadata, index);
          try {
            await client.execute(indexSql);
            indexesCreated.add(index.getName());
            statements.add(indexSql);
          } on Object catch (error) {
            _logger.warn('Could not create index ${index.getName()} on $tableName: $error');
          }

        case SchemaChangeKind.dropIndex:
          if (!destructive) continue;
          final previous = change.getPreviousIndex()!;
          // The live snapshot carries index names but not their definitions, so
          // a same-named index is reported as changed. Keep it: only an index
          // that the metadata no longer declares is removed.
          if (metadata.getIndexes().any(
            (candidate) => candidate.getName().toLowerCase() == previous.getName().toLowerCase(),
          )) {
            continue;
          }
          final index = metadata.getIndexes()
                  .where((candidate) => candidate.getName() == previous.getName())
                  .firstOrNull ??
              EntityIndex(
                name: previous.getName(),
                columnList: previous.getColumnList(),
                unique: previous.isUnique(),
              );
          final dropSql = dialect.buildDropIndexQuery(metadata, index);
          await client.execute(dropSql);
          statements.add(dropSql);

        case SchemaChangeKind.dropColumn:
          if (!destructive) continue;
          final previous = change.getPreviousColumn()!;
          final column = _columnByName(metadata, previous.getName()) ??
              ColumnMetadata(
                name: previous.getName(),
                property: previous.getName(),
                fieldType: String,
              );
          final dropSql = dialect.buildDropColumnQuery(metadata, column);
          await client.execute(dropSql);
          statements.add(dropSql);

        case SchemaChangeKind.dropTable:
          if (!destructive) continue;
          final dropSql = dialect.buildDropTableQuery(metadata);
          await client.execute(dropSql);
          tablesDropped.add(tableName);
          statements.add(dropSql);
      }
    }
  }

  /// {@template jetleaf_auto_schema_synchronizer_alter_column}
  /// Alters one column to match the entity metadata.
  ///
  /// A changed type runs [SqlDialect.buildAlterColumnTypeQuery] and a changed
  /// nullability runs [SqlDialect.buildAlterColumnNullabilityQuery], but only
  /// when [SqlDialect.supportsAlterColumn] is `true`; otherwise the change is
  /// logged and skipped rather than silently claimed. SQLite, for example, does
  /// not support `ALTER COLUMN`.
  ///
  /// ### Parameters
  /// - [client], [dialect], [metadata]: execution resources.
  /// - [change]: the alteration carrying the live and expected column.
  /// - [columnsAdded], [statements]: accumulators; an altered column is reported
  ///   through [columnsAdded] as `<table>.<column>` because the result has no
  ///   separate alteration list.
  /// {@endtemplate}
  Future<void> _alterColumn(
    DatabaseClient client,
    SqlDialect dialect,
    EntityMetadata<dynamic> metadata,
    SchemaChange change, {
    required List<String> columnsAdded,
    required List<String> statements,
  }) async {
    final live = change.getPreviousColumn()!;
    final expected = change.getCurrentColumn()!;
    final column = _columnByName(metadata, expected.getName());
    if (column == null) return;

    final liveType = _normalizeType(live.getType());
    final expectedType = _normalizeType(expected.getType());
    final typeChanged = liveType.isNotEmpty && expectedType.isNotEmpty && liveType != expectedType;
    final nullableChanged = live.isNullable() != expected.isNullable();
    if (!typeChanged && !nullableChanged) return;

    if (!dialect.supportsAlterColumn()) {
      _logger.warn(
        'Column ${metadata.getTableName()}.${column.getName()} differs from its mapping '
        '(${typeChanged ? 'type ${live.getType()} -> ${expected.getType()}' : ''}'
        '${typeChanged && nullableChanged ? ', ' : ''}'
        '${nullableChanged ? 'nullability ${live.isNullable()} -> ${expected.isNullable()}' : ''}), '
        'but ${dialect.getName()} does not support ALTER COLUMN.',
      );
      return;
    }

    if (typeChanged) {
      final alterSql = dialect.buildAlterColumnTypeQuery(metadata, column, expected.getType());
      await client.execute(alterSql);
      columnsAdded.add('${metadata.getTableName()}.${column.getName()}');
      statements.add(alterSql);
    }

    if (nullableChanged) {
      final alterSql = dialect.buildAlterColumnNullabilityQuery(
        metadata,
        column,
        expected.isNullable(),
      );
      await client.execute(alterSql);
      columnsAdded.add('${metadata.getTableName()}.${column.getName()}');
      statements.add(alterSql);
    }
  }

  /// {@template jetleaf_auto_schema_synchronizer_validate_existing}
  /// Checks one entity table against the live schema without changing it.
  ///
  /// It reports a missing table, a missing column, a column whose type or
  /// nullability differs when the engine reported them, and a missing index.
  /// Extra live columns, indexes and tables are ignored, so a schema managed
  /// together with other applications still validates.
  ///
  /// ### Parameters
  /// - [client], [dialect], [metadata]: the connection, dialect and entity.
  ///
  /// ### Throws
  /// [MigrationException] naming the first mismatch.
  /// {@endtemplate}
  Future<void> _validateExisting(
    DatabaseClient client,
    SqlDialect dialect,
    EntityMetadata<dynamic> metadata,
  ) async {
    final tableName = metadata.getTableName();
    final inspected = await _inspectLiveColumns(client, dialect, metadata, rethrowOnError: true);
    if (inspected.isEmpty) {
      throw MigrationException('Schema validation failed: table "$tableName" does not exist');
    }

    final expected = _expectedColumns(metadata, dialect);
    final liveColumns = _liveColumnsFor(inspected, expected);
    final liveIndexes = await _inspectExistingIndexes(client, dialect, metadata);
    final diff = const DefaultSchemaDiffer().diff(
      SchemaSnapshot(tables: {
        tableName.toLowerCase(): SchemaTable(
          name: tableName,
          columns: liveColumns,
          indexes: {
            for (final name in liveIndexes) name: SchemaIndex(name: name, columnList: ''),
          },
        ),
      }),
      _expectedSnapshot(metadata, dialect),
    );

    for (final change in diff.getChanges()) {
      switch (change.getKind()) {
        case SchemaChangeKind.createTable:
          throw MigrationException('Schema validation failed: table "$tableName" does not exist');
        case SchemaChangeKind.addColumn:
          throw MigrationException(
            'Schema validation failed: column "${change.getCurrentColumn()!.getName()}" missing on table "$tableName"',
          );
        case SchemaChangeKind.alterColumn:
          final live = change.getPreviousColumn()!;
          final wanted = change.getCurrentColumn()!;
          final liveType = _normalizeType(live.getType());
          final wantedType = _normalizeType(wanted.getType());
          if (liveType.isNotEmpty && wantedType.isNotEmpty && liveType != wantedType) {
            throw MigrationException(
              'Schema validation failed: column "${wanted.getName()}" on table "$tableName" has type '
              '"${live.getType()}", expected "${wanted.getType()}"',
            );
          }
          if (live.isNullable() != wanted.isNullable()) {
            throw MigrationException(
              'Schema validation failed: column "${wanted.getName()}" on table "$tableName" is '
              '${live.isNullable() ? 'nullable' : 'NOT NULL'}, expected '
              '${wanted.isNullable() ? 'nullable' : 'NOT NULL'}',
            );
          }
        case SchemaChangeKind.addIndex:
          final name = change.getCurrentIndex()!.getName();
          if (!liveIndexes.contains(name.toLowerCase())) {
            throw MigrationException('Schema validation failed: index "$name" missing on table "$tableName"');
          }
        case SchemaChangeKind.dropIndex:
        case SchemaChangeKind.dropColumn:
        case SchemaChangeKind.dropTable:
          break;
      }
    }
  }

  /// {@template jetleaf_auto_schema_synchronizer_live_columns_for}
  /// Turns inspected live columns into snapshot columns for diffing.
  ///
  /// Name, type and nullability come from the engine when it reported them.
  /// Unknown values fall back to the expected column so an engine that only
  /// lists names does not produce false alterations. Uniqueness, primary-key
  /// membership and default values are not reported by the inspection
  /// queries, so they are taken from the expected column as well; the diff
  /// therefore detects missing tables/columns and reported type or
  /// nullability changes, but not a changed constraint.
  ///
  /// ### Parameters
  /// - [inspected]: rows returned by `_inspectLiveColumns`.
  /// - [expected]: the mapped columns, keyed by lowercase name.
  ///
  /// ### Returns
  /// Snapshot columns keyed by lowercase name.
  /// {@endtemplate}
  Map<String, SchemaColumn> _liveColumnsFor(
    Map<String, ({String? type, bool? nullable})> inspected,
    Map<String, SchemaColumn> expected,
  ) => {
    for (final entry in inspected.entries)
      entry.key: SchemaColumn(
        name: entry.key,
        type: entry.value.type ?? expected[entry.key]?.getType() ?? '',
        nullable: entry.value.nullable ?? expected[entry.key]?.isNullable() ?? true,
        unique: expected[entry.key]?.isUnique() ?? false,
        primaryKey: expected[entry.key]?.isPrimaryKey() ?? false,
      ),
  };

  /// {@template jetleaf_auto_schema_synchronizer_expected_snapshot}
  /// Builds the snapshot the entity metadata expects for its table.
  ///
  /// Columns include owning to-one foreign keys and the discriminator through
  /// [_relationshipColumns]; indexes come from [EntityMetadata.getIndexes].
  ///
  /// ### Parameters
  /// - [metadata]: the entity.
  /// - [dialect]: renders column types.
  ///
  /// ### Returns
  /// A one-table [SchemaSnapshot] keyed by lowercase table name.
  /// {@endtemplate}
  SchemaSnapshot _expectedSnapshot(EntityMetadata<dynamic> metadata, SqlDialect dialect) {
    final tableName = metadata.getTableName();
    return SchemaSnapshot(tables: {
      tableName.toLowerCase(): SchemaTable(
        name: tableName,
        columns: _expectedColumns(metadata, dialect),
        indexes: {
          for (final index in metadata.getIndexes())
            index.getName().toLowerCase(): SchemaIndex.fromMetadata(index),
        },
      ),
    });
  }

  /// {@template jetleaf_auto_schema_synchronizer_expected_columns}
  /// Returns the mapped columns of [metadata], keyed by lowercase name.
  ///
  /// The type is rendered by [SqlDialect.getTypeMapper]. A column whose Dart
  /// type the mapper cannot render keeps an empty type, which callers treat as
  /// "unknown" and skip when comparing.
  /// {@endtemplate}
  Map<String, SchemaColumn> _expectedColumns(EntityMetadata<dynamic> metadata, SqlDialect dialect) {
    final columns = <String, SchemaColumn>{};
    for (final column in [...metadata.getColumns(), ..._relationshipColumns(metadata)]) {
      String type;
      try {
        type = dialect.getTypeMapper().getColumnType(column);
      } on Object {
        type = '';
      }
      columns[column.getName().toLowerCase()] = SchemaColumn(
        name: column.getName(),
        type: type,
        nullable: column.isId() ? false : column.isNullable(),
        unique: column.isUnique(),
        primaryKey: column.isId(),
      );
    }
    return columns;
  }

  /// {@template jetleaf_auto_schema_synchronizer_column_by_name}
  /// Returns the mapped column named [name] (case-insensitive), including the
  /// synthetic relationship columns, or `null`.
  /// {@endtemplate}
  ColumnMetadata? _columnByName(EntityMetadata<dynamic> metadata, String name) {
    final direct = metadata.getColumnByName(name);
    if (direct != null) return direct;
    for (final column in _relationshipColumns(metadata)) {
      if (column.getName().toLowerCase() == name.toLowerCase()) return column;
    }
    return null;
  }

  /// {@template jetleaf_auto_schema_synchronizer_normalize_type}
  /// Reduces a rendered database type to a comparable base name.
  ///
  /// Parenthesized sizes are removed, surrounding whitespace is trimmed and
  /// case is folded. Common engine spellings are mapped to one name:
  /// `character varying`/`varchar`/`text` to `text`, `numeric`/`decimal` to
  /// `numeric`, `int`/`int4` to `integer`,
  /// `int8` to `bigint`, `int2` to `smallint`, `bool` to `boolean`,
  /// `timestamp without time zone`/`datetime` to `timestamp`, and
  /// `double precision`/`float8` to `double`.
  ///
  /// An empty result means the engine reported no usable type, and callers
  /// skip the comparison rather than reporting a false mismatch.
  /// {@endtemplate}
  String _normalizeType(String raw) {
    final base = raw
        .toLowerCase()
        .replaceAll(RegExp(r'\([^)]*\)'), '')
        .replaceAll('unsigned', '')
        .trim();
    return switch (base) {
      'character varying' || 'varying character' || 'varchar' || 'text' || 'clob' => 'text',
      'numeric' || 'decimal' => 'numeric',
      'int' || 'int4' || 'integer' || 'serial' => 'integer',
      'int8' || 'bigint' || 'bigserial' => 'bigint',
      'int2' || 'smallint' => 'smallint',
      'bool' || 'boolean' => 'boolean',
      'timestamp without time zone' || 'datetime' || 'timestamp' => 'timestamp',
      'timestamp with time zone' || 'timestamptz' => 'timestamptz',
      'double precision' || 'float8' => 'double',
      'real' || 'float4' => 'real',
      _ => base,
    };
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

  /// {@template jetleaf_auto_schema_synchronizer_inspect_live_columns}
  /// Inspects the live columns of [metadata]'s table.
  ///
  /// Runs [SqlDialect.buildInspectColumnsQuery] through [client] and reads the
  /// name, type and nullability each engine exposes: `column_name`/`name`,
  /// `data_type`/`type`/`column_type`, and `is_nullable` or `notnull`. A value
  /// the engine does not report is left `null` so the caller can skip comparing
  /// it instead of reporting a false mismatch.
  ///
  /// ### Parameters
  /// - [client]: the connection to query.
  /// - [dialect]: renders the introspection statement.
  /// - [metadata]: the table to inspect.
  /// - [rethrowOnError]: whether a failing inspection throws instead of
  ///   returning an empty map.
  ///
  /// ### Returns
  /// Columns keyed by lowercase name, valued by their reported type and
  /// nullability.
  ///
  /// ### Notes
  /// An empty map is returned both for a missing table and for a swallowed
  /// inspection failure; [DdlAutoMode.validate] treats either as "table does
  /// not exist" and [DdlAutoMode.update] attempts an idempotent create.
  /// {@endtemplate}
  Future<Map<String, ({String? type, bool? nullable})>> _inspectLiveColumns(
    DatabaseClient client,
    SqlDialect dialect,
    EntityMetadata<dynamic> metadata, {
    bool rethrowOnError = false,
  }) async {
    try {
      final result = await client.query(dialect.buildInspectColumnsQuery(metadata));
      final columns = <String, ({String? type, bool? nullable})>{};
      for (final row in result.getRows()) {
        final name = row['column_name'] ?? row['COLUMN_NAME'] ?? row['name'] ?? row['NAME'];
        if (name == null) continue;

        final rawType = row['data_type'] ?? row['DATA_TYPE'] ??
            row['column_type'] ?? row['COLUMN_TYPE'] ??
            row['type'] ?? row['TYPE'];
        final type = rawType?.toString();

        bool? nullable;
        final rawNullable = row['is_nullable'] ?? row['IS_NULLABLE'] ?? row['nullable'] ?? row['NULLABLE'];
        if (rawNullable is bool) {
          nullable = rawNullable;
        } else if (rawNullable is num) {
          nullable = rawNullable != 0;
        } else if (rawNullable != null) {
          final text = rawNullable.toString().trim().toLowerCase();
          if (text == 'yes' || text == 'true' || text == '1') nullable = true;
          if (text == 'no' || text == 'false' || text == '0') nullable = false;
        }

        final rawNotNull = row['notnull'] ?? row['NOTNULL'];
        if (nullable == null && rawNotNull != null) {
          if (rawNotNull is num) nullable = rawNotNull == 0;
          if (rawNotNull is bool) nullable = !rawNotNull;
        }

        // SQLite reports `notnull = 0` for `INTEGER PRIMARY KEY`, which is the
        // rowid alias and cannot actually hold null. A primary-key flag wins
        // over the reported nullability.
        final rawPrimaryKey = row['pk'] ?? row['PK'];
        if ((rawPrimaryKey is num && rawPrimaryKey != 0) ||
            (rawPrimaryKey is bool && rawPrimaryKey)) {
          nullable = false;
        }

        columns[name.toString().toLowerCase()] = (type: type, nullable: nullable);
      }
      return columns;
    } on Object catch (error) {
      if (rethrowOnError) {
        throw MigrationException('Could not inspect table "${metadata.getTableName()}": $error', error);
      }
      return const {};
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