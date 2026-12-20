part of 'simple_jetleaf_repository.dart';

/// Entity reads, writes and deletes.
///
/// It adds the persistence operations on top of [AbstractRepository]:
/// identifier and version access, insert/update with auditing, generated-id
/// hydration, and the delete paths. The concrete work is dialect-aware:
/// relational statements go through [SqlDialect], while document operations go
/// through [DocumentDialect] and the client's document methods.
///
/// ### Save semantics
/// [save] decides insert versus update purely by the identifier: `null`
/// inserts, a set value updates. Auditing fields are stamped before the write,
/// and an update bumps `@DataVersion`.
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type. |
/// | `ID` | The identifier type. |
abstract class AbstractCrudRepository<T, ID> extends AbstractRepository<T, ID> {
  /// Creates a CRUD repository over the given infrastructure.
  ///
  /// All parameters are forwarded to [AbstractRepository]: [metadata], the
  /// fallback client, the dialect and the optional converters and auditing
  /// provider.
  AbstractCrudRepository(
    super.metadata,
    super.client,
    super.dialect, {
    super.converters,
    super.auditorAware,
  });

  // =========================================================================
  // CRUD
  // =========================================================================

  /// Reads the identifier of [entity].
  ///
  /// It reads the `@Id` column's property through the entity metadata and
  /// casts it to [ID].
  ///
  /// ### Returns
  /// The identifier, or `null` when it is unset or the entity has no
  /// identifier column.
  ID? readId(T entity) {
    final idColumn = _metadata.getIdColumn();
    if (idColumn == null) {
      return null;
    }

    final value = _metadata.readAttribute(entity, idColumn.getProperty());
    return value as ID?;
  }

  /// Reads the optimistic-lock version of [entity].
  ///
  /// ### Returns
  /// The `@DataVersion` value, or `null` when the entity has no version
  /// column.
  int? readVersion(T entity) {
    final version = _metadata.getVersionColumn();
    if (version == null) {
      return null;
    }

    final value = _metadata.readAttribute(entity, version.getProperty());
    return value as int?;
  }

  @override
  Future<S> save<S extends T>(S entity) async {
    final id = readId(entity);
    await _stampAuditing(entity, isNew: id == null);

    if (id == null) {
      return (await _insert(entity)) as S;
    }

    return (await _update(entity, id)) as S;
  }

  @override
  Future<List<S>> saveAll<S extends T>(Iterable<S> entities) async {
    final saved = <S>[];
    for (final entity in entities) {
      saved.add(await save<S>(entity));
    }

    return saved;
  }

  @override
  Future<void> flush() async {}

  @override
  Future<S> saveAndFlush<S extends T>(S entity) async {
    final saved = await save<S>(entity);
    await flush();
    return saved;
  }

  @override
  Future<List<S>> saveAllAndFlush<S extends T>(Iterable<S> entities) async {
    final saved = await saveAll<S>(entities);
    await flush();
    return saved;
  }

