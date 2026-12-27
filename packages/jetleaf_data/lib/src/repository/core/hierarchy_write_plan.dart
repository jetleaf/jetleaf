import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta.dart';

import '../../annotation/inheritance.dart';
import '../../mapping/column_metadata.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';

/// {@template jetleaf_hierarchy_write_table}
/// One physical table of an inheritance hierarchy write.
///
/// A hierarchy entity may span several tables: a joined hierarchy stores each
/// class in its own table, linked by the shared identifier, and a
/// table-per-class hierarchy repeats the complete column set in every concrete
/// table. This descriptor records what one table owns so the repository can
/// render one statement per table without knowing any SQL.
///
/// Ownership is resolved once, from the metadata of the hierarchy:
/// - the shallowest class that declares a column owns it, so an inherited
///   column is written once, in the table where it physically lives;
/// - the identifier is shared: every table of a joined hierarchy writes it,
///   even when only the root declares it;
/// - the optimistic-lock version column is owned by the one table that
///   declares it, so only that table's statement carries the version
///   predicate;
/// - the discriminator is owned only by a single-table hierarchy, the only
///   shape whose schema stores it.
///
/// ### See Also
/// - [HierarchyWritePlan]
/// - [ColumnMetadata]
/// {@endtemplate}
@internal
final class HierarchyWriteTable {
  /// {@template jetleaf_hierarchy_write_table_metadata_field}
  /// The entity metadata whose table this is.
  ///
  /// For a joined hierarchy it is the class that declares the table; for a
  /// table-per-class hierarchy it is the complete concrete class. Column
  /// properties read from an entity resolve through it.
  /// {@endtemplate}
  final EntityMetadata<dynamic> _metadata;

  /// {@template jetleaf_hierarchy_write_table_insert_columns_field}
  /// Columns written by an `INSERT` into this table, in bind order.
  /// {@endtemplate}
  final List<ColumnMetadata> _insertColumns;

  /// {@template jetleaf_hierarchy_write_table_update_columns_field}
  /// Columns assigned by an `UPDATE` of this table, in bind order.
  /// {@endtemplate}
  final List<ColumnMetadata> _updateColumns;

  /// {@template jetleaf_hierarchy_write_table_relationship_columns_field}
  /// Names of the insert/update columns that are association foreign keys.
  ///
  /// Their value is the identifier of the associated entity, not a scalar
  /// field value, so the writer resolves them through the relationship.
  /// {@endtemplate}
  final Set<String> _relationshipColumns;

  /// {@template jetleaf_hierarchy_write_table_id_column_field}
  /// The identifier column of this table, or `null` for metadata without one.
  /// {@endtemplate}
  final ColumnMetadata? _idColumn;

  /// {@template jetleaf_hierarchy_write_table_owns_version_field}
  /// Whether this table physically stores the optimistic-lock version column.
  /// {@endtemplate}
  final bool _ownsVersion;

  /// {@template jetleaf_hierarchy_write_table_owns_discriminator_field}
  /// Whether this table physically stores the discriminator column.
  /// {@endtemplate}
  final bool _ownsDiscriminator;

  /// {@template jetleaf_hierarchy_write_table_owns_soft_delete_field}
  /// Whether this table physically stores the soft-delete column.
  /// {@endtemplate}
  final bool _ownsSoftDelete;

  /// {@macro jetleaf_hierarchy_write_table}
  const HierarchyWriteTable._({
    required EntityMetadata<dynamic> metadata,
    required List<ColumnMetadata> insertColumns,
    required List<ColumnMetadata> updateColumns,
    required Set<String> relationshipColumns,
    required ColumnMetadata? idColumn,
    required bool ownsVersion,
    required bool ownsDiscriminator,
    required bool ownsSoftDelete,
  }) : _metadata = metadata,
       _insertColumns = insertColumns,
       _updateColumns = updateColumns,
       _relationshipColumns = relationshipColumns,
       _idColumn = idColumn,
       _ownsVersion = ownsVersion,
       _ownsDiscriminator = ownsDiscriminator,
       _ownsSoftDelete = ownsSoftDelete;

  /// {@template jetleaf_hierarchy_write_table_get_metadata}
  /// Returns the metadata of the class that declares this table.
  /// {@endtemplate}
  EntityMetadata<dynamic> getMetadata() => _metadata;

  /// {@template jetleaf_hierarchy_write_table_get_table_name}
  /// Returns the unqualified physical table name.
  /// {@endtemplate}
  String getTableName() => _metadata.getTableName();

