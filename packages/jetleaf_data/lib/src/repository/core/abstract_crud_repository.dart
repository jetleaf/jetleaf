part of 'simple_jetleaf_repository.dart';

/// {@template jetleaf_data_abstract_crud_repository}
/// Entity reads, writes and deletes.
///
/// It adds the persistence operations on top of [AbstractRepository]:
/// identifier and version access, insert/update with auditing, generated-id
/// hydration, and the delete paths. The concrete work is dialect-aware:
/// relational statements go through the [DatabaseDialect] SQL surface, while document operations go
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
/// {@endtemplate}
abstract class AbstractCrudRepository<T, ID> extends AbstractRepository<T, ID> {
  /// {@template jetleaf_data_abstract_crud_repository_identifier_generators}
  /// Cached custom id generators, keyed by generator class name.
  ///
  /// A generator declared with `@IdGeneratorType` is instantiated once per
  /// repository and reused for every insert of the same class.
  /// {@endtemplate}
  final Map<String, IdentifierGenerator> _identifierGenerators = {};

  /// {@template jetleaf_data_abstract_crud_repository_value_generators}
  /// Cached custom value generators, keyed by generator class name.
  ///
  /// A generator declared with `@ValueGenerationType` is instantiated once per
  /// repository and reused for every save of the same class.
  /// {@endtemplate}
  final Map<String, ValueGenerator> _valueGenerators = {};

  /// {@template jetleaf_data_abstract_crud_repository_listener_instances}
  /// Cached `@EntityListeners` instances, keyed by qualified class name.
  ///
  /// They are created lazily on the first lifecycle callback and reused, so a
  /// listener's state persists across events for this repository.
  /// {@endtemplate}
  final Map<String, Object> _listenerInstances = {};

  /// {@template jetleaf_data_abstract_crud_repository_constructor}
  /// Creates a CRUD repository over the given infrastructure.
  ///
  /// All parameters are forwarded to [AbstractRepository]: [metadata], the
  /// fallback client, the dialect and the optional converters and auditing
  /// provider.
  ///
  /// ### Parameters
  /// - [metadata]: the entity mapping.
  /// - [client]: the fallback client used outside a transaction.
  /// - [dialect]: the rendering dialect.
  /// - [converters]: the converter registry; defaults to the shared instance.
  /// - [auditorAware]: the optional auditing provider.
  /// - [eventBus]: the optional event bus for domain-event publication.
  /// {@endtemplate}
  AbstractCrudRepository(
    super.metadata,
    super.client,
    super.dialect, {
    super.converters,
    super.auditorAware,
    super.eventBus,
  });

  // =========================================================================
  // CRUD
  // =========================================================================

  /// {@template jetleaf_data_abstract_crud_repository_read_id}
  /// Reads the identifier of [entity].
  ///
  /// It reads the `@Id` column's property through the entity metadata and
  /// casts it to [ID]. For an `@EmbeddedId` it reads the embedded property
  /// object instead, which holds the composite key.
  ///
  /// ### Parameters
  /// - [entity]: the entity to inspect.
  ///
  /// ### Returns
  /// The identifier, or `null` when it is unset or the entity has no
  /// identifier column.
  /// {@endtemplate}
  ID? readId(T entity) {
    final embeddedIdProperty = _metadata.getEmbeddedIdProperty();
    if (embeddedIdProperty != null) {
      return _metadata.readAttribute(entity, embeddedIdProperty) as ID?;
    }

    final idColumn = _metadata.getIdColumn();
    if (idColumn == null) {
      return null;
    }

    final value = _metadata.readAttribute(entity, idColumn.getProperty());
    return value as ID?;
  }

  /// {@template jetleaf_data_abstract_crud_repository_id_columns}
  /// The columns that identify one row, in mapping order.
  ///
  /// It is the single `@Id` column for ordinary entities, or every column of
  /// an `@EmbeddedId` composite key.
  ///
  /// ### Returns
  /// The id columns, or an empty list when the entity has no identifier.
  ///
  /// ### Notes
  /// Every key-column loop (criteria, statements, grouping) uses this list, so
  /// single and composite identifiers share one code path.
  /// {@endtemplate}
  List<ColumnMetadata> _idColumns() {
    if (_metadata.hasEmbeddedId()) {
      return _metadata.getEmbeddedIdColumns();
    }

    final id = _metadata.getIdColumn();
    return id == null ? const [] : [id];
  }

  /// {@template jetleaf_data_abstract_crud_repository_id_value}
  /// Reads one id column value from the identifier [id] object.
  ///
  /// For an embedded id the column property is a dotted path rooted at the
  /// embedded property (`id.tenant`), so the intermediate segments are walked
  /// through the metadata's reflective field map.
  ///
  /// ### Parameters
  /// - [id]: the identifier object.
  /// - [column]: the id column whose property is read.
  ///
  /// ### Returns
  /// The value for that column, or `null` when a path segment is missing.
  ///
  /// ### Behavior
  /// For a simple id the whole [id] is returned unchanged, since the column is
  /// the id itself.
  /// {@endtemplate}
  Object? _idValue(ID id, ColumnMetadata column) {
    final embeddedIdProperty = _metadata.getEmbeddedIdProperty();
    if (embeddedIdProperty == null) {
      return id;
    }

    final segments = column.getProperty().split('.');
    Object? current = id;
    for (var i = 1; i < segments.length; i++) {
      if (current == null) return null;
      final path = segments.take(i + 1).join('.');
      final field = _metadata.getFields()[path];
      if (field == null) return null;
      current = field.getValue(current);
    }
    return current;
  }

  /// {@template jetleaf_data_abstract_crud_repository_id_column_value}
  /// Converts the identifier [id] for [column], honoring field converters.
  ///
  /// It reads the column's value with [_idValue] and passes it through the
  /// converter registry, so a custom converter on the id field is respected.
  ///
  /// ### Parameters
  /// - [id]: the identifier object.
  /// - [column]: the id column.
  ///
  /// ### Returns
  /// The column representation of the value.
  /// {@endtemplate}
  Object? _idColumnValue(ID id, ColumnMetadata column) =>
      _converters.toColumnValue(column, _idValue(id, column));

  /// {@template jetleaf_data_abstract_crud_repository_embedded_id_criterion}
  /// Builds the equality predicate for an embedded identifier.
  ///
  /// Every key column becomes a `=` part, combined with `AND`, so the
  /// predicate matches exactly one composite key.
  ///
  /// ### Parameters
  /// - [id]: the composite identifier; its values are bound separately by
  ///   [_embeddedIdValues].
  ///
  /// ### Returns
  /// The composite equality criterion.
  ///
  /// ### See Also
  /// - [_embeddedIdValues]
  /// {@endtemplate}
  Criterion _embeddedIdCriterion(ID id) => CompositeCriterion.and([
    for (final column in _idColumns()) ...[
      PartCriterion(Part(property: column.getName(), operator_: PartOperator.equals))
    ],
  ]);

  /// {@template jetleaf_data_abstract_crud_repository_embedded_id_values}
  /// Bind values matching [_embeddedIdCriterion], in column order.
  ///
  /// ### Parameters
  /// - [id]: the composite identifier.
  ///
  /// ### Returns
  /// One converted value per id column, in the same order as the criterion's
  /// parts.
  /// {@endtemplate}
  List<Object?> _embeddedIdValues(ID id) => [
    for (final column in _idColumns()) ...[
      _idColumnValue(id, column)
    ],
  ];

  /// {@template jetleaf_data_abstract_crud_repository_invoke_lifecycle}
  /// Invokes the lifecycle callbacks of [event] on [entity].
  ///
  /// The call is delegated to [EntityLifecycle], which resolves the listener
  /// instances cached in [_listenerInstances] and calls the matching callback
  /// (`@PrePersist`, `@PostPersist`, `@PreUpdate`, `@PostUpdate`, `@PreRemove`,
  /// `@PostRemove`).
  ///
  /// ### Parameters
  /// - [event]: the lifecycle phase.
  /// - [entity]: the entity being persisted, updated or removed.
  ///
  /// ### Returns
  /// A future that completes when every listener has run. Synchronous listener
  /// exceptions propagate through it.
  /// {@endtemplate}
  Future<void> _invokeLifecycle(LifecycleEvent event, T entity) => Future<void>.sync(() => EntityLifecycle.invoke(
    _metadata,
    event,
    entity as Object,
    _listenerInstances
  ));