  /// Inserts [entity] and returns it with any generated identifier hydrated.
  ///
  /// For a generated id that the database does not generate (`uuid` or
  /// `snowflake`), the value is assigned before the statement and coerced to
  /// the id field's type.
  ///
  /// Insert values come from `EntityMetadata.getInsertColumns()`, converted
  /// per column. Then:
  /// - document dialect: `insertDocument`, and the id is hydrated from the
  ///   returned document;
  /// - SQL with `RETURNING`: `query`, and the id is hydrated from the first
  ///   row;
  /// - otherwise: `execute`, and a database-generated id is hydrated from
  ///   `lastInsertId()`.
  ///
  /// ### Returns
  /// The same instance, mutated with the id and auditing values.
  Future<T> _insert(T entity) async {
    final idColumn = _metadata.getIdColumn();

    if (idColumn != null && idColumn.isGenerated() && !idColumn.isDatabaseGenerated()) {
      final generated = idColumn.getGenerationStrategy() == GenerationStrategy.uuid
        ? Uuid.randomUuid().toString()
        : _snowflake();
      _metadata.writeAttribute(
        entity,
        idColumn.getProperty(),
        _convertIdValue(generated, idColumn.getFieldType()),
      );
    }

    final columns = _metadata.getInsertColumns();
    final values = columns.map((column) => _converters.toColumn(
      _metadata.readAttribute(entity, column.getProperty()),
      column.getFieldType(),
    )).toList();
    final valuesMap = _valuesMap(columns, values);

    if (_dialect is DocumentDialect) {
      final inserted = await getActiveClient().insertDocument(
        _metadata.getTableName(),
        _dialect.buildInsertDocument(_metadata, valuesMap),
      );
      _hydrateGeneratedId(entity, inserted);
      return entity;
    }

    final sql = _dialect.buildInsertQuery(_metadata);
    final sqlDialect = _dialect is SqlDialect ? _dialect : null;
    if (sqlDialect != null && sqlDialect.supportsReturning()) {
      final result = await getActiveClient().query(sql, parameters: values);
      if (idColumn != null && result.getRows().isNotEmpty) {
        _hydrateGeneratedId(entity, result.getRows().first);
      }

      return entity;
    }

    await getActiveClient().execute(sql, parameters: values);
    final generated = await getActiveClient().lastInsertId();
    if (idColumn != null && idColumn.isDatabaseGenerated() && generated != null) {
      _metadata.writeAttribute(
        entity,
        idColumn.getProperty(),
        _convertIdValue(generated, idColumn.getFieldType()),
      );
    }

    return entity;
  }

  /// Updates [entity] by [id] and returns it.
  ///
  /// It increments the version column (from `previousVersion ?? 0`) and stamps
  /// `@LastModifiedDate`. Update values come from
  /// `EntityMetadata.getUpdateColumns()`.
  ///
  /// - Document dialect: a `$set` with an id filter that includes the previous
  ///   version; zero affected rows throw [OptimisticLockException].
  /// - SQL: the parameters are the values, the id and, when versioned, the
  ///   previous version; zero affected rows throw [OptimisticLockException]
  ///   only when a version column exists.
  Future<T> _update(T entity, ID id) async {
    final version = _metadata.getVersionColumn();
    final previousVersion = version != null ? readVersion(entity) : null;

    if (version != null) {
      _metadata.writeAttribute(
        entity,
        version.getProperty(),
        (previousVersion ?? 0) + 1,
      );
    }

    final lastModified = _metadata.getLastModifiedDateColumn();
    if (lastModified != null) {
      _metadata.writeAttribute(entity, lastModified.getProperty(), DateTime.now());
    }

    final columns = _metadata.getUpdateColumns();
    final values = columns.map((column) => _converters.toColumn(
      _metadata.readAttribute(entity, column.getProperty()),
      column.getFieldType(),
    )).toList();

    if (_dialect is DocumentDialect) {
      final document = Map<String, Object?>.from(_valuesMap(columns, values));
      final filter = _dialect.buildIdFilter(
        _metadata,
        _columnValue(id, getIdColumnFieldType()),
        previousVersion,
      );
      final affected = await getActiveClient().updateDocuments(
        _metadata.getTableName(),
        filter,
        {'\$set': document},
      );
      if (affected == 0) {
        throw _optimisticLockFailure(id);
      }

      return entity;
    }

    final parameters = <Object?>[
      ...values,
      _converters.toColumn(id, getIdColumnFieldType()),
    ];
    if (version != null) {
      parameters.add(previousVersion);
    }

    final affected = await getActiveClient().execute(
      _dialect.buildUpdateQuery(_metadata),
      parameters: parameters,
    );
    if (affected == 0 && version != null) {
      throw _optimisticLockFailure(id);
    }

    return entity;
  }

  /// Builds the exception thrown when a versioned write matches no row.
  ///
  /// The message names the entity and id and states that the row changed
  /// concurrently or no longer exists.
  OptimisticLockException _optimisticLockFailure(Object? id) => OptimisticLockException('${_metadata.getSimpleName()}#$id could not be updated — the row was modified concurrently (or no longer exists)');