  /// {@template jetleaf_hierarchy_write_table_get_insert_columns}
  /// Returns the columns of this table's `INSERT`, in bind order.
  ///
  /// It includes the columns this table owns, the shared identifier when the
  /// table does not declare it, any owned association foreign key and, for a
  /// single-table hierarchy, the discriminator.
  /// {@endtemplate}
  List<ColumnMetadata> getInsertColumns() => _insertColumns;

  /// {@template jetleaf_hierarchy_write_table_get_update_columns}
  /// Returns the columns assigned by this table's `UPDATE`, in bind order.
  ///
  /// The identifier is never included. The version column is included only
  /// when this table owns it, and association foreign keys follow the mapped
  /// columns.
  /// {@endtemplate}
  List<ColumnMetadata> getUpdateColumns() => _updateColumns;

  /// {@template jetleaf_hierarchy_write_table_get_where_columns}
  /// Returns the predicate columns for a by-id statement on this table.
  ///
  /// The shared identifier always comes first; the version column is appended
  /// only when this table owns it, preserving optimistic locking without
  /// predicating a table that has no such column.
  /// {@endtemplate}
  List<ColumnMetadata> getWhereColumns() => [
    if (_idColumn != null) _idColumn,
    if (_ownsVersion && _metadata.getVersionColumn() != null)
      _metadata.getVersionColumn()!,
  ];

  /// {@template jetleaf_hierarchy_write_table_get_id_column}
  /// Returns the identifier column of this table, or `null`.
  /// {@endtemplate}
  ColumnMetadata? getIdColumn() => _idColumn;

  /// {@template jetleaf_hierarchy_write_table_owns_version}
  /// Whether this table stores the optimistic-lock version column.
  /// {@endtemplate}
  bool ownsVersion() => _ownsVersion;

  /// {@template jetleaf_hierarchy_write_table_owns_discriminator}
  /// Whether this table stores the discriminator column.
  /// {@endtemplate}
  bool ownsDiscriminator() => _ownsDiscriminator;

  /// {@template jetleaf_hierarchy_write_table_owns_soft_delete}
  /// Whether this table stores the soft-delete column.
  /// {@endtemplate}
  bool ownsSoftDelete() => _ownsSoftDelete;

  /// {@template jetleaf_hierarchy_write_table_is_relationship_column}
  /// Whether [column] is an association foreign key rather than a scalar
  /// mapped column.
  /// {@endtemplate}
  bool isRelationshipColumn(ColumnMetadata column) =>
      _relationshipColumns.contains(column.getName());
}

/// {@template jetleaf_hierarchy_write_plan}
/// The table layout for writing one entity of an inheritance hierarchy.
///
/// It is the write-side counterpart of the read planning in the SQL dialect:
/// where a read joins or unions the hierarchy tables, a write has to decide
/// which table receives which column. The plan is engine-neutral - it only
/// names tables and columns - so the repository can stay free of any SQL type.
///
/// ### Strategy shapes
/// | Strategy | Insert | Update | Delete |
/// | --- | --- | --- | --- |
/// | [InheritanceType.joined] | one row per table, root to leaf | each owning table | leaf to root |
/// | [InheritanceType.tablePerClass] | the concrete table only | the concrete table | the concrete table, or every member table for a root |
/// | [InheritanceType.singleTable] | the shared table | the shared table | the shared table |
///
/// ### Contract and invariants
/// - [getTables] is ordered root first and contains one entry per physical
///   table.
/// - [getInsertTables], [getUpdateTables] and [getDeleteTables] are subsequences
///   chosen for the operation, already ordered for execution.
/// - A plan is only built for a mapped hierarchy; a flat entity keeps the
///   single-table code path.
///
/// ### See Also
/// - [HierarchyWriteTable]
/// - [EntityMetadata]
/// - [EntityMetadataRegistry]
/// {@endtemplate}
@internal
final class HierarchyWritePlan {
  /// The inheritance strategy this plan was built for.
  final InheritanceType _strategy;

  /// Every physical table, root first.
  final List<HierarchyWriteTable> _tables;

  /// Tables written by an insert, in execution order.
  final List<HierarchyWriteTable> _insertTables;

  /// Tables written by an update, in execution order.
  final List<HierarchyWriteTable> _updateTables;

  /// Tables removed by a delete, in execution order.
  final List<HierarchyWriteTable> _deleteTables;

  /// The shared identifier column, or `null`.
  final ColumnMetadata? _idColumn;

