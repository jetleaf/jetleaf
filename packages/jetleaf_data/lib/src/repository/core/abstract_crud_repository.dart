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

  /// {@template jetleaf_data_abstract_crud_repository_write_scope_sequence}
  /// Monotonic counter used to give each savepoint a unique name.
  ///
  /// A savepoint name only has to be unique within one transaction; combining
  /// this counter with the clock keeps it unique across concurrent zones too.
  /// {@endtemplate}
  static int _writeScopeSequence = 0;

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
      final registry = _dialect.getMetadataRegistry();

      // Collection deltas are computed and acknowledged once, before any
      // write, so the children they register are part of this same flush.
      final changes = context.processCollectionChanges();

      AbstractCrudRepository<dynamic, dynamic> repositoryFor(EntityMetadata<dynamic> metadata) =>
          metadata.getEntityType() == _metadata.getEntityType()
              ? this
              : _repositoryFor(metadata);

      // 1. Inserts in dependency order: a to-one target and a to-many owner
      //    are written before the entities that point at them.
      final inserted = <Object>[];
      for (final entity in _orderPendingInserts(context, registry)) {
        final metadata = registry.getForType(entity.runtimeType);
        await repositoryFor(metadata)._insertEntity(entity);
        inserted.add(entity);
      }

      // 2. Updates, including children whose foreign key was rewritten by a
      //    collection change and entities explicitly saved as a merge.
      for (final entity in context.getDirtyEntities()) {
        final metadata = registry.getForType(entity.runtimeType);
        final repository = repositoryFor(metadata);
        final id = repository.readId(entity);
        if (id == null) continue;
        await repository._updateEntity(entity, id);
      }

      // 3. Collection tables. Inserted owners get their full rows; changes on
      //    managed owners are applied as deltas only.
      for (final entity in inserted) {
        final metadata = registry.getForType(entity.runtimeType);
        final repository = repositoryFor(metadata);
        await repository._syncElementCollections(entity);
        await repository._syncManyToMany(entity);
      }

      for (final change in changes) {
        final owner = change.getOwner();
        if (context.getState(owner) == EntityState.removed) continue;

        final repository = repositoryFor(change.getOwnerMetadata());
        if (change.getRelationship().isElementCollection()) {
          await repository._syncElementCollectionChange(change);
        } else if (repository._isJoinTable(change.getRelationship())) {
          await repository._syncJoinTableChange(change);
        }
      }

      // 4. Removals last, children before the parents they point at.
      for (final entity in _orderRemovals(context, registry)) {
        final metadata = registry.getForType(entity.runtimeType);
        await repositoryFor(metadata)._deleteEntity(entity);
      }
    } finally {
      context.endFlush();
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_insert_entity}
  /// Inserts one entity tracked by the persistence context and acknowledges it.
  ///
  /// The row is written with [_insert], domain events are published and the
  /// context is told with `markInserted`, which captures the snapshot and
  /// applies foreign-key links that waited for this identifier.
  ///
  /// ### Parameters
  /// - [entity]: the pending entity; it is mutated with generated values.
  /// {@endtemplate}
  Future<void> _insertEntity(Object entity) async {
    final inserted = await _insert(entity as T);
    await _publishDomainEvents(inserted);
    PersistenceContextHolder.getCurrent()?.markInserted(entity);
  }

  /// {@template jetleaf_data_abstract_crud_repository_update_entity}
  /// Updates one entity tracked by the persistence context and acknowledges it.
  ///
  /// The row is written with [_update], domain events are published and the
  /// context is told with `markUpdated`, which recaptures the snapshot and
  /// clears the forced-update flag.
  ///
  /// ### Parameters
  /// - [entity]: the dirty entity.
  /// - [id]: its identifier.
  /// {@endtemplate}
  Future<void> _updateEntity(Object entity, Object id) async {
    final updated = await _update(entity as T, id as ID);
    await _publishDomainEvents(updated);
    PersistenceContextHolder.getCurrent()?.markUpdated(entity);
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_entity}
  /// Deletes one entity tracked by the persistence context and drops its entry.
  ///
  /// The row, its element-collection rows and its join-table rows are removed
  /// with [_delete], then the context forgets the entity with `markDeleted`.
  ///
  /// ### Parameters
  /// - [entity]: the removed entity.
  /// {@endtemplate}
  Future<void> _deleteEntity(Object entity) async {
    // A transient entity registered and removed before it was inserted has no
    // row to delete; drop it from the context instead of failing the flush.
    if (readId(entity as T) == null) {
      PersistenceContextHolder.getCurrent()?.markDeleted(entity);
      return;
    }
    await _delete(entity as T);
    PersistenceContextHolder.getCurrent()?.markDeleted(entity);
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

  /// {@template jetleaf_data_abstract_crud_repository_hierarchy_write_plan}
  /// Builds the table write plan for [T] when it uses joined or table-per-class
  /// inheritance, or returns `null` for a flat or single-table entity.
  ///
  /// The plan is engine-neutral: it names the physical tables, the columns each
  /// table owns, where the shared identifier and version live, and in which
  /// order to write or remove them. Only the two strategies that spread one
  /// entity over several tables need it; a single-table hierarchy shares the
  /// ordinary write path.
  ///
  /// ### Returns
  /// A [HierarchyWritePlan], or `null` when the entity is not a multi-table
  /// hierarchy or uses an `@EmbeddedId`.
  /// {@endtemplate}
  HierarchyWritePlan? _hierarchyWritePlan() {
    final strategy = _metadata.getInheritanceStrategy();
    if (strategy != InheritanceType.joined && strategy != InheritanceType.tablePerClass) {
      return null;
    }
    if (_metadata.hasEmbeddedId()) return null;

    return HierarchyWritePlan.build(
      _metadata,
      _dialect.getMetadataRegistry(),
      hierarchy: resolveInheritanceHierarchy(_metadata),
    );
  }

  /// {@template jetleaf_data_abstract_crud_repository_run_in_write_scope}
  /// Runs [body] atomically over [client].
  ///
  /// Inside an ambient transaction the statements already share one transaction,
  /// so a savepoint is used when the driver supports them and the body is run
  /// directly otherwise. Outside a transaction a transaction is opened and
  /// committed around the body. Any error rolls the whole group back, so a
  /// failed hierarchy write never leaves half an entity behind.
  ///
  /// ### Parameters
  /// - [client]: the active client.
  /// - [body]: the statements to run as one unit.
  /// {@endtemplate}
  Future<void> _runInWriteScope(DatabaseClient client, Future<void> Function() body) async {
    if (ZoneTransactionHolder.getCurrent() != null) {
      if (!client.supportsSavepoints()) {
        await body();
        return;
      }

      final savepoint = 'jl_write_${DateTime.now().microsecondsSinceEpoch}_${_writeScopeSequence++}';
      await client.createSavepoint(savepoint);
      try {
        await body();
        await client.releaseSavepoint(savepoint);
      } catch (_) {
        await client.rollbackToSavepoint(savepoint);
        rethrow;
      }
      return;
    }

    await client.beginTransaction();
    try {
      await body();
      await client.commitTransaction();
    } catch (_) {
      await client.rollbackTransaction();
      rethrow;
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_insert_values_for}
  /// Converts the insert columns of [table] to bind values.
  ///
  /// Mapped columns read the entity attribute, association columns read the
  /// target identifier, and the discriminator binds its literal - only in the
  /// table that physically stores it.
  ///
  /// ### Parameters
  /// - [entity]: the entity being written.
  /// - [table]: the hierarchy table being written.
  /// - [plan]: the plan, for the discriminator.
  ///
  /// ### Returns
  /// One value per [HierarchyWriteTable.getInsertColumns] entry, in order.
  /// {@endtemplate}
  List<Object?> _insertValuesFor(T entity, HierarchyWriteTable table, HierarchyWritePlan plan) {
    final values = <Object?>[];
    final discriminator = plan.getDiscriminatorColumn();

    for (final column in table.getInsertColumns()) {
      if (table.ownsDiscriminator() &&
          discriminator != null &&
          column.getName() == discriminator) {
        values.add(plan.getDiscriminatorValue());
        continue;
      }

      if (table.isRelationshipColumn(column)) {
        values.add(_relationshipColumnValue(entity, column));
        continue;
      }

      values.add(_converters.toColumnValue(
        column,
        _metadata.readAttribute(entity, column.getProperty()),
      ));
    }

    return values;
  }

  /// {@template jetleaf_data_abstract_crud_repository_update_values_for}
  /// Converts the update columns of [table] to bind values.
  ///
  /// Unlike an insert it never adds the discriminator: the concrete type of a
  /// row does not change on update.
  ///
  /// ### Parameters
  /// - [entity]: the entity being updated.
  /// - [table]: the hierarchy table being updated.
  ///
  /// ### Returns
  /// One value per [HierarchyWriteTable.getUpdateColumns] entry, in order.
  /// {@endtemplate}
  List<Object?> _updateValuesFor(T entity, HierarchyWriteTable table) => [
    for (final column in table.getUpdateColumns())
      if (table.isRelationshipColumn(column))
        _relationshipColumnValue(entity, column)
      else
        _converters.toColumnValue(
          column,
          _metadata.readAttribute(entity, column.getProperty()),
        ),
  ];

  /// {@template jetleaf_data_abstract_crud_repository_relationship_column_value}
  /// Resolves the identifier value of an association foreign-key [column].
  ///
  /// It finds the relationship column with the same property, reads the
  /// associated entity, then reads its identifier. A missing relationship, a
  /// `null` association or a target without an id column yields `null`.
  ///
  /// ### Parameters
  /// - [entity]: the entity being written.
  /// - [column]: the association foreign-key column.
  ///
  /// ### Returns
  /// The converted identifier value, or `null`.
  /// {@endtemplate}
  Object? _relationshipColumnValue(T entity, ColumnMetadata column) {
    RelationshipColumnMetadata? relationshipColumn;
    for (final candidate in _metadata.getRelationshipColumns()) {
      if (candidate.getProperty() == column.getProperty()) {
        relationshipColumn = candidate;
        break;
      }
    }
    if (relationshipColumn == null) return null;

    final target = _dialect.getMetadataRegistry().getForType(relationshipColumn.getTargetEntity());
    final targetId = target.getIdColumn();
    if (targetId == null) return null;

    final related = _metadata.readAttribute(entity, relationshipColumn.getProperty());
    final value = related == null ? null : target.readAttribute(related, targetId.getProperty());
    return _converters.toColumnValue(targetId, value);
  }

  /// {@template jetleaf_data_abstract_crud_repository_insert_hierarchy}
  /// Writes one entity of a joined or table-per-class hierarchy.
  ///
  /// Every table of [HierarchyWritePlan.getInsertTables] receives one
  /// `INSERT`, in plan order. A joined hierarchy therefore writes root first
  /// and then each subclass table reusing the identifier generated for the
  /// root; table-per-class writes only the concrete table. The whole set runs
  /// in one write scope, so a failure leaves no partial entity.
  ///
  /// A database-generated identifier is hydrated from the first table's
  /// `RETURNING` row (or `lastInsertId`), before later tables bind it.
  ///
  /// ### Parameters
  /// - [entity]: the entity to insert; mutated with the generated id.
  /// - [plan]: the table layout.
  /// - [idColumn]: the identifier column, or `null`.
  ///
  /// ### Returns
  /// The same instance.
  /// {@endtemplate}
  Future<T> _insertHierarchy(T entity, HierarchyWritePlan plan, ColumnMetadata? idColumn) async {
    final client = getActiveClient();
    final dialect = _dialect;
    final returning = dialect.supportsReturning();
    final tables = plan.getInsertTables();

    await _runInWriteScope(client, () async {
      for (var index = 0; index < tables.length; index++) {
        final table = tables[index];
        final columns = table.getInsertColumns();
        final values = _insertValuesFor(entity, table, plan);
        final sql = dialect.buildInsertQueryFor(
          _metadata,
          columns,
          tableOverride: table.getTableName(),
        );

        if (returning) {
          final result = await client.query(sql, parameters: values);
          if (index == 0 && idColumn != null) {
            if (result.getRows().isNotEmpty) {
              _hydrateGeneratedId(entity, result.getRows().first);
            } else if (idColumn.isDatabaseGenerated()) {
              final generated = await client.lastInsertId();
              if (generated != null) {
                _metadata.writeAttribute(
                  entity,
                  idColumn.getProperty(),
                  _convertIdValue(generated, idColumn.getFieldType()),
                );
              }
            }
          }
          continue;
        }

        await client.execute(sql, parameters: values);
        if (index == 0 && idColumn != null && idColumn.isDatabaseGenerated()) {
          final generated = await client.lastInsertId();
          if (generated != null) {
            _metadata.writeAttribute(
              entity,
              idColumn.getProperty(),
              _convertIdValue(generated, idColumn.getFieldType()),
            );
          }
        }
      }
    });

    await _invokeLifecycle(LifecycleEvent.postPersist, entity);
    return entity;
  }

  /// {@template jetleaf_data_abstract_crud_repository_update_hierarchy}
  /// Updates one entity of a joined or table-per-class hierarchy.
  ///
  /// Update columns are grouped by owning table and each table receives its own
  /// `UPDATE`. The version predicate is added only on the table that owns the
  /// version column, so optimistic locking keeps its meaning without
  /// predicating a table that has no such column. All statements run in one
  /// write scope.
  ///
  /// ### Parameters
  /// - [entity]: the entity to update.
  /// - [id]: the identifier selecting the row.
  /// - [plan]: the table layout.
  /// - [version]: the version column, or `null`.
  /// - [previousVersion]: the version before the increment.
  ///
  /// ### Throws
  /// [OptimisticLockException] when the version predicate matches no row.
  /// {@endtemplate}
  Future<void> _updateHierarchy(
    T entity,
    ID id,
    HierarchyWritePlan plan,
    ColumnMetadata? version,
    int? previousVersion,
  ) async {
    final client = getActiveClient();
    final idValue = _converters.toColumn(id, getIdColumnFieldType());

    await _runInWriteScope(client, () async {
      for (final table in plan.getUpdateTables()) {
        final columns = table.getUpdateColumns();
        if (columns.isEmpty) continue;

        final parameters = <Object?>[
          ..._updateValuesFor(entity, table),
          idValue,
          if (table.ownsVersion() && version != null) previousVersion,
        ];

        final affected = await client.execute(
          _dialect.buildUpdateQueryFor(
            _metadata,
            columns,
            whereColumns: table.getWhereColumns(),
            tableOverride: table.getTableName(),
          ),
          parameters: parameters,
        );

        if (affected == 0 && version != null && table.ownsVersion()) {
          throw _optimisticLockFailure(id);
        }
      }
    });
  }

  /// {@template jetleaf_data_abstract_crud_repository_soft_delete_hierarchy}
  /// Writes the soft-delete flag on the tables that physically store it.
  ///
  /// The ownership rules are the same as for a hard delete: a joined hierarchy
  /// flags the table that declares the column, while a table-per-class fan-out
  /// flags every complete table. The in-memory field is updated first, then the
  /// statements run in one write scope with the version predicate on the
  /// owning table.
  ///
  /// ### Parameters
  /// - [entity]: the entity to mark deleted.
  /// - [id]: its identifier.
  /// - [rawVersion]: the expected version, or `null`.
  /// - [plan]: the table layout.
  ///
  /// ### Throws
  /// [OptimisticLockException] when a versioned write matches no row.
  /// {@endtemplate}
  Future<void> _softDeleteHierarchy(
    T entity,
    ID id,
    Object? rawVersion,
    HierarchyWritePlan plan,
  ) async {
    final column = _metadata.getSoftDeleteColumn()!;
    _metadata.writeAttribute(entity, column.getProperty(), _metadata.getSoftDeleteDeletedValue());
    final value = _converters.toColumnValue(column, _metadata.getSoftDeleteDeletedValue());
    final version = _metadata.getVersionColumn();
    final idValue = _converters.toColumn(id, getIdColumnFieldType());
    final client = getActiveClient();

    await _runInWriteScope(client, () async {
      for (final table in plan.getSoftDeleteTables()) {
        final parameters = <Object?>[
          value,
          idValue,
          if (table.ownsVersion() && version != null) rawVersion,
        ];

        final affected = await client.execute(
          _dialect.buildUpdateQueryFor(
            _metadata,
            [column],
            whereColumns: table.getWhereColumns(),
            tableOverride: table.getTableName(),
          ),
          parameters: parameters,
        );

        if (affected == 0 && rawVersion != null && table.ownsVersion()) {
          throw _optimisticLockFailure(id);
        }
      }
    });
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_hierarchy}
  /// Removes one entity from every table of its hierarchy, deepest first.
  ///
  /// Collection and join-table rows are removed first, while the owner id is
  /// still known, then each table of [HierarchyWritePlan.getDeleteTables] is
  /// cleared by the shared identifier. A joined hierarchy therefore deletes
  /// subclass rows before the root, and a table-per-class root fans out to all
  /// member tables. The statements run in one write scope.
  ///
  /// ### Parameters
  /// - [entity]: the entity to remove.
  /// - [id]: its identifier.
  /// - [rawVersion]: the expected version, or `null`.
  /// - [plan]: the table layout.
  ///
  /// ### Throws
  /// [OptimisticLockException] when the owning table's version predicate
  /// matches no row.
  /// {@endtemplate}
  Future<void> _deleteHierarchy(
    T entity,
    ID id,
    Object? rawVersion,
    HierarchyWritePlan plan,
  ) async {
    final version = _metadata.getVersionColumn();
    final idValue = _converters.toColumn(id, getIdColumnFieldType());
    final client = getActiveClient();

    await _runInWriteScope(client, () async {
      await _deleteElementCollectionsById(id);
      await _deleteManyToManyById(id);

      for (final table in plan.getDeleteTables()) {
        final where = table.getWhereColumns();
        if (where.isEmpty) continue;

        final parameters = <Object?>[
          idValue,
          if (table.ownsVersion() && version != null) rawVersion,
        ];

        final affected = await client.execute(
          _dialect.buildDeleteQueryFor(
            _metadata,
            whereColumns: where,
            tableOverride: table.getTableName(),
          ),
          parameters: parameters,
        );

        if (affected == 0 && rawVersion != null && table.ownsVersion()) {
          throw _optimisticLockFailure(id);
        }
      }
    });
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_all_hierarchy_by_ids}
  /// Removes the given identifiers from every table of a hierarchy.
  ///
  /// It is the bulk form of [_deleteHierarchy]: collection and join rows are
  /// cleared first, then each table is addressed with one `IN` statement. For a
  /// soft-delete entity the flag is written instead of deleting the rows, on
  /// the same tables that own it. A table-per-class root fans out to every
  /// member table; a concrete class touches only the tables of its plan.
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to remove; must not be empty.
  /// - [plan]: the table layout.
  /// {@endtemplate}
  Future<void> _deleteAllHierarchyByIds(List<ID> ids, HierarchyWritePlan plan) async {
    final idColumn = plan.getIdColumn() ?? _metadata.getIdColumn();
    if (idColumn == null) return;

    final idValues = [
      for (final id in ids) _converters.toColumn(id, getIdColumnFieldType()),
    ];
    final idRef = _dialect.escapeIdentifier(idColumn.getName());
    final client = getActiveClient();
    final softColumn = _metadata.isSoftDeleteEnabled() ? _metadata.getSoftDeleteColumn() : null;
    final softValue = softColumn == null
        ? null
        : _converters.toColumnValue(softColumn, _metadata.getSoftDeleteDeletedValue());

    String inList(int start) => [
      for (var i = 0; i < ids.length; i++) _dialect.getPlaceholder(start + i),
    ].join(', ');

    await _runInWriteScope(client, () async {
      if (softColumn == null) {
        for (final id in ids) {
          await _deleteElementCollectionsById(id);
          await _deleteManyToManyById(id);
        }
      }

      final tables = softColumn != null ? plan.getSoftDeleteTables() : plan.getDeleteTables();
      for (final table in tables) {
        final qualified = _qualifiedTableFor(table.getTableName());
        if (softColumn != null) {
          final column = _dialect.escapeIdentifier(softColumn.getName());
          await client.execute(
            'UPDATE $qualified SET $column = ${_dialect.getPlaceholder(0)} '
            'WHERE $idRef IN (${inList(1)})',
            parameters: [softValue, ...idValues],
          );
        } else {
          await client.execute(
            'DELETE FROM $qualified WHERE $idRef IN (${inList(0)})',
            parameters: idValues,
          );
        }
      }
    });
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_all_hierarchy_records}
  /// Empties every table of a hierarchy.
  ///
  /// A hierarchy root deletes each table, deepest first, so no row is orphaned.
  /// A concrete class first reads the identifiers in its own table and then
  /// removes exactly those from the hierarchy tables, so it never touches a
  /// sibling subclass's rows. The statements run in one write scope.
  ///
  /// ### Parameters
  /// - [plan]: the table layout.
  /// {@endtemplate}
  Future<void> _deleteAllHierarchyRecords(HierarchyWritePlan plan) async {
    final idColumn = plan.getIdColumn() ?? _metadata.getIdColumn();
    if (idColumn == null) return;

    final idRef = _dialect.escapeIdentifier(idColumn.getName());
    final client = getActiveClient();

    if (plan.isRoot()) {
      await _runInWriteScope(client, () async {
        for (final table in plan.getDeleteTables()) {
          await client.execute('DELETE FROM ${_qualifiedTableFor(table.getTableName())}');
        }
      });
      return;
    }

    final ownTable = _qualifiedTableFor(plan.getInsertTables().last.getTableName());
    final result = await client.query('SELECT $idRef FROM $ownTable');
    final ids = [
      for (final row in result.getRows())
        if (row.values.isNotEmpty) row.values.first,
    ];
    if (ids.isEmpty) return;

    final placeholders = [
      for (var i = 0; i < ids.length; i++) _dialect.getPlaceholder(i),
    ].join(', ');

    await _runInWriteScope(client, () async {
      for (final table in plan.getDeleteTables()) {
        await client.execute(
          'DELETE FROM ${_qualifiedTableFor(table.getTableName())} '
          'WHERE $idRef IN ($placeholders)',
          parameters: ids,
        );
      }
    });
  }

  /// {@template jetleaf_data_abstract_crud_repository_qualified_table_for}
  /// Returns the escaped, optionally catalog/schema-qualified name of [table].
  ///
  /// It mirrors the dialect's table qualification for statements built by
  /// hand, such as the `IN (...)` bulk deletes, which cannot go through the
  /// single-predicate statement builders.
  ///
  /// ### Parameters
  /// - [table]: the unqualified physical table name.
  ///
  /// ### Returns
  /// The quoted table reference.
  /// {@endtemplate}
  String _qualifiedTableFor(String table) {
    final dialect = _dialect;
    final escaped = dialect.escapeIdentifier(table);
    final schema = _metadata.getSchema();
    final catalog = _metadata.getCatalog();
    final prefix = [
      if (catalog != null && catalog.isNotEmpty) dialect.escapeIdentifier(catalog),
      if (schema != null && schema.isNotEmpty) dialect.escapeIdentifier(schema),
    ].join('.');

    return prefix.isEmpty ? escaped : '$prefix.$escaped';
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

    final hierarchy = _hierarchyWritePlan();
    if (hierarchy != null && _dialect is! DocumentDialect) {
      return _insertHierarchy(entity, hierarchy, idColumn);
    }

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

    final hierarchy = _hierarchyWritePlan();
    if (hierarchy != null && _dialect is! DocumentDialect) {
      await _updateHierarchy(entity, id, hierarchy, version, previousVersion);
      await _invokeLifecycle(LifecycleEvent.postUpdate, entity);
      return entity;
    }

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

  /// {@template jetleaf_data_abstract_crud_repository_is_join_table}
  /// Whether [relationship] stores its links in a join table.
  ///
  /// Thin instance wrapper over the registry-aware classification: a
  /// many-to-many always does, and a one-to-many does when it declares a join
  /// table or its inverse side owns one.
  ///
  /// ### Parameters
  /// - [relationship]: the to-many association to classify.
  ///
  /// ### Returns
  /// `true` when the association is join-table based.
  /// {@endtemplate}
  bool _isJoinTable(RelationshipMetadata relationship) =>
      _usesJoinTable(relationship, _dialect.getMetadataRegistry());

  /// {@template jetleaf_data_abstract_crud_repository_sync_element_collection_change}
  /// Applies one element-collection delta instead of rewriting every row.
  ///
  /// For a `List` or `Set`, removed values are deleted and, when duplicates of
  /// the same value remain, reinserted with their current multiplicity; added
  /// values are inserted once per extra occurrence. For a `Map`, removed keys
  /// are deleted, changed values are updated (falling back to delete plus
  /// insert when the row is missing) and new keys are inserted.
  ///
  /// ### Parameters
  /// - [change]: the processed change; its owner must have an identifier.
  ///
  /// ### Behavior
  /// Only relational dialects with a collection table are handled. A change
  /// whose owner has no identifier is ignored, because the rows cannot be
  /// addressed.
  /// {@endtemplate}
  Future<void> _syncElementCollectionChange(CollectionChange change) async {
    if (!_dialect.isRelational()) return;

    final relationship = change.getRelationship();
    if (!relationship.isElementCollection()) return;

    final ownerIdColumn = _metadata.getIdColumn();
    if (ownerIdColumn == null) return;
    final ownerId = _metadata.readAttribute(change.getOwner() as T, ownerIdColumn.getProperty());
    if (ownerId == null) return;

    final dialect = _dialect;
    final table = dialect.escapeIdentifier(
      relationship.resolveCollectionTable(_metadata.getTableName()),
    );
    final joinColumn = dialect.escapeIdentifier(
      relationship.resolveJoinColumn(_metadata.getTableName(), ownerIdColumn.getName()),
    );
    final valueName = relationship.resolveValueColumn();
    final valueColumn = dialect.escapeIdentifier(valueName);
    final joinValue = _converters.toColumnValue(ownerIdColumn, ownerId);
    final valueMetadata = ColumnMetadata(
      name: valueName,
      property: relationship.getProperty(),
      fieldType: relationship.getTargetEntity(),
    );

    if (relationship.isMapCollection()) {
      final keyName = relationship.resolveMapKeyColumn();
      final keyColumn = dialect.escapeIdentifier(keyName);
      final keyMetadata = ColumnMetadata(
        name: keyName,
        property: relationship.getProperty(),
        fieldType: relationship.getMapKeyType()!,
      );

      // The field may have been an iterable when the snapshot was taken.
      // Remove those value rows before applying the map delta.
      for (final element in change.getRemoved()) {
        await getActiveClient().execute(
          'DELETE FROM $table WHERE $joinColumn = ? AND $valueColumn = ?',
          parameters: [joinValue, _converters.toColumnValue(valueMetadata, element)],
        );
      }

      for (final entry in change.getRemovedEntries()) {
        await getActiveClient().execute(
          'DELETE FROM $table WHERE $joinColumn = ? AND $keyColumn = ?',
          parameters: [joinValue, _converters.toColumnValue(keyMetadata, entry.key)],
        );
      }

      for (final update in change.getUpdatedEntries()) {
        final keyValue = _converters.toColumnValue(keyMetadata, update.getKey());
        final value = _converters.toColumnValue(valueMetadata, update.getCurrentValue());
        final affected = await getActiveClient().execute(
          'UPDATE $table SET $valueColumn = ? WHERE $joinColumn = ? AND $keyColumn = ?',
          parameters: [value, joinValue, keyValue],
        );
        if (affected == 0) {
          await getActiveClient().execute(
            'DELETE FROM $table WHERE $joinColumn = ? AND $keyColumn = ?',
            parameters: [joinValue, keyValue],
          );
          await getActiveClient().execute(
            'INSERT INTO $table ($joinColumn, $keyColumn, $valueColumn) VALUES (?, ?, ?)',
            parameters: [joinValue, keyValue, value],
          );
        }
      }

      for (final entry in change.getAddedEntries()) {
        await getActiveClient().execute(
          'INSERT INTO $table ($joinColumn, $keyColumn, $valueColumn) VALUES (?, ?, ?)',
          parameters: [
            joinValue,
            _converters.toColumnValue(keyMetadata, entry.key),
            _converters.toColumnValue(valueMetadata, entry.value),
          ],
        );
      }
      return;
    }

    final current = _metadata.readAttribute(change.getOwner() as T, relationship.getProperty());
    final currentCounts = <Object?, int>{};
    if (current is Iterable) {
      for (final element in current) {
        if (element == null) continue;
        final value = _converters.toColumnValue(valueMetadata, element);
        currentCounts[value] = (currentCounts[value] ?? 0) + 1;
      }
    }

    final removedCounts = <Object?, int>{};
    for (final element in change.getRemoved()) {
      final value = _converters.toColumnValue(valueMetadata, element);
      removedCounts[value] = (removedCounts[value] ?? 0) + 1;
    }

    for (final value in removedCounts.keys) {
      await getActiveClient().execute(
        'DELETE FROM $table WHERE $joinColumn = ? AND $valueColumn = ?',
        parameters: [joinValue, value],
      );

      final remaining = currentCounts[value] ?? 0;
      for (var i = 0; i < remaining; i++) {
        await getActiveClient().execute(
          'INSERT INTO $table ($joinColumn, $valueColumn) VALUES (?, ?)',
          parameters: [joinValue, value],
        );
      }
    }

    final addedCounts = <Object?, int>{};
    for (final element in change.getAdded()) {
      final value = _converters.toColumnValue(valueMetadata, element);
      addedCounts[value] = (addedCounts[value] ?? 0) + 1;
    }

    for (final entry in addedCounts.entries) {
      if (removedCounts.containsKey(entry.key)) continue;
      for (var i = 0; i < entry.value; i++) {
        await getActiveClient().execute(
          'INSERT INTO $table ($joinColumn, $valueColumn) VALUES (?, ?)',
          parameters: [joinValue, entry.key],
        );
      }
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_sync_join_table_change}
  /// Applies one join-table delta instead of rewriting every link.
  ///
  /// It computes the identifier sets of the live collection, the added
  /// elements and the removed elements, reconstructs the pre-change set and
  /// then inserts only genuinely new links and deletes only links that are
  /// really gone. Duplicate elements and a remove-then-readd of the same target
  /// therefore produce neither a duplicate insert nor a spurious delete.
  ///
  /// ### Parameters
  /// - [change]: the processed change for a join-table association.
  ///
  /// ### Behavior
  /// Both sides are honored: for an inverse collection the join column of the
  /// owning relationship is used for the target and its inverse join column
  /// for the owner. Targets without an identifier are skipped.
  /// {@endtemplate}
  Future<void> _syncJoinTableChange(CollectionChange change) async {
    if (!_dialect.isRelational()) return;

    final relationship = change.getRelationship();
    final ownerIdColumn = _metadata.getIdColumn();
    if (ownerIdColumn == null) return;
    final ownerId = _metadata.readAttribute(change.getOwner() as T, ownerIdColumn.getProperty());
    if (ownerId == null) return;

    final target = _dialect.getMetadataRegistry().getForType(relationship.getTargetEntity());
    final targetIdColumn = target.getIdColumn();
    if (targetIdColumn == null) return;

    final resolved = _resolveJoinTable(relationship, target);
    final dialect = _dialect;
    final table = dialect.escapeIdentifier(resolved.$1);
    final ownerColumn = dialect.escapeIdentifier(resolved.$2);
    final targetColumn = dialect.escapeIdentifier(resolved.$3);
    final ownerValue = _converters.toColumnValue(ownerIdColumn, ownerId);

    Object? targetValueOf(Object entity) {
      final id = target.readAttribute(entity, targetIdColumn.getProperty());
      return id == null ? null : _converters.toColumnValue(targetIdColumn, id);
    }

    final current = _metadata.readAttribute(change.getOwner() as T, relationship.getProperty());
    final currentIds = <Object>{};
    final values = current is Map ? current.values : current is Iterable ? current : const [];
    for (final entity in values) {
      if (entity == null) continue;
      final value = targetValueOf(entity);
      if (value != null) currentIds.add(value);
    }

    final addedIds = <Object>{};
    for (final entity in change.getAdded()) {
      final value = targetValueOf(entity);
      if (value != null) addedIds.add(value);
    }

    final removedIds = <Object>{};
    for (final entity in change.getRemoved()) {
      final value = targetValueOf(entity);
      if (value != null) removedIds.add(value);
    }

    final beforeIds = <Object>{...currentIds.difference(addedIds), ...removedIds};

    for (final targetValue in removedIds) {
      if (currentIds.contains(targetValue)) continue;
      await getActiveClient().execute(
        'DELETE FROM $table WHERE $ownerColumn = ? AND $targetColumn = ?',
        parameters: [ownerValue, targetValue],
      );
    }

    for (final targetValue in addedIds) {
      if (beforeIds.contains(targetValue)) continue;
      await getActiveClient().execute(
        'INSERT INTO $table ($ownerColumn, $targetColumn) VALUES (?, ?)',
        parameters: [ownerValue, targetValue],
      );
    }
  }

  /// {@template jetleaf_data_abstract_crud_repository_resolve_join_table}
  /// Resolves the join table and the two column names for a collection.
  ///
  /// Owning and inverse sides are normalized so both describe the same table:
  /// the owning relationship supplies the table, its join column addresses the
  /// owning entity and its inverse join column addresses the inverse entity.
  /// Missing names are derived from the table names and identifier columns.
  ///
  /// ### Parameters
  /// - [relationship]: the changed collection relationship.
  /// - [target]: metadata of its target entity.
  ///
  /// ### Returns
  /// A record `(table, ownerColumn, targetColumn)`, where `ownerColumn`
  /// addresses the change owner and `targetColumn` the collection element.
  /// {@endtemplate}
  (String, String, String) _resolveJoinTable(
    RelationshipMetadata relationship,
    EntityMetadata<dynamic> target,
  ) {
    final owner = _metadata;
    final mappedBy = relationship.getMappedBy();
    final inverse = mappedBy != null;

    final owning = inverse ? target.getRelationshipByProperty(mappedBy) : relationship;
    final owningMetadata = inverse ? target : owner;
    final inverseMetadata = inverse ? owner : target;

    final owningId = owningMetadata.getIdColumn();
    final inverseId = inverseMetadata.getIdColumn();
    final owningIdName = owningId?.getName() ?? 'id';
    final inverseIdName = inverseId?.getName() ?? 'id';

    final table = owning?.getJoinTable() ??
        '${_snake(owningMetadata.getTableName())}_${_snake(inverseMetadata.getTableName())}';

    final owningColumn = owning?.getJoinColumn() ?? '${_snake(owningMetadata.getTableName())}_$owningIdName';
    final inverseColumn =
        owning?.getInverseJoinColumn() ?? '${_snake(inverseMetadata.getTableName())}_$inverseIdName';

    return inverse
        ? (table, inverseColumn, owningColumn)
        : (table, owningColumn, inverseColumn);
  }

  /// {@template jetleaf_data_abstract_crud_repository_delete_many_to_many}
  /// Deletes the join-table rows that reference the owner identified by [id].
  ///
  /// The join table and the owner column are resolved with [_resolveJoinTable],
  /// so an owning and an inverse collection agree on the same table and on
  /// which column addresses this owner. Deleting either endpoint therefore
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
      if (target.getIdColumn() == null) continue;

      final resolved = _resolveJoinTable(relationship, target);
      final table = dialect.escapeIdentifier(resolved.$1);
      final column = dialect.escapeIdentifier(resolved.$2);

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

    final hierarchy = _hierarchyWritePlan();
    if (hierarchy != null && _dialect is! DocumentDialect) {
      if (_metadata.isSoftDeleteEnabled()) {
        await _softDeleteHierarchy(entity, id, rawVersion, hierarchy);
      } else {
        await _deleteHierarchy(entity, id, rawVersion, hierarchy);
      }
      await _invokeLifecycle(LifecycleEvent.postRemove, entity);
      return;
    }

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
        final joinTable = _resolveJoinTable(relationship, target).$1;
        await getActiveClient().execute('DELETE FROM ${dialect.escapeIdentifier(joinTable)}');
      }
    }

    if (_dialect is DocumentDialect) {
      await getActiveClient().deleteDocuments(_metadata.getTableName(), {});
      return;
    }

    final hierarchy = _hierarchyWritePlan();
    if (hierarchy != null) {
      await _deleteAllHierarchyRecords(hierarchy);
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

    final hierarchy = _hierarchyWritePlan();
    if (hierarchy != null && _dialect is! DocumentDialect) {
      await _deleteAllHierarchyByIds(ids, hierarchy);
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

/// Orders pending inserts so that every entity is written after the entities
/// it depends on.
///
/// A to-one association makes the entity depend on its target, because the
/// foreign key is written with the entity's own row. A one-to-many association
/// stored through a child foreign key makes each child depend on the owner. Join
/// table associations add no dependency: their rows are written after every
/// insert, when both identifiers exist.
///
/// ### Parameters
/// - [context]: the active persistence context.
/// - [registry]: resolves the metadata of each pending entity's runtime type.
///
/// ### Returns
/// The pending entities in a stable dependency order. Entities in a dependency
/// cycle keep their registration order at the end.
List<Object> _orderPendingInserts(
  ConfigurablePersistenceContext context,
  EntityMetadataRegistry registry,
) {
  final pending = context.getPendingInserts();
  final dependencies = <(Object, Set<Object>)>[];

  void dependOn(Object after, Object before) {
    for (final entry in dependencies) {
      if (identical(entry.$1, after)) {
        entry.$2.add(before);
        return;
      }
    }
    dependencies.add((after, Set<Object>.identity()..add(before)));
  }

  for (final entity in pending) {
    final metadata = registry.getForType(entity.runtimeType);
    for (final relationship in metadata.getRelationships()) {
      final value = metadata.readAttribute(entity, relationship.getProperty());
      if (value == null) continue;

      if (relationship.getType().isToOne()) {
        if (_identityIndexOf(pending, value) >= 0) dependOn(entity, value);
        continue;
      }

      if (_usesJoinTable(relationship, registry)) continue;
      final children = value is Map ? value.values : value is Iterable ? value : const [];
      for (final child in children) {
        if (child != null && _identityIndexOf(pending, child) >= 0) dependOn(child, entity);
      }
    }
  }

  return _stableTopologicalOrder(pending, dependencies);
}

/// Orders removals so that entities holding a foreign key are deleted before
/// the rows they point at.
///
/// For a to-one association the entity that references another is removed
/// first. For a one-to-many association stored through a child foreign key the
/// children are removed before the owner. Join table associations add no
/// dependency because either endpoint's delete clears the link row.
///
/// ### Parameters
/// - [context]: the active persistence context.
/// - [registry]: resolves metadata by runtime type.
///
/// ### Returns
/// The removed entities in a stable dependency order; cycles keep registration
/// order.
List<Object> _orderRemovals(
  ConfigurablePersistenceContext context,
  EntityMetadataRegistry registry,
) {
  final removed = context.getRemovedEntities();
  final dependencies = <(Object, Set<Object>)>[];

  void dependOn(Object after, Object before) {
    for (final entry in dependencies) {
      if (identical(entry.$1, after)) {
        entry.$2.add(before);
        return;
      }
    }
    dependencies.add((after, Set<Object>.identity()..add(before)));
  }

  for (final entity in removed) {
    final metadata = registry.getForType(entity.runtimeType);
    for (final relationship in metadata.getRelationships()) {
      final value = metadata.readAttribute(entity, relationship.getProperty());
      if (value == null) continue;

      if (relationship.getType().isToOne()) {
        if (_identityIndexOf(removed, value) >= 0) dependOn(value, entity);
        continue;
      }

      if (_usesJoinTable(relationship, registry)) continue;
      final children = value is Map ? value.values : value is Iterable ? value : const [];
      for (final child in children) {
        if (child != null && _identityIndexOf(removed, child) >= 0) dependOn(entity, child);
      }
    }
  }

  return _stableTopologicalOrder(removed, dependencies);
}

/// {@template jetleaf_data_stable_topological_order}
/// Orders [entities] so each one comes after the entities it depends on.
///
/// The algorithm repeatedly takes the first remaining entity with no
/// outstanding dependency, which keeps the original order wherever the
/// dependencies allow it. When only a cycle remains, the rest is appended in
/// registration order so a bidirectional association still terminates.
///
/// ### Parameters
/// - [entities]: the entities to order.
/// - [dependencies]: pairs of `(entity, blockers)`; each blocker must be
///   emitted before its entity.
///
/// ### Returns
/// A new list in dependency order.
/// {@endtemplate}
List<Object> _stableTopologicalOrder(
  List<Object> entities,
  List<(Object, Set<Object>)> dependencies,
) {
  final remaining = List<Object>.of(entities);
  final ordered = <Object>[];

  while (remaining.isNotEmpty) {
    var picked = -1;
    for (var i = 0; i < remaining.length; i++) {
      final blockers = _dependenciesOf(dependencies, remaining[i]);
      final blocked = blockers.any((blocker) => _identityIndexOf(remaining, blocker) >= 0);
      if (!blocked) {
        picked = i;
        break;
      }
    }

    if (picked < 0) {
      ordered.addAll(remaining);
      break;
    }

    ordered.add(remaining.removeAt(picked));
  }

  return ordered;
}

/// Returns the blockers recorded for [entity], or an empty set.
Set<Object> _dependenciesOf(List<(Object, Set<Object>)> dependencies, Object entity) {
  for (final entry in dependencies) {
    if (identical(entry.$1, entity)) return entry.$2;
  }
  return const <Object>{};
}

/// Returns the index of [entity] in [entities] by identity, or `-1`.
int _identityIndexOf(List<Object> entities, Object entity) {
  for (var i = 0; i < entities.length; i++) {
    if (identical(entities[i], entity)) return i;
  }
  return -1;
}

/// {@template jetleaf_data_uses_join_table}
/// Whether [relationship] stores its links in a join table.
///
/// A many-to-many association always does, even when the table and columns are
/// derived. A one-to-many does when it declares a join table or an inverse join
/// column, or when its `mappedBy` target owns one.
///
/// ### Parameters
/// - [relationship]: the to-many association to classify.
/// - [registry]: resolves the target metadata for the `mappedBy` case.
///
/// ### Returns
/// `true` when the association is join-table based.
/// {@endtemplate}
bool _usesJoinTable(RelationshipMetadata relationship, EntityMetadataRegistry registry) {
  if (relationship.getType() == RelationshipType.manyToMany) return true;
  if (relationship.getJoinTable() != null || relationship.getInverseJoinColumn() != null) {
    return true;
  }

  final mappedBy = relationship.getMappedBy();
  if (mappedBy == null) return false;
  try {
    final target = registry.getForType(relationship.getTargetEntity());
    return target.getRelationshipByProperty(mappedBy)?.getJoinTable() != null;
  } on Object {
    return false;
  }
}