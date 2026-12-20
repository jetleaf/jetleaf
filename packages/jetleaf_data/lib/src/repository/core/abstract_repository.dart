part of 'simple_jetleaf_repository.dart';

/// Owns the repository state, the accessors and the low-level execution that
/// every layer below uses.
///
/// It is the base of [SimpleJetleafRepository] and holds the four things every
/// operation needs - entity metadata, a client, a dialect and converters - plus
/// the row mapper that turns result rows into entities and the optional
/// auditing provider. Subclasses add CRUD, paging and query behavior on top of
/// the protected execution helpers here.
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type. |
/// | `ID` | The identifier type. |
///
/// ### Responsibilities
/// - Expose the configured infrastructure through accessors.
/// - Choose the active client: the transaction-bound connection or the
///   fallback client.
/// - Execute a [QueryCriteria] and map the result to entities.
/// - Count matching rows or documents.
abstract class AbstractRepository<T, ID> extends JetleafRepository<T, ID> {
  /// The mapped description of the entity.
  ///
  /// It carries the table name, columns and their property mapping,
  /// id/version/auditing columns, relationships and indexes.
  final EntityMetadata<T> _metadata;

  /// The client used when no transaction-bound connection is active.
  final DatabaseClient _client;

  /// The dialect that renders criteria and DDL.
  final DatabaseDialect _dialect;

  /// The converters used for attribute/column translation.
  final TypeConverterRegistry _converters;

  /// Maps result rows to entity instances.
  final EntityRowMapper<T> _rowMapper;

  /// The optional source of the current user for auditing fields.
  AuditorAware<dynamic>? _auditorAware;

  /// Creates a repository over the given infrastructure.
  ///
  /// ### Parameters
  /// - [metadata]: the entity mapping.
  /// - [client]: the fallback client.
  /// - [dialect]: the rendering dialect.
  /// - [converters]: the converter registry; defaults to the shared instance.
  /// - [auditorAware]: the optional auditing provider.
  ///
  /// The row mapper is created from [metadata] and the same converter
  /// registry.
  AbstractRepository(
    EntityMetadata<T> metadata,
    DatabaseClient client,
    DatabaseDialect dialect, {
    TypeConverterRegistry? converters,
    AuditorAware<dynamic>? auditorAware,
  })  : _metadata = metadata,
        _client = client,
        _dialect = dialect,
        _converters = converters ?? DefaultTypeConverterRegistry.getSharedInstance(),
        _auditorAware = auditorAware,
        _rowMapper = EntityRowMapper<T>(
          metadata,
          converters ?? DefaultTypeConverterRegistry.getSharedInstance(),
        );

  /// Returns the [EntityMetadata] managed by this repository.
  ///
  /// Metadata is the mapped description of the entity: table name, columns and
  /// their property mapping, id/version/auditing columns, relationships and
  /// indexes. The dialect renders statements from it and the row mapper uses
  /// it to rebuild entities.
  EntityMetadata<T> getMetadata() => _metadata;

  /// Returns the fallback [DatabaseClient] used when no ambient transaction is
  /// bound.
  ///
  /// A client is the execution boundary below the dialect: it runs queries and
  /// statements, controls transactions and performs document operations. Use
  /// [getActiveClient] when you want the client an operation should actually
  /// use.
  DatabaseClient getClient() => _client;

  /// Returns the [DatabaseDialect] producing SQL or document queries.
  ///
  /// The dialect escapes identifiers, renders a [QueryCriteria] into a
  /// `RenderedQuery`, builds DDL and supplies the type mapper. Its concrete
  /// type decides whether execution is relational or document-based.
  DatabaseDialect getDialect() => _dialect;

  /// Returns the [TypeConverterRegistry] used for attribute/column conversion.
  ///
  /// It translates Dart field values to the representation a column expects
  /// and back, and is shared with the row mapper.
  TypeConverterRegistry getConverters() => _converters;