  /// The physical discriminator column, or `null`.
  final String? _discriminatorColumn;

  /// The discriminator value of the written entity, or `null`.
  final String? _discriminatorValue;

  /// Tables that physically store the discriminator, usually none or one.
  final List<HierarchyWriteTable> _discriminatorTables;

  /// Tables that physically store the soft-delete column.
  final List<HierarchyWriteTable> _softDeleteTables;

  /// Whether [metadata] is the hierarchy root.
  final bool _isRoot;

  /// Whether this is a joined hierarchy.
  final bool _isJoined;

  const HierarchyWritePlan._({
    required InheritanceType strategy,
    required List<HierarchyWriteTable> tables,
    required List<HierarchyWriteTable> insertTables,
    required List<HierarchyWriteTable> updateTables,
    required List<HierarchyWriteTable> deleteTables,
    required ColumnMetadata? idColumn,
    required String? discriminatorColumn,
    required String? discriminatorValue,
    required List<HierarchyWriteTable> discriminatorTables,
    required List<HierarchyWriteTable> softDeleteTables,
    required bool isRoot,
    required bool isJoined,
  }) : _strategy = strategy,
       _tables = tables,
       _insertTables = insertTables,
       _updateTables = updateTables,
       _deleteTables = deleteTables,
       _idColumn = idColumn,
       _discriminatorColumn = discriminatorColumn,
       _discriminatorValue = discriminatorValue,
       _discriminatorTables = discriminatorTables,
       _softDeleteTables = softDeleteTables,
       _isRoot = isRoot,
       _isJoined = isJoined;

  /// {@template jetleaf_hierarchy_write_plan_build}
  /// Builds the write plan for [metadata].
  ///
  /// The hierarchy is resolved from [registry] and runtime reflection, starting
  /// at [EntityMetadata.getRootEntityType] and including every materialized
  /// subclass. [hierarchy] overrides that resolution, which tests and dialects
  /// use when reflection is not available; it must be ordered root first.
  ///
  /// ### Parameters
  /// - [metadata]: the entity to write, root or subclass.
  /// - [registry]: resolves metadata for each class of the hierarchy.
  /// - [hierarchy]: an explicit root-first hierarchy, or `null`.
  ///
  /// ### Returns
  /// A plan covering every physical table of the hierarchy.
  ///
  /// ### Behavior
  /// Resolution is best-effort: a subclass that cannot be reflected or
  /// registered is skipped rather than failing the write.
  /// {@endtemplate}
  static HierarchyWritePlan build(
    EntityMetadata<dynamic> metadata,
    EntityMetadataRegistry registry, {
    List<EntityMetadata<dynamic>>? hierarchy,
  }) {
    final strategy = metadata.getInheritanceStrategy() ?? InheritanceType.singleTable;
    final resolved = hierarchy ?? resolveHierarchy(metadata, registry);
    final ordered = _uniqueTables(resolved);
    final isRoot = metadata.getRootEntityType() == null;

    if (strategy == InheritanceType.singleTable) {
      final table = _singleTable(metadata);
      return HierarchyWritePlan._(
        strategy: strategy,
        tables: [table],
        insertTables: [table],
        updateTables: [table],
        deleteTables: [table],
        idColumn: table.getIdColumn(),
        discriminatorColumn: metadata.getDiscriminatorColumn(),
        discriminatorValue: metadata.getDiscriminatorValue(),
        discriminatorTables: table.ownsDiscriminator() ? [table] : const [],
        softDeleteTables: metadata.isSoftDeleteEnabled() ? [table] : const [],
        isRoot: isRoot,
        isJoined: false,
      );
    }

    final claims = <String, EntityMetadata<dynamic>>{};
    final tables = <HierarchyWriteTable>[];
    for (final source in ordered) {
      tables.add(_buildTable(source, ordered, claims, strategy));
    }

    final idColumn = metadata.getIdColumn() ?? tables.first.getIdColumn();
    final discriminatorColumn = metadata.getDiscriminatorColumn();
    final discriminatorValue = metadata.getDiscriminatorValue();

    final List<HierarchyWriteTable> insertTables;
    final List<HierarchyWriteTable> updateTables;
    final List<HierarchyWriteTable> deleteTables;

    if (strategy == InheritanceType.tablePerClass) {
      final own = _tableFor(tables, metadata) ?? tables.first;
      insertTables = [own];
      updateTables = [own];
      deleteTables = isRoot ? tables.reversed.toList(growable: false) : [own];
    } else {
      final chain = tables
          .where((table) => _isAncestorOrSelf(table.getMetadata(), metadata))
          .toList(growable: false);
      insertTables = chain.isEmpty ? tables : chain;
      updateTables = insertTables;
      deleteTables = tables.reversed.toList(growable: false);
    }

    final softDeleteTables = metadata.isSoftDeleteEnabled()
        ? [
            for (final table in deleteTables)
              if (table.ownsSoftDelete()) table,
          ]
        : const <HierarchyWriteTable>[];

    return HierarchyWritePlan._(
      strategy: strategy,
      tables: tables,
      insertTables: insertTables,
      updateTables: updateTables,
      deleteTables: deleteTables,
      idColumn: idColumn,
      discriminatorColumn: discriminatorColumn,
      discriminatorValue: discriminatorValue,
      discriminatorTables: const [],
      softDeleteTables: softDeleteTables,
      isRoot: isRoot,
      isJoined: strategy == InheritanceType.joined,
    );
  }