  /// {@template jetleaf_data_abstract_crud_repository_read_version}
  /// Reads the optimistic-lock version of [entity].
  ///
  /// ### Parameters
  /// - [entity]: the entity to inspect.
  ///
  /// ### Returns
  /// The `@DataVersion` value, or `null` when the entity has no version
  /// column.
  ///
  /// ### Notes
  /// Update and delete paths compare this value with the stored row to detect
  /// concurrent modifications; `null` disables that check.
  /// {@endtemplate}
  int? readVersion(T entity) {
    final version = _metadata.getVersionColumn();
    if (version == null) {
      return null;
    }

    final value = _metadata.readAttribute(entity, version.getProperty());
    return value as int?;
  }

  @override
  Future<S> save<S extends T>(S entity) => _save(entity, <Object>{});

  /// {@template jetleaf_data_abstract_crud_repository_save_entity}
  /// Saves [entity], cascading to associations first.
  ///
  /// This is the shared write path behind [save] and the cascaded saves of
  /// related entities. It decides insert versus update, applies auditing and
  /// generated values, then synchronizes the entity's collections and
  /// publishes its domain events.
  ///
  /// ### Parameters
  /// - [entity]: the entity to write.
  /// - [visiting]: identities currently on the save stack.
  ///
  /// ### Returns
  /// The written entity, with generated identifiers and cascaded links.
  ///
  /// ### Behavior
  /// [visiting] breaks cycles: an entity already being saved higher in the
  /// stack is returned untouched instead of being written twice. When a
  /// [PersistenceContext] is active the entity is registered as pending and
  /// returned without touching the store; the context flushes it later. An
  /// update without an identifier throws [EntityMappingException].
  ///
  /// ### Throws
  /// [EntityMappingException] when an existing entity has no identifier.
  /// {@endtemplate}
  Future<S> _save<S extends T>(S entity, Set<Object> visiting) async {
    final id = readId(entity);
    final isNew = _isNew(entity, id);
    await _stampAuditing(entity, isNew: isNew);

    final context = PersistenceContextHolder.getCurrent();
    if (context != null) {
      context.registerSave(_metadata, entity as Object, isNew: isNew);
      return entity;
    }

    if (!visiting.add(entity as Object)) {
      return entity;
    }

    try {
      await _cascadePersist(entity, visiting);

      final S saved;
      if (isNew) {
        saved = await _insert(entity) as S;
      } else {
        if (id == null) {
          throw EntityMappingException(
            'Cannot update ${_metadata.getSimpleName()} without an identifier',
            entityType: T,
          );
        }
        saved = await _update(entity, id) as S;
      }

      await _linkCascadedCollections(saved, visiting);
      await _syncElementCollections(saved);
      await _syncManyToMany(saved);
      await _publishDomainEvents(saved);
      return saved;
    } finally {
      visiting.remove(entity);
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_cascade_persist}
  /// Saves every association of [entity] whose cascade includes `persist` or
  /// `all`, before the owner itself is written.
  ///
  /// Element collections are skipped: they are synchronized after the owner
  /// write. Each child is saved through a repository for its own metadata, and
  /// the shared [visiting] set breaks cycles.
  ///
  /// ### Parameters
  /// - [entity]: the owner being saved.
  /// - [visiting]: identities currently on the save stack.
  ///
  /// ### Behavior
  /// To-one values are saved directly; to-many values are iterated and each
  /// non-null child is saved. Only relationships configured with
  /// [CascadeType.persist] or [CascadeType.all] participate.
  /// {@endtemplate}
  Future<void> _cascadePersist(T entity, Set<Object> visiting) async {
    for (final relationship in _metadata.getRelationships()) {
      if (relationship.isElementCollection()) continue;

      final cascade = relationship.getCascade();
      if (!cascade.contains(CascadeType.persist) && !cascade.contains(CascadeType.all)) {
        continue;
      }

      final value = _metadata.readAttribute(entity, relationship.getProperty());
      if (value == null) continue;

      final childMetadata = _dialect.getMetadataRegistry().getForType(relationship.getTargetEntity());
      final childRepository = _repositoryFor(childMetadata);

      if (relationship.getType().isToOne()) {
        await childRepository._save<dynamic>(value, visiting);
      } else if (value is Iterable) {
        for (final child in value) {
          if (child == null) continue;
          await childRepository._save<dynamic>(child, visiting);
        }
      }
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_link_cascaded_collections}
  /// Writes the owner identifier onto cascaded to-many children, then updates
  /// them.
  ///
  /// Inverse collections use their `mappedBy` relationship or column; owning
  /// collections use their join column when one is mapped. Children without an
  /// identifier are left for the next cascade pass.
  ///
  /// ### Parameters
  /// - [entity]: the just-written owner.
  /// - [visiting]: identities currently on the save stack.
  ///
  /// ### Behavior
  /// The owner's identifier must exist: the method returns immediately when the
  /// entity has no id column or no id value. Only to-many relationships whose
  /// cascade includes `persist` or `all` are linked, and element collections
  /// are skipped because they are synchronized separately.
  /// {@endtemplate}
  Future<void> _linkCascadedCollections(T entity, Set<Object> visiting) async {
    final ownerIdColumn = _metadata.getIdColumn();
    if (ownerIdColumn == null) return;
    final ownerId = _metadata.readAttribute(entity, ownerIdColumn.getProperty());
    if (ownerId == null) return;

    for (final relationship in _metadata.getRelationships()) {
      if (relationship.isElementCollection() || !relationship.getType().isToMany()) continue;

      final cascade = relationship.getCascade();
      if (!cascade.contains(CascadeType.persist) && !cascade.contains(CascadeType.all)) {
        continue;
      }

      final value = _metadata.readAttribute(entity, relationship.getProperty());
      if (value is! Iterable) continue;

      final childMetadata = _dialect.getMetadataRegistry().getForType(relationship.getTargetEntity());
      final childRepository = _repositoryFor(childMetadata);
      final mappedBy = relationship.getMappedBy();

      for (final child in value) {
        if (child == null) continue;

        if (mappedBy != null) {
          if (childMetadata.getRelationshipByProperty(mappedBy) != null) {
            childMetadata.writeAttribute(child, mappedBy, entity);
          } else {
            final column = childMetadata.getColumnByProperty(mappedBy);
            if (column != null) {
              childMetadata.writeAttribute(
                child,
                mappedBy,
                _converters.fromColumn(ownerId, column.getFieldType()),
              );
            }
          }
        } else {
          final joinColumn = relationship.getJoinColumn();
          final column = joinColumn == null ? null : childMetadata.getColumnByName(joinColumn);
          if (column != null) {
            childMetadata.writeAttribute(
              child,
              column.getProperty(),
              _converters.fromColumn(ownerId, column.getFieldType()),
            );
          }
        }

        final childId = childRepository.readId(child);
        if (childId != null) {
          await childRepository._save<dynamic>(child, visiting);
        }
      }
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_is_new}
  /// Decides whether [entity] must be inserted or updated.
  ///
  /// A [Persistable] entity answers through [Persistable.isNew], which is the
  /// only reliable signal when the identifier is assigned by the application
  /// (natural keys and `@EmbeddedId`). Otherwise a `null` [id] means new.
  ///
  /// ### Parameters
  /// - [entity]: the entity being saved.
  /// - [id]: its identifier, possibly `null`.
  ///
  /// ### Returns
  /// `true` when the entity has not been persisted yet.
  /// {@endtemplate}
  bool _isNew(T entity, ID? id) => entity is Persistable ? entity.isNew() : id == null;

  /// {@template jetleaf_data_abstract_crud_repository_publish_domain_events}
  /// Publishes the aggregate's `@DomainEvents` after a successful write.
  ///
  /// Uses [DefaultDomainEventsPublisher] with the optional event bus supplied
  /// to the repository. It is a no-op when no bus is configured.
  ///
  /// ### Parameters
  /// - [entity]: the written aggregate.
  /// {@endtemplate}
  Future<void> _publishDomainEvents(T entity) async {
    final eventBus = _eventBus;
    if (eventBus == null) return;

    await DefaultDomainEventsPublisher(eventBus).publish(entity as Object);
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
  Future<void> flush() async {
    final context = PersistenceContextHolder.getCurrent();
    if (context == null || context.isFlushing()) {
      return;
    }

    context.beginFlush();
    try {
      // Cascade can queue entities of other types, so flush every metadata
      // represented in the context, not just this repository's entity type.
      final metadataByType = <Type, EntityMetadata<dynamic>>{};
      final registry = _dialect.getMetadataRegistry();
      for (final entity in [
        ...context.getPendingInserts(),
        ...context.getDirtyEntities(),
        ...context.getRemovedEntities(),
      ]) {
        final metadata = registry.getForType(entity.runtimeType);
        metadataByType[metadata.getEntityType()] = metadata;
      }

      for (final metadata in metadataByType.values) {
        if (metadata.getEntityType() == _metadata.getEntityType()) {
          await _flushMetadataOn(this, context, metadata);
        } else {
          await _flushMetadataOn(_repositoryFor(metadata), context, metadata);
        }
      }
    } finally {
      context.endFlush();
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_for_metadata}
  /// Creates a repository for another entity type sharing this repository's
  /// client, dialect, converters and optional collaborators.
  ///
  /// Used by [flush] to write cascaded entities whose type differs from the
  /// repository that received the original `save`.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type to write.
  ///
  /// ### Returns
  /// A repository bound to the same infrastructure.
  /// {@endtemplate}
  SimpleJetleafRepository<dynamic, Object?> _repositoryFor(EntityMetadata<dynamic> metadata) =>
      SimpleJetleafRepository<dynamic, Object?>(
        metadata,
        getActiveClient(),
        _dialect,
        converters: _converters,
        auditorAware: _auditorAware,
        eventBus: _eventBus,
      );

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

  /// {@template jetleaf_data_abstract_crud_repository_identifier_generator}
  /// Resolves and caches the [IdentifierGenerator] declared by [type].
  ///
  /// The class is instantiated reflectively on first use (it must have a public
  /// no-argument constructor), checked against [IdentifierGenerator], and kept
  /// in [_identifierGenerators] by qualified name.
  ///
  /// ### Parameters
  /// - [type]: the generator class declared by `@IdGeneratorType`.
  ///
  /// ### Returns
  /// The cached or newly created generator.
  ///
  /// ### Throws
  /// [EntityMappingException] when the class does not implement
  /// [IdentifierGenerator].
  /// {@endtemplate}
  IdentifierGenerator _identifierGenerator(Class<Object> type) {
    return _identifierGenerators.putIfAbsent(type.getQualifiedName(), () {
      final instance = type.newInstance();
      if (instance is! IdentifierGenerator) {
        throw EntityMappingException('${type.getQualifiedName()} is declared with @IdGeneratorType but does not implement IdentifierGenerator');
      }
      return instance;
    });
  }

  /// {@template jetleaf_data_abstract_crud_repository_value_generator}
  /// Resolves and caches the [ValueGenerator] declared by [type].
  ///
  /// The class is instantiated reflectively on first use (public no-argument
  /// constructor), checked against [ValueGenerator], and kept in
  /// [_valueGenerators] by qualified name.
  ///
  /// ### Parameters
  /// - [type]: the generator class declared by `@ValueGenerationType`.
  ///
  /// ### Returns
  /// The cached or newly created generator.
  ///
  /// ### Throws
  /// [EntityMappingException] when the class does not implement
  /// [ValueGenerator].
  /// {@endtemplate}
  ValueGenerator _valueGenerator(Class<Object> type) {
    return _valueGenerators.putIfAbsent(type.getQualifiedName(), () {
      final instance = type.newInstance();
      if (instance is! ValueGenerator) {
        throw EntityMappingException('${type.getQualifiedName()} is declared with @ValueGenerationType but does not implement ValueGenerator');
      }
      return instance;
    });
  }

  /// {@template jetleaf_data_abstract_crud_repository_apply_value_generators}
  /// Runs custom value generators for [event] on [entity].
  ///
  /// For each column configured through `@ValueGenerationType`, it checks
  /// whether the generator's event applies to [event], resolves (and caches)
  /// the generator, calls `generate` with a value-generation context, and
  /// writes a non-null result back into the entity as a column value. A `null`
  /// result leaves the field unchanged.
  ///
  /// ### Parameters
  /// - [entity]: the entity whose generated columns are filled.
  /// - [event]: `insert` or `update`; it selects which generators apply.
  ///
  /// ### Behavior
  /// The generated value is converted from its column representation back to
  /// the field type before being written. Generators run before insert/update
  /// values are collected, so they participate in the statement.
  /// {@endtemplate}
  Future<void> _applyValueGenerators(T entity, GenerationEvent event) async {
    for (final column in _metadata.getColumns()) {
      final generatorClass = column.getValueGeneratorClass();
      final generationEvent = column.getValueGenerationEvent();
      if (generatorClass == null || generationEvent == null) continue;

      final applies = event == GenerationEvent.insert
          ? generationEvent.appliesToInsert()
          : generationEvent.appliesToUpdate();
      if (!applies) continue;

      final value = await Future<Object?>.value(
        _valueGenerator(generatorClass).generate(
          DefaultValueGenerationContext(
            metadata: _metadata,
            column: column,
            entity: entity as Object,
            client: getActiveClient(),
            dialect: _dialect,
            event: event,
          ),
        ),
      );

      if (value != null) {
        _metadata.writeAttribute(
          entity,
          column.getProperty(),
          _converters.fromColumn(value, column.getFieldType()),
        );
      }
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_insert}
  /// Inserts [entity] and returns it with any generated identifier hydrated.
  ///
  /// ### Identifier generation
  /// When the id column is generated, not database-generated and currently
  /// null:
  /// - a custom generator from `@IdGeneratorType` is used when one is
  ///   declared, and its value is coerced to the id field type;
  /// - otherwise a `uuid` or snowflake value is assigned.
  ///
  /// ### Value generation
  /// `@ValueGenerationType` generators for the insert event run next
  /// ([_applyValueGenerators]).
  ///
  /// ### Writing
  /// Insert values come from `EntityMetadata.getInsertColumns()`, converted
  /// per column. Then:
  /// - document dialect: `insertDocument`, and the id is hydrated from the
  ///   returned document;
  /// - SQL with `RETURNING`: `query`, and the id is hydrated from the first
  ///   row;
  /// - otherwise: `execute`, and a database-generated id is hydrated from
  ///   `lastInsertId()`.
  ///
  /// ### Parameters
  /// - [entity]: the entity to insert; it is mutated in place.
  ///
  /// ### Returns
  /// The same instance, mutated with the id and auditing values.
  ///
  /// ### Behavior
  /// `@PrePersist` runs before any value is read and `@PostPersist` after the
  /// write on every branch.
  /// {@endtemplate}
  Future<T> _insert(T entity) async {
    await _invokeLifecycle(LifecycleEvent.prePersist, entity);

    final softDeleteColumn = _metadata.getSoftDeleteColumn();
    if (_metadata.isSoftDeleteEnabled() && softDeleteColumn != null && _metadata.readAttribute(entity, softDeleteColumn.getProperty()) == null) {
      _metadata.writeAttribute(
        entity,
        softDeleteColumn.getProperty(),
        _metadata.getSoftDeleteActiveValue(),
      );
    }

    final idColumn = _metadata.getIdColumn();

    if (idColumn != null && idColumn.isGenerated() && !idColumn.isDatabaseGenerated() && _metadata.readAttribute(entity, idColumn.getProperty()) == null) {
      final generatorClass = idColumn.getIdentifierGeneratorClass();

      if (generatorClass != null) {
        final value = await Future<Object?>.value(
          _identifierGenerator(generatorClass).generate(
            DefaultIdentifierGenerationContext(
              metadata: _metadata,
              column: idColumn,
              entity: entity as Object,
              client: getActiveClient(),
              dialect: _dialect,
            ),
          ),
        );

        if (value != null) {
          _metadata.writeAttribute(
            entity,
            idColumn.getProperty(),
            _convertIdValue(value, idColumn.getFieldType()),
          );
        }
      } else {
        final generated = idColumn.getGenerationStrategy() == GenerationStrategy.uuid
          ? Uuid.randomUuid().toString()
          : _snowflake();
        _metadata.writeAttribute(
          entity,
          idColumn.getProperty(),
          _convertIdValue(generated, idColumn.getFieldType()),
        );
      }
    }

    await _applyValueGenerators(entity, GenerationEvent.insert);

    final columns = _metadata.getInsertColumns();
    final values = columns.map((column) => _converters.toColumnValue(
      column,
      _metadata.readAttribute(entity, column.getProperty()),
    )).toList();
    final valuesMap = _valuesMap(columns, values);
    final discriminatorValue = _metadata.getDiscriminatorValue();
    final discriminatorColumn = _metadata.getDiscriminatorColumn();
    if (discriminatorValue != null && discriminatorColumn != null) {
      valuesMap[discriminatorColumn] = discriminatorValue;
    }

    if (_dialect is DocumentDialect) {
      final inserted = await getActiveClient().insertDocument(
        _metadata.getTableName(),
        _dialect.buildInsertDocument(_metadata, valuesMap),
      );
      _hydrateGeneratedId(entity, inserted);
      await _invokeLifecycle(LifecycleEvent.postPersist, entity);
      return entity;
    }

    final sqlValues = [
      ...values,
      ..._relationshipColumnValues(entity),
      ?discriminatorValue,
    ];
    final sql = _dialect.buildInsertQuery(_metadata);
    final sqlDialect = _dialect.isRelational() ? _dialect : null;
    if (sqlDialect != null && sqlDialect.supportsReturning()) {
      final result = await getActiveClient().query(sql, parameters: sqlValues);
      if (idColumn != null && result.getRows().isNotEmpty) {
        _hydrateGeneratedId(entity, result.getRows().first);
      }

      await _invokeLifecycle(LifecycleEvent.postPersist, entity);
      return entity;
    }

    await getActiveClient().execute(sql, parameters: sqlValues);
    final generated = await getActiveClient().lastInsertId();
    if (idColumn != null && idColumn.isDatabaseGenerated() && generated != null) {
      _metadata.writeAttribute(
        entity,
        idColumn.getProperty(),
        _convertIdValue(generated, idColumn.getFieldType()),
      );
    }

    await _invokeLifecycle(LifecycleEvent.postPersist, entity);
    return entity;
  }

  /// {@template jetleaf_data_abstract_crud_repository_update}
  /// Updates [entity] by [id] and returns it.
  ///
  /// Custom value generators for the update event run first
  /// ([_applyValueGenerators]).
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
  ///
  /// ### Parameters
  /// - [entity]: the entity to update; it is mutated in place.
  /// - [id]: the identifier that selects the row or document.
  ///
  /// ### Returns
  /// The same instance after the write.
  ///
  /// ### Throws
  /// [OptimisticLockException] when a versioned write matches no row, meaning
  /// the row was changed concurrently or deleted.
  ///
  /// ### Behavior
  /// An `@EmbeddedId` entity is routed to [_updateByEmbeddedId], because the
  /// dialect's update builder assumes a single id column. `@PreUpdate` runs
  /// before the write and `@PostUpdate` after it.
  /// {@endtemplate}
  Future<T> _update(T entity, ID id) async {
    await _applyValueGenerators(entity, GenerationEvent.update);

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

    await _invokeLifecycle(LifecycleEvent.preUpdate, entity);

    final columns = _metadata.getUpdateColumns();
    final values = columns.map((column) => _converters.toColumnValue(
      column,
      _metadata.readAttribute(entity, column.getProperty()),
    )).toList();

    if (_metadata.hasEmbeddedId()) {
      await _updateByEmbeddedId(entity, id, columns, values, version, previousVersion);
      await _invokeLifecycle(LifecycleEvent.postUpdate, entity);
      return entity;
    }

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

      await _invokeLifecycle(LifecycleEvent.postUpdate, entity);
      return entity;
    }

    final parameters = <Object?>[
      ...values,
      ..._relationshipColumnValues(entity),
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

    await _invokeLifecycle(LifecycleEvent.postUpdate, entity);
    return entity;
  }

  /// {@template jetleaf_data_abstract_crud_repository_sync_element_collections}
  /// Replaces the stored rows of every `@ElementCollection` of [entity].
  ///
  /// For each element-collection relationship it deletes the owner's rows from
  /// the collection table and inserts the current values. The owner id and each
  /// value are converted through their column metadata, so the stored
  /// representation matches the mapped types.
  ///
  /// Only SQL dialects are handled; a document store has no collection table.
  /// Relationships with no owner id (an `@EmbeddedId` owner) are skipped.
  ///
  /// ### Parameters
  /// - [entity]: the just-written owner.
  /// {@endtemplate}
  Future<void> _syncElementCollections(T entity) async {
    if (!_dialect.isRelational()) return;

    final ownerIdColumn = _metadata.getIdColumn();
    if (ownerIdColumn == null) return;

    final ownerId = _metadata.readAttribute(entity, ownerIdColumn.getProperty());
    if (ownerId == null) return;

    final dialect = _dialect;
    final joinValue = _converters.toColumnValue(ownerIdColumn, ownerId);

    for (final relationship in _metadata.getRelationships()) {
      if (!relationship.isElementCollection()) continue;

      final table = dialect.escapeIdentifier(
        relationship.resolveCollectionTable(_metadata.getTableName()),
      );
      final joinColumn = dialect.escapeIdentifier(
        relationship.resolveJoinColumn(_metadata.getTableName(), ownerIdColumn.getName()),
      );
      final valueName = relationship.resolveValueColumn();
      final valueColumn = dialect.escapeIdentifier(valueName);
      final keyName = relationship.isMapCollection() ? relationship.resolveMapKeyColumn() : null;
      final keyColumn = keyName == null ? null : dialect.escapeIdentifier(keyName);

      await getActiveClient().execute(
        'DELETE FROM $table WHERE $joinColumn = ?',
        parameters: [joinValue],
      );

      final values = _metadata.readAttribute(entity, relationship.getProperty());
      final valueMetadata = ColumnMetadata(
        name: valueName,
        property: relationship.getProperty(),
        fieldType: relationship.getTargetEntity(),
      );

      if (values is Map && keyName != null && keyColumn != null) {
        final keyMetadata = ColumnMetadata(
          name: keyName,
          property: relationship.getProperty(),
          fieldType: relationship.getMapKeyType()!,
        );
        for (final entry in values.entries) {
          if (entry.key == null || entry.value == null) continue;
          await getActiveClient().execute(
            'INSERT INTO $table ($joinColumn, $keyColumn, $valueColumn) VALUES (?, ?, ?)',
            parameters: [
              joinValue,
              _converters.toColumnValue(keyMetadata, entry.key),
              _converters.toColumnValue(valueMetadata, entry.value),
            ],
          );
        }
        continue;
      }

      if (values is! Iterable) continue;

      for (final value in values) {
        if (value == null) continue;
        await getActiveClient().execute(
          'INSERT INTO $table ($joinColumn, $valueColumn) VALUES (?, ?)',
          parameters: [joinValue, _converters.toColumnValue(valueMetadata, value)],
        );
      }
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_element_collections}
  /// Deletes the collection-table rows of the owner identified by [id].
  ///
  /// Used by the hard-delete paths. Soft deletes keep the rows, because the
  /// owner still exists. Non-SQL dialects and entities with an `@EmbeddedId`
  /// (no single owner id column) are skipped.
  ///
  /// ### Parameters
  /// - [id]: the owner identifier.
  /// {@endtemplate}
  Future<void> _deleteElementCollectionsById(ID id) async {
    if (!_dialect.isRelational()) return;

    final ownerIdColumn = _metadata.getIdColumn();
    if (ownerIdColumn == null) return;

    final dialect = _dialect;
    final joinValue = _converters.toColumnValue(ownerIdColumn, id);

    for (final relationship in _metadata.getRelationships()) {
      if (!relationship.isElementCollection()) continue;

      final table = dialect.escapeIdentifier(
        relationship.resolveCollectionTable(_metadata.getTableName()),
      );
      final joinColumn = dialect.escapeIdentifier(
        relationship.resolveJoinColumn(_metadata.getTableName(), ownerIdColumn.getName()),
      );

      await getActiveClient().execute(
        'DELETE FROM $table WHERE $joinColumn = ?',
        parameters: [joinValue],
      );
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_sync_many_to_many}
  /// Replaces the join-table rows of every owning `@ManyToMany` of [entity].
  ///
  /// For each owning many-to-many relationship it deletes the owner's rows and
  /// inserts one row per non-null target id. The inverse side is not written:
  /// its rows are owned by the other entity.
  ///
  /// ### Parameters
  /// - [entity]: the just-written owner.
  /// {@endtemplate}
  Future<void> _syncManyToMany(T entity) async {
    if (!_dialect.isRelational()) return;

    final ownerIdColumn = _metadata.getIdColumn();
    if (ownerIdColumn == null) return;

    final ownerId = _metadata.readAttribute(entity, ownerIdColumn.getProperty());
    if (ownerId == null) return;

    final dialect = _dialect;
    final ownerValue = _converters.toColumnValue(ownerIdColumn, ownerId);

    for (final relationship in _metadata.getRelationships()) {
      if (relationship.isElementCollection() ||
          relationship.getType() != RelationshipType.manyToMany ||
          relationship.getMappedBy() != null) {
        continue;
      }

      final target = _dialect.getMetadataRegistry().getForType(relationship.getTargetEntity());
      final targetId = target.getIdColumn();
      if (targetId == null) continue;

      final table = dialect.escapeIdentifier(relationship.getJoinTable() ?? '${_snake(_metadata.getTableName())}_${_snake(target.getTableName())}');
      final ownerColumn = dialect.escapeIdentifier(relationship.getJoinColumn() ?? '${_snake(_metadata.getTableName())}_${ownerIdColumn.getName()}');
      final targetColumn = dialect.escapeIdentifier(relationship.getInverseJoinColumn() ?? '${_snake(target.getTableName())}_${targetId.getName()}');

      await getActiveClient().execute(
        'DELETE FROM $table WHERE $ownerColumn = ?',
        parameters: [ownerValue],
      );

      final values = _metadata.readAttribute(entity, relationship.getProperty());
      if (values is! Iterable) continue;

      for (final value in values) {
        if (value == null) continue;
        final targetValue = target.readAttribute(value, targetId.getProperty());
        if (targetValue == null) continue;

        await getActiveClient().execute(
          'INSERT INTO $table ($ownerColumn, $targetColumn) VALUES (?, ?)',
          parameters: [ownerValue, _converters.toColumnValue(targetId, targetValue)],
        );
      }
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_many_to_many}
  /// Deletes the join-table rows that reference the owner identified by [id].
  ///
  /// The column is the relation's join column on the owning side and its
  /// inverse join column on the inverse side, so deleting either endpoint
  /// clears the links.
  ///
  /// ### Parameters
  /// - [id]: the owner identifier.
  /// {@endtemplate}
  Future<void> _deleteManyToManyById(ID id) async {
    if (!_dialect.isRelational()) return;

    final ownerIdColumn = _metadata.getIdColumn();
    if (ownerIdColumn == null) return;

    final dialect = _dialect;
    final ownerValue = _converters.toColumnValue(ownerIdColumn, id);

    for (final relationship in _metadata.getRelationships()) {
      if (relationship.isElementCollection() || relationship.getType() != RelationshipType.manyToMany) continue;

      final target = _dialect.getMetadataRegistry().getForType(relationship.getTargetEntity());
      final targetId = target.getIdColumn();
      if (targetId == null) continue;

      final table = dialect.escapeIdentifier(
        relationship.getJoinTable() ?? '${_snake(_metadata.getTableName())}_${_snake(target.getTableName())}',
      );
      final column = dialect.escapeIdentifier(
        relationship.getMappedBy() != null
            ? relationship.getInverseJoinColumn() ?? '${_snake(_metadata.getTableName())}_${ownerIdColumn.getName()}'
            : relationship.getJoinColumn() ?? '${_snake(_metadata.getTableName())}_${ownerIdColumn.getName()}',
      );

      await getActiveClient().execute(
        'DELETE FROM $table WHERE $column = ?',
        parameters: [ownerValue],
      );
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_relationship_column_values}
  /// Resolves the values written to owning to-one foreign-key columns.
  ///
  /// For each [RelationshipColumnMetadata] of the entity, it reads the
  /// association property, takes the target entity's id, and converts it with
  /// the target id column's converter. The order matches
  /// [SqlDmlSupport], which appends these columns after the mapped ones.
  ///
  /// A relationship whose target has no id column is skipped, as is one whose
  /// resolved column name duplicates an explicitly mapped column. A `null`
  /// association yields a `null` parameter.
  ///
  /// ### Parameters
  /// - [entity]: the entity being written.
  ///
  /// ### Returns
  /// The converted foreign-key values, possibly empty.
  /// {@endtemplate}
  List<Object?> _relationshipColumnValues(T entity) {
    final registry = _dialect.getMetadataRegistry();
    final result = <Object?>[];

    for (final relationshipColumn in _metadata.getRelationshipColumns()) {
      final target = registry.getForType(relationshipColumn.getTargetEntity());
      final targetId = target.getIdColumn();
      if (targetId == null) continue;

      final name = relationshipColumn.resolveName(targetId.getName());
      if (_metadata.getColumnByName(name) != null) continue;

      final related = _metadata.readAttribute(entity, relationshipColumn.getProperty());
      final value = related == null ? null : target.readAttribute(related, targetId.getProperty());
      result.add(_converters.toColumnValue(targetId, value));
    }

    return result;
  }

  /// {@template jetleaf_data_abstract_crud_repository_update_by_embedded_id}
  /// Updates an entity whose identifier is an `@EmbeddedId` composite.
  ///
  /// The dialect's update builder assumes a single id column, so this path
  /// assembles the statement from the embedded key columns:
  /// - document: a filter matching every key column (plus the version) and a
  ///   `$set` of the update values;
  /// - SQL: `UPDATE <table> SET ... WHERE <key1> = ? AND <key2> = ?` with the
  ///   version predicate appended when the entity is versioned.
  ///
  /// ### Parameters
  /// - [entity]: the entity being updated.
  /// - [id]: the composite identifier.
  /// - [columns]: the update columns.
  /// - [values]: their converted values.
  /// - [version]: the version column, or `null`.
  /// - [previousVersion]: the version before the increment.
  ///
  /// ### Throws
  /// [OptimisticLockException] when a versioned write matches no row.
  /// {@endtemplate}
  Future<void> _updateByEmbeddedId(
    T entity,
    ID id,
    List<ColumnMetadata> columns,
    List<Object?> values,
    ColumnMetadata? version,
    int? previousVersion,
  ) async {
    if (_dialect is DocumentDialect) {
      final filter = <String, Object?>{
        for (final column in _idColumns()) column.getName(): _idColumnValue(id, column),
        if (version != null) version.getName(): previousVersion,
      };

      final affected = await getActiveClient().updateDocuments(
        _metadata.getTableName(),
        filter,
        {'\$set': Map<String, Object?>.from(_valuesMap(columns, values))},
      );
      if (affected == 0) {
        throw _optimisticLockFailure(id);
      }
      return;
    }

    final sqlDialect = _dialect;
    final parameters = <Object?>[...values, ..._embeddedIdValues(id)];
    if (version != null) parameters.add(previousVersion);

    final affected = await getActiveClient().execute(
      _embeddedIdStatement(
        sqlDialect,
        prefix: 'UPDATE ${sqlDialect.qualifiedTable(_metadata)} SET',
        assignments: [
          for (final column in columns) '${sqlDialect.escapeIdentifier(column.getName())} = ?',
        ],
        version: version,
      ),
      parameters: parameters,
    );
    if (affected == 0 && version != null) {
      throw _optimisticLockFailure(id);
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_embedded_id_statement}
  /// Builds an `UPDATE ... SET ...` or `DELETE FROM ...` statement whose
  /// predicate matches every embedded key column and, optionally, the version.
  ///
  /// ### Parameters
  /// - [dialect]: the SQL dialect; it escapes identifiers and may use
  ///   dollar-numbered placeholders.
  /// - [prefix]: the statement head, such as `UPDATE <table> SET`.
  /// - [assignments]: the `column = ?` fragments; empty for a delete.
  /// - [version]: the version column to add to the predicate, or `null`.
  ///
  /// ### Returns
  /// The statement with one `?` (or `$n`) per bound value, in parameter order:
  /// assignment values, key values, then the version.
  ///
  /// ### Notes
  /// Both the empty and non-empty assignment branches append the same `WHERE`
  /// clause; the split only distinguishes a delete (no assignments) from an
  /// update.
  /// {@endtemplate}
  String _embeddedIdStatement(
    DatabaseDialect dialect, {
    required String prefix,
    required List<String> assignments,
    ColumnMetadata? version,
  }) {
    final buffer = StringBuffer();
    if (assignments.isEmpty) {
      buffer.write(prefix);
    } else {
      buffer.write('$prefix ${assignments.join(', ')}');
    }

    final predicate = <String>[
      for (final column in _idColumns())
        '${dialect.escapeIdentifier(column.getName())} = ?',
      if (version != null)
        '${dialect.escapeIdentifier(version.getName())} = ?',
    ];

    buffer.write(' WHERE ${predicate.join(' AND ')}');

    var index = 0;
    return buffer.toString().replaceAllMapped(
      RegExp(r'\?'),
      (_) => dialect.getPlaceholder(index++),
    );
  }

  /// {@template jetleaf_data_abstract_crud_repository_optimistic_lock_failure}
  /// Builds the exception thrown when a versioned write matches no row.
  ///
  /// The message names the entity and id and states that the row changed
  /// concurrently or no longer exists.
  ///
  /// ### Parameters
  /// - [id]: the identifier of the entity that failed to update.
  ///
  /// ### Returns
  /// A ready-to-throw [OptimisticLockException].
  /// {@endtemplate}
  OptimisticLockException _optimisticLockFailure(Object? id) => OptimisticLockException('${_metadata.getSimpleName()}#$id could not be updated — the row was modified concurrently (or no longer exists)');

  @override
  Future<T?> findById(ID id) async {
    if (id == null) return null;

    final context = PersistenceContextHolder.getCurrent();
    if (context != null) {
      final existing = context.find(_metadata, id as Object);
      if (existing != null) return existing as T;
    }

    if (_metadata.hasEmbeddedId()) {
      final criteria = QueryCriteria.select(
        metadata: _metadata,
        predicate: _embeddedIdCriterion(id),
        values: _embeddedIdValues(id),
        limit: 1,
      );

      final rows = await _fetchRows(criteria);
      if (rows.isEmpty) return null;

      final entity = rows.first;
      context?.attachLoaded(_metadata, entity as Object);
      return entity;
    }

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

    final entity = rows.first;
    context?.attachLoaded(_metadata, entity as Object);
    return entity;
  }

  /// {@template jetleaf_data_abstract_crud_repository_get_reference_by_id}
  /// Returns a reference to the entity with [id] without loading its columns.
  ///
  /// Inside a persistence context the reference is cached and carries only the
  /// identifier; it is useful for assigning a foreign key. Outside one, this
  /// behaves like [findById] and throws [EntityNotFoundException] when absent.
  ///
  /// ### Parameters
  /// - [id]: the identifier of the referenced entity.
  ///
  /// ### Returns
  /// The cached or lazily resolved entity reference.
  ///
  /// ### Throws
  /// [EntityNotFoundException] when no row exists and no context can provide
  /// a reference.
  ///
  /// ### Notes
  /// Entities with an `@EmbeddedId` skip the reference path and are always
  /// loaded, because the context keys references by a single id value.
  /// {@endtemplate}
  Future<T> getReferenceById(ID id) async {
    final context = PersistenceContextHolder.getCurrent();
    if (context != null && !_metadata.hasEmbeddedId()) {
      final existing = context.find(_metadata, id as Object);
      if (existing != null) return existing as T;
      return context.getReference<T>(_metadata, id as Object);
    }

    final loaded = await findById(id);
    if (loaded == null) {
      throw EntityNotFoundException(
        '${_metadata.getSimpleName()}#$id was not found',
        entityType: T,
        id: id,
      );
    }
    return loaded;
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
          operator_: value == null ? PartOperator.isNull : PartOperator.equals,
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

    if (_metadata.hasEmbeddedId()) {
      final parts = <Part>[];
      final values = <Object?>[];
      for (final id in idList) {
        for (final column in _idColumns()) {
          parts.add(Part(property: column.getName(), operator_: PartOperator.equals));
          values.add(_idColumnValue(id, column));
        }
      }

      final criteria = QueryCriteria.select(
        metadata: _metadata,
        predicate: CompositeCriterion.or([
          for (var i = 0; i < idList.length; i++) ...[
            CompositeCriterion.and(parts.sublist(
              i * _idColumns().length,
              (i + 1) * _idColumns().length,
            ).map(PartCriterion.new).toList())
          ],
        ]),
        values: values,
      );

      return _fetchRows(criteria);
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
    final context = PersistenceContextHolder.getCurrent();
    if (context != null) {
      context.registerRemoved(_metadata, entity as Object);
      return;
    }

    await _delete(entity);
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete}
  /// Deletes [entity] at once, without going through a persistence context.
  ///
  /// It is the immediate form used by [delete] when no context is active and
  /// by flush. The identifier is required: a missing id throws
  /// [EntityMappingException].
  ///
  /// ### Parameters
  /// - [entity]: the entity to remove; its id selects the row or document.
  ///
  /// ### Behavior
  /// - Soft-deleted entities write the configured flag instead of removing
  ///   the row ([_softDelete]).
  /// - `@EmbeddedId` entities use [_deleteByEmbeddedId].
  /// - Document dialects delete by id filter, SQL dialects execute the delete
  ///   statement.
  /// - A versioned delete that matches no row throws [OptimisticLockException].
  /// - `@PreRemove` runs before the write and `@PostRemove` after it.
  /// {@endtemplate}
  Future<void> _delete(T entity) async {
    final id = readId(entity);
    if (id == null) {
      throw EntityMappingException(
        'Cannot delete ${_metadata.getSimpleName()} without an identifier',
        entityType: T,
      );
    }

    final version = _metadata.getVersionColumn();
    final rawVersion = version != null ? _metadata.readAttribute(entity, version.getProperty()) : null;

    await _invokeLifecycle(LifecycleEvent.preRemove, entity);

    if (_metadata.isSoftDeleteEnabled()) {
      await _softDelete(entity, id, rawVersion);
      await _invokeLifecycle(LifecycleEvent.postRemove, entity);
      return;
    }

    if (_metadata.hasEmbeddedId()) {
      await _deleteByEmbeddedId(id, rawVersion);
      await _deleteElementCollectionsById(id);
      await _deleteManyToManyById(id);
      await _invokeLifecycle(LifecycleEvent.postRemove, entity);
      return;
    }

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

      await _deleteElementCollectionsById(id);
      await _deleteManyToManyById(id);
      await _invokeLifecycle(LifecycleEvent.postRemove, entity);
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

    await _deleteElementCollectionsById(id);
    await _deleteManyToManyById(id);
    await _invokeLifecycle(LifecycleEvent.postRemove, entity);
  }

  /// {@template jetleaf_data_abstract_crud_repository_soft_delete}
  /// Soft-deletes [entity] by writing the configured flag instead of removing
  /// the row.
  ///
  /// The entity's flag field is updated in memory and the stored column is set
  /// to `EntityMetadata.getSoftDeleteDeletedValue()`. The identifier predicate
  /// (and the version predicate, when the entity is versioned) selects the row.
  ///
  /// ### Parameters
  /// - [entity]: the entity to mark deleted.
  /// - [id]: its identifier.
  /// - [rawVersion]: the version read before the write, or `null`.
  ///
  /// ### Notes
  /// The in-memory field is updated first, then [_softDeleteById] performs the
  /// write and the optimistic-lock check.
  /// {@endtemplate}
  Future<void> _softDelete(T entity, ID id, Object? rawVersion) async {
    final column = _metadata.getSoftDeleteColumn()!;
    final deletedValue = _metadata.getSoftDeleteDeletedValue();
    _metadata.writeAttribute(entity, column.getProperty(), deletedValue);
    await _softDeleteById(id, rawVersion);
  }

  /// {@template jetleaf_data_abstract_crud_repository_soft_delete_by_id}
  /// Writes the soft-delete flag for the row identified by [id].
  ///
  /// The deleted value is converted to its column representation and written
  /// with an id predicate, plus the version predicate when [rawVersion] is set.
  /// Document stores use `updateDocuments` with a `$set`; SQL stores build an
  /// `UPDATE` through [_embeddedIdStatement], which also covers composite keys.
  ///
  /// ### Parameters
  /// - [id]: the identifier of the row to flag.
  /// - [rawVersion]: the expected version, or `null` to skip the check.
  ///
  /// ### Throws
  /// [OptimisticLockException] when [rawVersion] is set and no row matched.
  /// {@endtemplate}
  Future<void> _softDeleteById(ID id, Object? rawVersion) async {
    final column = _metadata.getSoftDeleteColumn()!;
    final value = _converters.toColumnValue(column, _metadata.getSoftDeleteDeletedValue());

    if (_dialect is DocumentDialect) {
      final version = _metadata.getVersionColumn();
      final filter = <String, Object?>{
        for (final key in _idColumns()) key.getName(): _idColumnValue(id, key),
        if (version != null) version.getName(): ?rawVersion,
      };

      final affected = await getActiveClient().updateDocuments(
        _metadata.getTableName(),
        filter,
        {'\$set': {column.getName(): value}},
      );
      if (affected == 0 && rawVersion != null) {
        throw _optimisticLockFailure(id);
      }
      return;
    }

    final sqlDialect = _dialect;
    final parameters = <Object?>[
      value,
      ..._embeddedIdValues(id),
      ?rawVersion,
    ];

    final affected = await getActiveClient().execute(
      _embeddedIdStatement(
        sqlDialect,
        prefix: 'UPDATE ${sqlDialect.qualifiedTable(_metadata)} SET',
        assignments: ['${sqlDialect.escapeIdentifier(column.getName())} = ?'],
        version: rawVersion != null ? _metadata.getVersionColumn() : null,
      ),
      parameters: parameters,
    );
    if (affected == 0 && rawVersion != null) {
      throw _optimisticLockFailure(id);
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_by_embedded_id}
  /// Deletes one entity addressed by an `@EmbeddedId` composite key.
  ///
  /// Document stores delete by a filter of every key column (plus the version
  /// when present); SQL stores build a `DELETE` through
  /// [_embeddedIdStatement].
  ///
  /// ### Parameters
  /// - [id]: the composite identifier.
  /// - [rawVersion]: the expected version, or `null` to skip the check.
  ///
  /// ### Throws
  /// [OptimisticLockException] when a versioned delete matches no row.
  /// {@endtemplate}
  Future<void> _deleteByEmbeddedId(ID id, Object? rawVersion) async {
    if (_dialect is DocumentDialect) {
      final version = _metadata.getVersionColumn();
      final filter = <String, Object?>{
        for (final column in _idColumns()) column.getName(): _idColumnValue(id, column),
        if (version != null) version.getName(): ?rawVersion,
      };
      final affected = await getActiveClient().deleteDocuments(_metadata.getTableName(), filter);
      if (affected == 0 && rawVersion != null) {
        throw _optimisticLockFailure(id);
      }
      return;
    }

    final sqlDialect = _dialect;
    final parameters = <Object?>[
      ..._embeddedIdValues(id),
      ?rawVersion,
    ];

    final affected = await getActiveClient().execute(
      _embeddedIdStatement(
        sqlDialect,
        prefix: 'DELETE FROM ${sqlDialect.qualifiedTable(_metadata)}',
        assignments: const [],
        version: rawVersion != null ? _metadata.getVersionColumn() : null,
      ),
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

  /// {@template jetleaf_data_abstract_crud_repository_delete_all_records}
  /// Deletes every row or document.
  ///
  /// A document store issues a delete with an empty filter; SQL issues
  /// `DELETE FROM <qualified table>`.
  ///
  /// **Warning:** it is destructive and not reversible, and it does not go
  /// through per-entity checks.
  ///
  /// ### Behavior
  /// It bypasses lifecycle callbacks, soft deletes and optimistic locking; it
  /// is the bulk form behind `deleteAll()` with no argument.
  /// {@endtemplate}
  Future<void> deleteAllRecords() async {
    if (_dialect.isRelational()) {
      final dialect = _dialect;
      for (final relationship in _metadata.getRelationships()) {
        if (!relationship.isElementCollection()) continue;
        await getActiveClient().execute('DELETE FROM ${dialect.escapeIdentifier(relationship.resolveCollectionTable(_metadata.getTableName()))}');
      }

      for (final relationship in _metadata.getRelationships()) {
        if (relationship.isElementCollection() || relationship.getType() != RelationshipType.manyToMany) continue;
        final target = _dialect.getMetadataRegistry().getForType(relationship.getTargetEntity());
        final targetId = target.getIdColumn();
        if (targetId == null) continue;
        final joinTable = relationship.getJoinTable() ?? '${_snake(_metadata.getTableName())}_${_snake(target.getTableName())}';
        await getActiveClient().execute('DELETE FROM ${dialect.escapeIdentifier(joinTable)}');
      }
    }

    if (_dialect is DocumentDialect) {
      await getActiveClient().deleteDocuments(_metadata.getTableName(), {});
      return;
    }

    await getActiveClient().execute('DELETE FROM ${_dialect.qualifiedTable(_metadata)}');
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_all_by_ids}
  /// Deletes the given identifiers in one statement.
  ///
  /// - Document: a delete with an `{<id>: {$in: [...]}}` filter.
  /// - SQL: `DELETE ... WHERE <id> IN (?, ...)`, with the placeholders
  ///   rewritten to `$n` for dollar-numbered dialects.
  ///
  /// The caller must pass a non-empty list, and the entity must have an id
  /// column - it is dereferenced with `!`.
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to remove; must not be empty.
  ///
  /// ### Behavior
  /// For an `@EmbeddedId` entity each id is handled separately, honoring soft
  /// deletes; otherwise one bulk statement is issued, which bypasses lifecycle
  /// callbacks and soft deletes.
  /// {@endtemplate}
  Future<void> _deleteAllByIds(List<ID> ids) async {
    if (_metadata.hasEmbeddedId()) {
      for (final id in ids) {
        if (_metadata.isSoftDeleteEnabled()) {
          await _softDeleteById(id, null);
        } else {
          await _deleteByEmbeddedId(id, null);
        }
      }
      return;
    }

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
    final sqlDialect = _dialect;
    final qualified = sqlDialect.qualifiedTable(_metadata);
    final idRef = sqlDialect.escapeIdentifier(idColumn.getName());
    final parameters = ids.map((id) => _converters.toColumn(id, getIdColumnFieldType())).toList();

    final placeholders = [
      for (var i = 0; i < ids.length; i++) sqlDialect.getPlaceholder(i),
    ].join(', ');
    final statement = 'DELETE FROM $qualified WHERE $idRef IN ($placeholders)';

    await getActiveClient().execute(statement, parameters: parameters);

    if (!_metadata.isSoftDeleteEnabled()) {
      for (final id in ids) {
        await _deleteElementCollectionsById(id);
        await _deleteManyToManyById(id);
      }
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_values_map}
  /// Pairs column names with values by position.
  ///
  /// Iterates up to the shorter list, so mismatched lengths are tolerated
  /// rather than throwing. Used to turn parallel column/value lists into the
  /// map a document insert expects.
  ///
  /// ### Parameters
  /// - [columns]: the column metadata, in statement order.
  /// - [values]: the converted values, in the same order.
  ///
  /// ### Returns
  /// A map from column name to value. A duplicate column name keeps the last
  /// value.
  /// {@endtemplate}
  Map<String, Object?> _valuesMap(List<ColumnMetadata> columns, List<Object?> values) {
    final map = <String, Object?>{};
    for (var i = 0; i < columns.length && i < values.length; i++) {
      map[columns[i].getName()] = values[i];
    }

    return map;
  }

  /// {@template jetleaf_data_abstract_crud_repository_stamp_auditing}
  /// Fills the auditing columns of [entity] before it is written.
  ///
  /// - `@CreatedDate`: on insert, only when currently null.
  /// - `@LastModifiedDate`: always.
  /// - `@CreatedBy`: on insert, only when null and an [AuditorAware] is set.
  /// - `@LastModifiedBy`: always, when an [AuditorAware] is set.
  /// - `@DataVersion`: on insert, initialized to `0` when null.
  ///
  /// [isNew] selects the insert-only rules.
  ///
  /// ### Parameters
  /// - [entity]: the entity whose auditing fields are stamped.
  /// - [isNew]: `true` for an insert, `false` for an update.
  ///
  /// ### Notes
  /// The auditor is read asynchronously and only once per call; a `null`
  /// auditor leaves the by-columns untouched.
  /// {@endtemplate}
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

  /// {@template jetleaf_data_abstract_crud_repository_hydrate_generated_id}
  /// Copies a generated id from [row] into [entity].
  ///
  /// It looks for the id column's name, then `id`, then `_id`, converts the
  /// value to the id field type and writes it through the metadata. Missing
  /// values are ignored.
  ///
  /// ### Parameters
  /// - [entity]: the inserted entity, mutated in place.
  /// - [row]: the row or document returned by the driver.
  ///
  /// ### Notes
  /// The fallback to `id` / `_id` covers drivers that return the generated key
  /// under a generic name. A `null` candidate leaves the entity unchanged.
  /// {@endtemplate}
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

  /// {@template jetleaf_data_abstract_crud_repository_column_value}
  /// Converts [value] to its column representation for [fieldType].
  ///
  /// Returns `null` unchanged; otherwise delegates to the converter registry.
  ///
  /// ### Parameters
  /// - [value]: the field value, possibly `null`.
  /// - [fieldType]: the declared Dart type of the field.
  ///
  /// ### Returns
  /// The converted value, or `null`.
  /// {@endtemplate}
  Object? _columnValue(Object? value, Type fieldType) => value == null ? null : _converters.toColumn(value, fieldType);

  /// {@template jetleaf_data_abstract_crud_repository_convert_id_value}
  /// Coerces a generated id to the id field type.
  ///
  /// A `String` generated for an `int` field is parsed; if it is not numeric it
  /// is returned unchanged. Every other combination is returned unchanged.
  ///
  /// ### Parameters
  /// - [generated]: the raw generated value.
  /// - [fieldType]: the declared type of the id field.
  ///
  /// ### Returns
  /// The coerced value, or [generated] when no coercion applies.
  /// {@endtemplate}
  Object? _convertIdValue(Object generated, Type fieldType) {
    if (fieldType == int && generated is String) {
      return int.tryParse(generated) ?? generated;
    }

    return generated;
  }

  // =========================================================================
  // ID generators
  // =========================================================================

  /// {@template jetleaf_data_abstract_crud_repository_random}
  /// Secure random source for the snowflake shard.
  ///
  /// It is process-wide and shared by every repository instance, so the
  /// 10-bit shard differs between generated ids.
  /// {@endtemplate}
  static final Random _random = Random.secure();

  /// {@template jetleaf_data_abstract_crud_repository_snowflake_sequence}
  /// Last sequence used by [_snowflake], masked to 12 bits.
  ///
  /// It is mutable static state: the counter wraps every 4096 ids and is only
  /// guaranteed within one isolate.
  /// {@endtemplate}
  static int _snowflakeSequence = 0;

  /// {@template jetleaf_data_abstract_crud_repository_snowflake}
  /// Generates a snowflake identifier.
  ///
  /// The layout is a millisecond timestamp shifted 22 bits, a random 10-bit
  /// shard shifted 12, and a 12-bit per-millisecond sequence. It returns an
  /// `int` and is not guaranteed to be unique across isolates, since the
  /// sequence is process-global but the shard is random.
  ///
  /// ### Returns
  /// A 64-bit-ish integer id, monotonically increasing within a millisecond
  /// until the 12-bit sequence wraps.
  /// {@endtemplate}
  int _snowflake() {
    final millis = DateTime.now().millisecondsSinceEpoch;
    _snowflakeSequence = (_snowflakeSequence + 1) & 0xfff;
    final shard = _random.nextInt(1024);

    return (millis << 22) | (shard << 12) | _snowflakeSequence;
  }
}
/// {@template jetleaf_data_abstract_crud_repository_apply_soft_delete_filter}
/// Adds the soft-delete filter to [criteria] when [metadata] uses it.
///
/// Active rows match the configured active value with `=` (or `IS NULL` when
/// that value is `null`), combined with the criteria's own predicate through
/// `AND`. The filter applies to reads and counts, so a soft-deleted row is
/// invisible to `findById`, `findAll` and derived selects.
///
/// ### Parameters
/// - [metadata]: the queried entity's metadata.
/// - [converters]: used to convert the active value to its column form.
/// - [criteria]: the criteria to extend.
///
/// ### Returns
/// [criteria] unchanged when soft deletes are disabled, otherwise a copy with
/// the extra predicate and, when the active value is non-null, its bound
/// parameter.
/// {@endtemplate}
QueryCriteria _applySoftDeleteFilter(EntityMetadata<dynamic> metadata, TypeConverterRegistry converters, QueryCriteria criteria) {
  if (!metadata.isSoftDeleteEnabled()) {
    return criteria;
  }

  final column = metadata.getSoftDeleteColumn()!;
  final active = metadata.getSoftDeleteActiveValue();
  final part = active == null
    ? Part(property: column.getName(), operator_: PartOperator.isNull)
    : Part(property: column.getName(), operator_: PartOperator.equals);

  final existing = criteria.getPredicate();
  final predicate = existing == null
    ? PartCriterion(part)
    : CompositeCriterion.and([existing, PartCriterion(part)]);
  final values = active == null
    ? criteria.getValues()
    : [...criteria.getValues(), converters.toColumnValue(column, active)];

  return criteria.copyWith(predicate: predicate, values: values);
}

/// Writes the pending inserts, dirty entities and removals of [metadata]
/// through [repository].
///
/// Runs collection-change processing first, then each write phase, marking
/// entries in [context] as done. Domain events and collection tables are
/// synchronized after each write, exactly like a direct `save`.
///
/// It is generic over the repository's entity and id types so the same logic
/// serves the repository that received the original `save` and the temporary
/// repositories created by `flush` for cascaded entity types.
///
/// ### Parameters
/// - [repository]: the repository bound to [metadata].
/// - [context]: the active persistence context.
/// - [metadata]: the entity type being flushed.
Future<void> _flushMetadataOn<E, I>(
  AbstractCrudRepository<E, I> repository,
  ConfigurablePersistenceContext context,
  EntityMetadata<dynamic> metadata,
) async {
  context.processCollectionChanges(metadata);

  for (final entity in context.getPendingInserts(metadata)) {
    final inserted = entity as E;
    await repository._insert(inserted);
    await repository._syncElementCollections(inserted);
    await repository._syncManyToMany(inserted);
    await repository._publishDomainEvents(inserted);
    context.markInserted(entity);
  }

  for (final entity in context.getDirtyEntities(metadata)) {
    final id = repository.readId(entity as E);
    if (id != null) {
      final updated = entity as E;
      await repository._update(updated, id);
      await repository._syncElementCollections(updated);
      await repository._syncManyToMany(updated);
      await repository._publishDomainEvents(updated);
      context.markUpdated(entity);
    }
  }

  for (final entity in context.getRemovedEntities(metadata)) {
    await repository._delete(entity as E);
    context.markDeleted(entity);
  }
}