  /// Returns the optional [AuditorAware] provider for `@CreatedBy` /
  /// `@LastModifiedBy`.
  ///
  /// When present, saves ask it for the current user and stamp the auditing
  /// columns. It is `null` when auditing is not configured.
  AuditorAware<dynamic>? getAuditorAware() => _auditorAware;

  /// Configures the [AuditorAware] provider for `@CreatedBy` /
  /// `@LastModifiedBy`.
  ///
  /// Pass `null` to disable auditing-provider lookups. It affects subsequent
  /// saves only.
  void setAuditorAware(AuditorAware<dynamic>? auditorAware) {
    _auditorAware = auditorAware;
  }

  /// Returns the active [DatabaseClient].
  ///
  /// Inside a transaction, [ZoneTransactionHolder] exposes the
  /// [PooledConnection] bound to the current zone, so every statement joins
  /// the same transaction. Outside one, this is the fallback client from
  /// [getClient].
  DatabaseClient getActiveClient() => ZoneTransactionHolder.getCurrent()?.getResourceOrNull()?.getClient() ?? _client;

  /// Returns the Dart type of the entity's identifier column.
  ///
  /// It is used when converting identifier values for statements and filters.
  /// When the entity declares no `@Id` column it falls back to [String].
  Type getIdColumnFieldType() => _metadata.getIdColumn()?.getFieldType() ?? String;

  /// Executes [criteria] and maps the result rows to entities.
  ///
  /// For a document dialect it builds the filter and optional sort documents,
  /// calls `findDocuments` with the criteria limit and skip, and maps each
  /// document through [_fromDocument] and [_rowMapper]. For SQL it renders the
  /// criteria with the dialect, runs the statement with its parameters, and
  /// maps each row.
  ///
  /// Operations use [getActiveClient], so they join the current transaction
  /// when one is bound.
  ///
  /// ### Returns
  /// The mapped entities, in result order.
  Future<List<T>> _fetchRows(QueryCriteria criteria) async {
    if (_dialect is DocumentDialect) {
      final sort = criteria.getSort().isSorted()
        ? _dialect.buildSortDocument(criteria.getSort(), _metadata)
        : null;
      final documents = await getActiveClient().findDocuments(
        _metadata.getTableName(),
        _dialect.buildFilterDocument(criteria),
        sort: sort,
        limit: criteria.getLimit(),
        skip: criteria.getOffset(),
      );

      return [
        for (final document in documents) ...[
          _rowMapper.mapRow(_fromDocument(document))
        ],
      ];
    }

    final rendered = (_dialect as SqlDialect).renderQuery(criteria);
    final result = await getActiveClient().query(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );

    return [
      for (final row in result.getRows()) ...[
        _rowMapper.mapRow(row)
      ],
    ];
  }

  /// Counts the rows or documents matching [criteria].
  ///
  /// For a document dialect it calls `countDocuments` with the built filter.
  /// For SQL it executes the rendered statement and reads the first numeric
  /// value of the first row.
  ///
  /// ### Returns
  /// The count, or `0` when the statement returns no rows.
  ///
  /// ### Notes
  /// The SQL path assumes the statement projects a single numeric column - use
  /// the count criteria ([QueryCriteria.count]), not a select.
  Future<int> countByCriteria(QueryCriteria criteria) async {
    if (_dialect is DocumentDialect) {
      final filter = _dialect.buildFilterDocument(criteria);
      return getActiveClient().countDocuments(_metadata.getTableName(), filter);
    }

    final rendered = (_dialect as SqlDialect).renderQuery(criteria);
    final result = await getActiveClient().query(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );
    if (result.getRows().isEmpty) {
      return 0;
    }

    final firstRow = result.getRows().first;
    final value = firstRow.values.first;
    return (value as num?)?.toInt() ?? 0;
  }

  /// Returns a shallow copy of a document map.
  ///
  /// The copy lets the row mapper normalize keys without mutating the map owned
  /// by the driver.
  Map<String, Object?> _fromDocument(Map<String, Object?> document) => Map<String, Object?>.from(document);
}