  /// {@template jetleaf_hierarchy_write_plan_get_strategy}
  /// Returns the inheritance strategy this plan describes.
  /// {@endtemplate}
  InheritanceType getStrategy() => _strategy;

  /// {@template jetleaf_hierarchy_write_plan_get_tables}
  /// Returns every physical table, root first.
  /// {@endtemplate}
  List<HierarchyWriteTable> getTables() => _tables;

  /// {@template jetleaf_hierarchy_write_plan_get_insert_tables}
  /// Returns the tables an insert writes, in execution order (root to leaf for
  /// a joined hierarchy, the concrete table otherwise).
  /// {@endtemplate}
  List<HierarchyWriteTable> getInsertTables() => _insertTables;

  /// {@template jetleaf_hierarchy_write_plan_get_update_tables}
  /// Returns the tables an update touches, in execution order.
  /// {@endtemplate}
  List<HierarchyWriteTable> getUpdateTables() => _updateTables;

  /// {@template jetleaf_hierarchy_write_plan_get_delete_tables}
  /// Returns the tables a delete touches, in execution order (deepest first).
  ///
  /// A table-per-class root fans out to every member table; a concrete class
  /// only removes its own.
  /// {@endtemplate}
  List<HierarchyWriteTable> getDeleteTables() => _deleteTables;

  /// {@template jetleaf_hierarchy_write_plan_get_id_column}
  /// Returns the shared identifier column, or `null`.
  /// {@endtemplate}
  ColumnMetadata? getIdColumn() => _idColumn;

  /// {@template jetleaf_hierarchy_write_plan_get_discriminator_column}
  /// Returns the physical discriminator column, or `null`.
  /// {@endtemplate}
  String? getDiscriminatorColumn() => _discriminatorColumn;

  /// {@template jetleaf_hierarchy_write_plan_get_discriminator_value}
  /// Returns the discriminator value of the written entity, or `null`.
  /// {@endtemplate}
  String? getDiscriminatorValue() => _discriminatorValue;

  /// {@template jetleaf_hierarchy_write_plan_get_discriminator_tables}
  /// Returns the tables that physically store the discriminator.
  /// {@endtemplate}
  List<HierarchyWriteTable> getDiscriminatorTables() => _discriminatorTables;

  /// {@template jetleaf_hierarchy_write_plan_get_soft_delete_tables}
  /// Returns the tables that store the soft-delete column for this write.
  ///
  /// A joined hierarchy usually has one (the root); a table-per-class fan-out
  /// has one per member table, because each is complete.
  /// {@endtemplate}
  List<HierarchyWriteTable> getSoftDeleteTables() => _softDeleteTables;

  /// {@template jetleaf_hierarchy_write_plan_is_root}
  /// Whether the written entity is the hierarchy root.
  /// {@endtemplate}
  bool isRoot() => _isRoot;

  /// {@template jetleaf_hierarchy_write_plan_is_joined}
  /// Whether the hierarchy uses joined storage.
  /// {@endtemplate}
  bool isJoined() => _isJoined;

  /// {@template jetleaf_hierarchy_write_plan_is_multi_table}
  /// Whether the write spans more than one table for an insert or update.
  ///
  /// A joined subclass is multi-table; a table-per-class write is always one
  /// table even though its delete may fan out.
  /// {@endtemplate}
  bool isMultiTable() => _insertTables.length > 1;