  @override
  Future<T?> findById(ID id) async {
    final idProperty = _metadata.getIdColumn()?.getProperty();
    if (idProperty == null) {
      throw EntityMappingException(
        '${_metadata.getSimpleName()} has no @Id column',
        entityType: T,
      );
    }

    final criteria = QueryCriteria.select(
      metadata: _metadata,
      predicate: PartCriterion(Part(property: idProperty, operator_: PartOperator.equals)),
      values: [_converters.toColumn(id, getIdColumnFieldType())],
      limit: 1,
    );

    final rows = await _fetchRows(criteria);
    if (rows.isEmpty) {
      return null;
    }

    return rows.first;
  }

  @override
  Future<T?> findByProperty(String property, [
    bool ignoreCase = false,
    Object? value,
  ]) async {
    final column = _metadata.getColumnByProperty(property);
    if (column == null) {
      return null;
    }

    final criteria = QueryCriteria.select(
      metadata: _metadata,
      predicate: PartCriterion(
        Part(
          property: property,
          operator_: value == null ? PartOperator.isNotNull : PartOperator.equals,
          ignoreCase: ignoreCase,
        ),
      ),
      values: value == null
        ? const []
        : [_converters.toColumn(value, column.getFieldType())],
      limit: 1,
    );

    final rows = await _fetchRows(criteria);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<List<T>> findAll() async {
    final criteria = QueryCriteria.select(metadata: _metadata);
    return _fetchRows(criteria);
  }

  @override
  Future<List<T>> findAllById(Iterable<ID> ids) async {
    final idList = ids.toList(growable: false);
    if (idList.isEmpty) {
      return [];
    }

    final idProperty = _metadata.getIdColumn()?.getProperty();
    if (idProperty == null) {
      return [];
    }

    final criteria = QueryCriteria.select(
      metadata: _metadata,
      predicate: PartCriterion(Part(property: idProperty, operator_: PartOperator.in_)),
      values: [
        idList
          .map((id) => _converters.toColumn(id, getIdColumnFieldType()))
          .toList(growable: false),
      ],
    );

    return _fetchRows(criteria);
  }

  @override
  Future<int> getCount() async => count();

  @override
  Future<int> count() async => countByCriteria(QueryCriteria.count(metadata: _metadata));

  @override
  Future<bool> existsById(ID id) async {
    final found = await findById(id);
    return found != null;
  }

  @override
  Future<List<T>> findAllSorted(Sort sort) async {
    final criteria = QueryCriteria.select(metadata: _metadata, sort: sort);
    return _fetchRows(criteria);
  }

  @override
  Future<Page<T>> findPage(Pageable pageable) async {
    final contentCriteria = QueryCriteria.select(
      metadata: _metadata,
      sort: pageable.getSort(),
      limit: pageable.isPaged() ? pageable.getPageSize() : null,
      offset: pageable.isPaged() ? pageable.getOffset() : null,
    );

    final countCriteria = QueryCriteria.count(metadata: _metadata);

    final rows = await _fetchRows(contentCriteria);
    final total = await countByCriteria(countCriteria);

    return SimplePage<T>(rows, pageable, total);
  }

  @override
  Future<void> deleteById(ID id) async {
    final entity = await findById(id);
    if (entity == null) {
      return;
    }

    await delete(entity);
  }

  @override
  Future<void> delete(T entity) async {
    final id = readId(entity);
    if (id == null) {
      throw EntityMappingException(
        'Cannot delete ${_metadata.getSimpleName()} without an identifier',
        entityType: T,
      );
    }

    final version = _metadata.getVersionColumn();
    final rawVersion = version != null ? _metadata.readAttribute(entity, version.getProperty()) : null;

    if (_dialect is DocumentDialect) {
      final filter = _dialect.buildIdFilter(
        _metadata,
        _converters.toColumn(id, getIdColumnFieldType()),
        rawVersion,
      );
      final affected = await getActiveClient().deleteDocuments(
        _metadata.getTableName(),
        filter,
      );
      if (affected == 0 && rawVersion != null) {
        throw _optimisticLockFailure(id);
      }

      return;
    }

    final parameters = <Object?>[_converters.toColumn(id, getIdColumnFieldType())];
    if (version != null) {
      parameters.add(rawVersion);
    }

    final affected = await getActiveClient().execute(
      _dialect.buildDeleteQuery(_metadata),
      parameters: parameters,
    );
    if (affected == 0 && rawVersion != null) {
      throw _optimisticLockFailure(id);
    }
  }

  @override
  Future<void> deleteAllById(Iterable<ID> ids) async {
    final idList = ids.toList(growable: false);
    if (idList.isEmpty) {
      return;
    }
    await _deleteAllByIds(idList);
  }

  @override
  Future<void> deleteAllByEntities(Iterable<T> entities) async {
    for (final entity in entities) {
      await delete(entity);
    }
  }

  @override
  Future<void> deleteAll([Iterable<T>? entities]) async {
    if (entities != null) {
      await deleteAllByEntities(entities);
      return;
    }
    await deleteAllRecords();
  }

  @override
  Future<void> deleteAllInBatch(Iterable<T> entities) async {
    final ids = entities.map(readId).whereType<ID>().toList(growable: false);
    if (ids.isEmpty) {
      return;
    }

    await _deleteAllByIds(ids);
  }

  /// Deletes every row or document.
  ///
  /// A document store issues a delete with an empty filter; SQL issues
  /// `DELETE FROM <qualified table>`.
  ///
  /// **Warning:** it is destructive and not reversible, and it does not go
  /// through per-entity checks.
  Future<void> deleteAllRecords() async {
    if (_dialect is DocumentDialect) {
      await getActiveClient().deleteDocuments(_metadata.getTableName(), {});
      return;
    }

    await getActiveClient().execute(
      'DELETE FROM ${(_dialect as SqlDialect).qualifiedTable(_metadata)}',
    );
  }

  /// Deletes the given identifiers in one statement.
  ///
  /// - Document: a delete with an `{<id>: {$in: [...]}}` filter.
  /// - SQL: `DELETE ... WHERE <id> IN (?, ...)`, with the placeholders
  ///   rewritten to `$n` for dollar-numbered dialects.
  ///
  /// The caller must pass a non-empty list, and the entity must have an id
  /// column - it is dereferenced with `!`.
  Future<void> _deleteAllByIds(List<ID> ids) async {
    if (_dialect is DocumentDialect) {
      final filter = {
        _metadata.getIdColumn()!.getName(): {
          '\$in': ids
            .map((id) => _converters.toColumn(id, getIdColumnFieldType()))
            .toList(),
        },
      };
      await getActiveClient().deleteDocuments(_metadata.getTableName(), filter);
      return;
    }

    final idColumn = _metadata.getIdColumn()!;
    final sqlDialect = _dialect as SqlDialect;
    final qualified = sqlDialect.qualifiedTable(_metadata);
    final idRef = sqlDialect.escapeIdentifier(idColumn.getName());
    final parameters = ids.map((id) => _converters.toColumn(id, getIdColumnFieldType())).toList();

    var statement = 'DELETE FROM $qualified WHERE $idRef IN (${ids.map((_) => '?').join(', ')})';
    if (sqlDialect.getParameterStyle() == SqlParameterStyle.dollarNumbered) {
      var index = 0;
      statement = statement.replaceAllMapped(RegExp(r'\?'), (_) => '\$${++index}');
    }

    await getActiveClient().execute(statement, parameters: parameters);
  }

  /// Pairs column names with values by position.
  ///
  /// Iterates up to the shorter list, so mismatched lengths are tolerated
  /// rather than throwing. Used to turn parallel column/value lists into the
  /// map a document insert expects.
  Map<String, Object?> _valuesMap(List<ColumnMetadata> columns, List<Object?> values) {
    final map = <String, Object?>{};
    for (var i = 0; i < columns.length && i < values.length; i++) {
      map[columns[i].getName()] = values[i];
    }

    return map;
  }

  /// Fills the auditing columns of [entity] before it is written.
  ///
  /// - `@CreatedDate`: on insert, only when currently null.
  /// - `@LastModifiedDate`: always.
  /// - `@CreatedBy`: on insert, only when null and an [AuditorAware] is set.
  /// - `@LastModifiedBy`: always, when an [AuditorAware] is set.
  /// - `@DataVersion`: on insert, initialized to `0` when null.
  ///
  /// [isNew] selects the insert-only rules.
  Future<void> _stampAuditing(T entity, {required bool isNew}) async {
    final now = DateTime.now();

    final created = _metadata.getCreatedDateColumn();
    if (isNew && created != null) {
      final existing = _metadata.readAttribute(entity, created.getProperty());
      if (existing == null) {
        _metadata.writeAttribute(entity, created.getProperty(), now);
      }
    }

    final modified = _metadata.getLastModifiedDateColumn();
    if (modified != null) {
      _metadata.writeAttribute(entity, modified.getProperty(), now);
    }

    final createdBy = _metadata.getCreatedByColumn();
    final modifiedBy = _metadata.getLastModifiedByColumn();
    if (_auditorAware != null && (createdBy != null || modifiedBy != null)) {
      final auditor = await _auditorAware!.getCurrentAuditor();
      if (auditor != null) {
        if (isNew && createdBy != null) {
          final existing = _metadata.readAttribute(entity, createdBy.getProperty());
          if (existing == null) {
            _metadata.writeAttribute(entity, createdBy.getProperty(), auditor);
          }
        }
        if (modifiedBy != null) {
          _metadata.writeAttribute(entity, modifiedBy.getProperty(), auditor);
        }
      }
    }

    final version = _metadata.getVersionColumn();
    if (isNew && version != null && _metadata.readAttribute(entity, version.getProperty()) == null) {
      _metadata.writeAttribute(entity, version.getProperty(), 0);
    }
  }

  /// Copies a generated id from [row] into [entity].
  ///
  /// It looks for the id column's name, then `id`, then `_id`, converts the
  /// value to the id field type and writes it through the metadata. Missing
  /// values are ignored.
  void _hydrateGeneratedId(T entity, Map<String, Object?> row) {
    final idColumn = _metadata.getIdColumn();
    if (idColumn == null) {
      return;
    }

    final candidate = row[idColumn.getName()] ?? row['id'] ?? row['_id'];
    if (candidate == null) {
      return;
    }

    _metadata.writeAttribute(
      entity,
      idColumn.getProperty(),
      _converters.fromColumn(candidate, idColumn.getFieldType()),
    );
  }

  /// Converts [value] to its column representation for [fieldType].
  ///
  /// Returns `null` unchanged; otherwise delegates to the converter registry.
  Object? _columnValue(Object? value, Type fieldType) => value == null ? null : _converters.toColumn(value, fieldType);

  /// Coerces a generated id to the id field type.
  ///
  /// A `String` generated for an `int` field is parsed; if it is not numeric it
  /// is returned unchanged. Every other combination is returned unchanged.
  Object? _convertIdValue(Object generated, Type fieldType) {
    if (fieldType == int && generated is String) {
      return int.tryParse(generated) ?? generated;
    }

    return generated;
  }

  // =========================================================================
  // ID generators
  // =========================================================================

  /// Secure random source for the snowflake shard.
  static final Random _random = Random.secure();

  /// Last sequence used by [_snowflake], masked to 12 bits.
  static int _snowflakeSequence = 0;

  /// Generates a snowflake identifier.
  ///
  /// The layout is a millisecond timestamp shifted 22 bits, a random 10-bit
  /// shard shifted 12, and a 12-bit per-millisecond sequence. It returns an
  /// `int` and is not guaranteed to be unique across isolates, since the
  /// sequence is process-global but the shard is random.
  int _snowflake() {
    final millis = DateTime.now().millisecondsSinceEpoch;
    _snowflakeSequence = (_snowflakeSequence + 1) & 0xfff;
    final shard = _random.nextInt(1024);

    return (millis << 22) | (shard << 12) | _snowflakeSequence;
  }
}