  /// {@template jetleaf_hierarchy_write_plan_owns_discriminator}
  /// Whether [table] stores the discriminator.
  /// {@endtemplate}
  bool ownsDiscriminator(HierarchyWriteTable table) =>
      _discriminatorTables.any((candidate) => identical(candidate, table));

  /// {@template jetleaf_hierarchy_write_plan_build_table}
  /// Builds one table descriptor, claiming columns during the walk.
  ///
  /// For a joined hierarchy a column is owned by the first table that declares
  /// it. For table-per-class every table is complete and owns everything it
  /// declares, so the claim map is not consulted.
  /// {@endtemplate}
  static HierarchyWriteTable _buildTable(
    EntityMetadata<dynamic> source,
    List<EntityMetadata<dynamic>> ordered,
    Map<String, EntityMetadata<dynamic>> claims,
    InheritanceType strategy,
  ) {
    final complete = strategy == InheritanceType.tablePerClass;

    final insertColumns = <ColumnMetadata>[];
    final updateColumns = <ColumnMetadata>[];
    final relationshipColumns = <String>{};

    for (final column in source.getInsertColumns()) {
      if (!complete && !_claim(claims, column, source)) continue;
      insertColumns.add(column);
    }

    for (final column in source.getUpdateColumns()) {
      if (!complete && !_claim(claims, column, source)) continue;
      updateColumns.add(column);
    }

    for (final relationship in source.getRelationshipColumns()) {
      final target = _targetMetadata(ordered, relationship.getTargetEntity());
      final targetId = target?.getIdColumn();
      if (targetId == null) continue;

      final name = relationship.resolveName(targetId.getName());
      if (source.getColumnByName(name) != null) continue;
      final existing = claims[name.toLowerCase()];
      if (existing != null && !identical(existing, source)) continue;
      claims[name.toLowerCase()] = source;

      final column = ColumnMetadata(
        name: name,
        property: relationship.getProperty(),
        fieldType: targetId.getFieldType(),
      );
      insertColumns.add(column);
      updateColumns.add(column);
      relationshipColumns.add(name);
    }

    final idColumn = source.getIdColumn();
    if (strategy == InheritanceType.joined &&
        idColumn != null &&
        !insertColumns.any((column) => column.getName() == idColumn.getName())) {
      final generator = ordered.firstWhere(
        (candidate) => candidate.getColumns().any(
          (column) => column.getName() == idColumn.getName(),
        ),
        orElse: () => ordered.first,
      );
      final generatesId = idColumn.isDatabaseGenerated() &&
          source.getEntityType() == generator.getEntityType();
      if (!generatesId) insertColumns.add(idColumn);
    }

    final version = source.getVersionColumn();
    final ownsVersion = version != null &&
        (complete || claims[version.getName().toLowerCase()] == source);

    final softDelete = source.getSoftDeleteColumn();
    final ownsSoftDelete = softDelete != null &&
        (complete || claims[softDelete.getName().toLowerCase()] == source);

    return HierarchyWriteTable._(
      metadata: source,
      insertColumns: insertColumns,
      updateColumns: updateColumns,
      relationshipColumns: relationshipColumns,
      idColumn: idColumn,
      ownsVersion: ownsVersion,
      ownsDiscriminator: false,
      ownsSoftDelete: ownsSoftDelete,
    );
  }

  /// Builds the descriptor for a single-table hierarchy.
  static HierarchyWriteTable _singleTable(EntityMetadata<dynamic> metadata) {
    final insertColumns = [...metadata.getInsertColumns()];
    final updateColumns = [...metadata.getUpdateColumns()];
    final relationshipColumns = <String>{};

    final discriminator = metadata.getDiscriminatorColumn();
    if (discriminator != null &&
        metadata.getDiscriminatorValue() != null &&
        metadata.getColumnByName(discriminator) == null &&
        !insertColumns.any((column) => column.getName() == discriminator)) {
      insertColumns.add(
        ColumnMetadata(name: discriminator, property: discriminator, fieldType: String),
      );
    }

    for (final relationship in metadata.getRelationshipColumns()) {
      final target = _targetMetadata([metadata], relationship.getTargetEntity());
      final targetId = target?.getIdColumn();
      if (targetId == null) continue;
      final name = relationship.resolveName(targetId.getName());
      if (metadata.getColumnByName(name) != null) continue;

      final column = ColumnMetadata(
        name: name,
        property: relationship.getProperty(),
        fieldType: targetId.getFieldType(),
      );
      insertColumns.add(column);
      updateColumns.add(column);
      relationshipColumns.add(name);
    }

    return HierarchyWriteTable._(
      metadata: metadata,
      insertColumns: insertColumns,
      updateColumns: updateColumns,
      relationshipColumns: relationshipColumns,
      idColumn: metadata.getIdColumn(),
      ownsVersion: metadata.getVersionColumn() != null,
      ownsDiscriminator: discriminator != null && metadata.getDiscriminatorValue() != null,
      ownsSoftDelete: metadata.isSoftDeleteEnabled(),
    );
  }

  /// Claims [column] for [source] when no shallower table did.
  static bool _claim(
    Map<String, EntityMetadata<dynamic>> claims,
    ColumnMetadata column,
    EntityMetadata<dynamic> source,
  ) {
    final key = column.getName().toLowerCase();
    final existing = claims[key];
    if (existing != null) return identical(existing, source);
    claims[key] = source;
    return true;
  }

  /// Resolves the metadata for [type] from the ordered hierarchy.
  static EntityMetadata<dynamic>? _targetMetadata(
    List<EntityMetadata<dynamic>> ordered,
    Type type,
  ) {
    for (final candidate in ordered) {
      if (candidate.getEntityType() == type) return candidate;
    }
    return null;
  }

  /// Returns [metadata]'s table from [tables], or `null`.
  static HierarchyWriteTable? _tableFor(
    List<HierarchyWriteTable> tables,
    EntityMetadata<dynamic> metadata,
  ) {
    for (final table in tables) {
      if (table.getMetadata().getEntityType() == metadata.getEntityType()) return table;
    }
    return null;
  }

  /// Removes repeated tables, keeping the first (shallowest) metadata.
  static List<EntityMetadata<dynamic>> _uniqueTables(List<EntityMetadata<dynamic>> hierarchy) {
    final seen = <String>{};
    final result = <EntityMetadata<dynamic>>[];
    for (final metadata in hierarchy) {
      if (seen.add(metadata.getTableName().toLowerCase())) result.add(metadata);
    }
    return result;
  }

  /// Whether [candidate] is [descendant] or one of its ancestors.
  ///
  /// A subclass metadata repeats the inherited columns, so an ancestor's
  /// columns are a subset of the descendant's. Distinct tables are required so
  /// two views of one table are never chained.
  static bool _isAncestorOrSelf(
    EntityMetadata<dynamic> candidate,
    EntityMetadata<dynamic> descendant,
  ) {
    if (candidate.getEntityType() == descendant.getEntityType()) return true;
    if (candidate.getTableName() == descendant.getTableName()) return true;

    final columns = {
      for (final column in descendant.getColumns()) column.getName().toLowerCase(),
    };
    return candidate.getColumns().every(
      (column) => columns.contains(column.getName().toLowerCase()),
    );
  }

  /// Resolves every materialized metadata of [metadata]'s hierarchy.
  ///
  /// The root comes from [EntityMetadata.getRootEntityType], falling back to
  /// the entity itself. Runtime subclasses are reflected and looked up in
  /// [registry], then ordered root first by superclass depth.
  static List<EntityMetadata<dynamic>> resolveHierarchy(
    EntityMetadata<dynamic> metadata,
    EntityMetadataRegistry registry,
  ) {
    final rootType = metadata.getRootEntityType() ?? metadata.getEntityType();

    try {
      final root = Class.forType<dynamic>(rootType);
      final result = <EntityMetadata<dynamic>>[];
      final seen = <Type>{};

      for (final cls in [root, ...root.getSubClasses()]) {
        try {
          final candidate = registry.getForType(cls.getType());
          if (seen.add(candidate.getEntityType())) result.add(candidate);
        } on Object {
          // An unmaterialized subclass cannot contribute a table.
        }
      }

      if (!seen.contains(metadata.getEntityType())) result.add(metadata);

      final depths = <Type, int>{
        for (final entry in result) entry.getEntityType(): _hierarchyDepth(entry.getEntityType()),
      };
      result.sort((a, b) => (depths[a.getEntityType()] ?? 0).compareTo(depths[b.getEntityType()] ?? 0));
      return result;
    } on Object {
      return [metadata];
    }
  }

  /// Counts the superclasses between [type] and `Object`.
  static int _hierarchyDepth(Type type) {
    var depth = 0;
    try {
      Class? current = Class.forType<dynamic>(type);
      while (current != null && current.getSimpleName() != 'Object') {
        current = current.getSuperClass();
        if (current != null) depth++;
      }
    } on Object {
      return 0;
    }
    return depth;
  }
}
