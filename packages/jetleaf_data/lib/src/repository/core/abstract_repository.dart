part of 'simple_jetleaf_repository.dart';

/// {@template jetleaf_data_abstract_repository}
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
/// {@endtemplate}
abstract class AbstractRepository<T, ID> extends JetleafRepository<T, ID> {
  /// {@template jetleaf_data_abstract_repository_metadata}
  /// The mapped description of the entity.
  ///
  /// It carries the table name, columns and their property mapping,
  /// id/version/auditing columns, relationships and indexes. The dialect reads
  /// it to render statements and the row mapper reads it to rebuild entities.
  /// It is fixed for the lifetime of the repository.
  /// {@endtemplate}
  final EntityMetadata<T> _metadata;

  /// {@template jetleaf_data_abstract_repository_client}
  /// The client used when no transaction-bound connection is active.
  ///
  /// It is the execution boundary below the dialect: it runs queries and
  /// statements, controls transactions and performs document operations.
  /// [getActiveClient] prefers the transaction-bound client and falls back to
  /// this one.
  /// {@endtemplate}
  final DatabaseClient _client;

  /// {@template jetleaf_data_abstract_repository_dialect}
  /// The dialect that renders criteria and DDL.
  ///
  /// Its concrete type decides whether execution is relational ([DatabaseDialect.isRelational])
  /// or document-based ([DocumentDialect]); the execution helpers branch on
  /// that.
  /// {@endtemplate}
  final DatabaseDialect _dialect;

  /// {@template jetleaf_data_abstract_repository_converters}
  /// The converters used for attribute/column translation.
  ///
  /// They translate Dart field values to the representation a column expects
  /// and back, and are shared with the row mapper.
  /// {@endtemplate}
  final TypeConverterRegistry _converters;

  /// {@template jetleaf_data_abstract_repository_row_mapper}
  /// Maps result rows to entity instances.
  ///
  /// It is built from [_metadata], [_converters] and the dialect's metadata
  /// registry, and is used after every query in [_fetchRows].
  /// {@endtemplate}
  final EntityRowMapper<T> _rowMapper;

  /// {@template jetleaf_data_abstract_repository_auditor_aware}
  /// The optional source of the current user for auditing fields.
  ///
  /// When set, the CRUD layer asks it for the current auditor and stamps
  /// `@CreatedBy` / `@LastModifiedBy`. It is `null` when auditing is not
  /// configured, and [setAuditorAware] can replace it at runtime.
  /// {@endtemplate}
  AuditorAware<dynamic>? _auditorAware;

  /// {@template jetleaf_data_abstract_repository_event_bus}
  /// Optional event bus used to publish domain events after a write.
  ///
  /// When `null`, `@DomainEvents` methods are not published by the repository.
  /// {@endtemplate}
  final ApplicationEventBus? _eventBus;

  /// {@template jetleaf_data_abstract_repository_constructor}
  /// Creates a repository over the given infrastructure.
  ///
  /// ### Parameters
  /// - [metadata]: the entity mapping.
  /// - [client]: the fallback client.
  /// - [dialect]: the rendering dialect.
  /// - [converters]: the converter registry; defaults to the shared instance.
  /// - [auditorAware]: the optional auditing provider.
  ///
  /// ### Behavior
  /// The row mapper is created from [metadata] and the same converter
  /// registry, so a custom registry is used consistently by both.
  /// {@endtemplate}
  AbstractRepository(
    EntityMetadata<T> metadata,
    DatabaseClient client,
    DatabaseDialect dialect, {
    TypeConverterRegistry? converters,
    AuditorAware<dynamic>? auditorAware,
    ApplicationEventBus? eventBus,
  })  : _metadata = metadata,
        _client = client,
        _dialect = dialect,
        _converters = converters ?? DefaultTypeConverterRegistry.getSharedInstance(),
        _auditorAware = auditorAware,
        _eventBus = eventBus,
        _rowMapper = EntityRowMapper<T>(
          metadata,
          converters ?? DefaultTypeConverterRegistry.getSharedInstance(),
          dialect.getMetadataRegistry(),
        );

  /// {@template jetleaf_data_abstract_repository_get_metadata}
  /// Returns the [EntityMetadata] managed by this repository.
  ///
  /// Metadata is the mapped description of the entity: table name, columns and
  /// their property mapping, id/version/auditing columns, relationships and
  /// indexes. The dialect renders statements from it and the row mapper uses
  /// it to rebuild entities.
  ///
  /// ### Returns
  /// The metadata passed to the constructor; it never changes.
  /// {@endtemplate}
  EntityMetadata<T> getMetadata() => _metadata;

  /// {@template jetleaf_data_abstract_repository_get_client}
  /// Returns the fallback [DatabaseClient] used when no ambient transaction is
  /// bound.
  ///
  /// A client is the execution boundary below the dialect: it runs queries and
  /// statements, controls transactions and performs document operations. Use
  /// [getActiveClient] when you want the client an operation should actually
  /// use.
  ///
  /// ### Returns
  /// The client passed to the constructor.
  /// {@endtemplate}
  DatabaseClient getClient() => _client;

  /// {@template jetleaf_data_abstract_repository_get_dialect}
  /// Returns the [DatabaseDialect] producing SQL or document queries.
  ///
  /// The dialect escapes identifiers, renders a [QueryCriteria] into a
  /// `RenderedQuery`, builds DDL and supplies the type mapper. Its concrete
  /// type decides whether execution is relational or document-based.
  ///
  /// ### Returns
  /// The dialect passed to the constructor.
  /// {@endtemplate}
  DatabaseDialect getDialect() => _dialect;

  /// {@template jetleaf_data_abstract_repository_get_converters}
  /// Returns the [TypeConverterRegistry] used for attribute/column conversion.
  ///
  /// It translates Dart field values to the representation a column expects
  /// and back, and is shared with the row mapper.
  ///
  /// ### Returns
  /// The registry passed to the constructor, or the shared default when none
  /// was given.
  /// {@endtemplate}
  TypeConverterRegistry getConverters() => _converters;

  /// {@template jetleaf_data_abstract_repository_get_auditor_aware}
  /// Returns the optional [AuditorAware] provider for `@CreatedBy` /
  /// `@LastModifiedBy`.
  ///
  /// When present, saves ask it for the current user and stamp the auditing
  /// columns. It is `null` when auditing is not configured.
  ///
  /// ### Returns
  /// The current provider, or `null`.
  /// {@endtemplate}
  AuditorAware<dynamic>? getAuditorAware() => _auditorAware;

  /// {@template jetleaf_data_abstract_repository_set_auditor_aware}
  /// Configures the [AuditorAware] provider for `@CreatedBy` /
  /// `@LastModifiedBy`.
  ///
  /// Pass `null` to disable auditing-provider lookups. It affects subsequent
  /// saves only.
  ///
  /// ### Parameters
  /// - [auditorAware]: the provider to use, or `null` to clear it.
  /// {@endtemplate}
  void setAuditorAware(AuditorAware<dynamic>? auditorAware) {
    _auditorAware = auditorAware;
  }

  /// {@template jetleaf_data_abstract_repository_get_active_client}
  /// Returns the active [DatabaseClient].
  ///
  /// Inside a transaction, [ZoneTransactionHolder] exposes the
  /// [PooledConnection] bound to the current zone, so every statement joins
  /// the same transaction. Outside one, this is the fallback client from
  /// [getClient].
  ///
  /// ### Returns
  /// The transaction-bound client when a connection is active, otherwise the
  /// fallback client.
  /// {@endtemplate}
  DatabaseClient getActiveClient() => ZoneTransactionHolder.getCurrent()?.getResourceOrNull()?.getClient() ?? _client;

  /// {@template jetleaf_data_abstract_repository_resolve_inheritance_hierarchy}
  /// Resolves the materialized inheritance hierarchy of [metadata], root first.
  ///
  /// The write planner needs every table of the hierarchy to decide which table
  /// owns a column. The default starts at the hierarchy root and adds its
  /// reflected subclasses that the metadata registry knows. Override it to
  /// supply a fixed hierarchy - for example in tests without runtime
  /// reflection - without changing the repository.
  ///
  /// ### Parameters
  /// - [metadata]: the entity being written, root or subclass.
  ///
  /// ### Returns
  /// The hierarchy including [metadata], ordered root first; `[metadata]` when
  /// nothing else can be resolved.
  /// {@endtemplate}
  @protected
  List<EntityMetadata<dynamic>> resolveInheritanceHierarchy(EntityMetadata<dynamic> metadata) =>
      HierarchyWritePlan.resolveHierarchy(metadata, _dialect.getMetadataRegistry());

  /// {@template jetleaf_data_abstract_repository_get_id_column_field_type}
  /// Returns the Dart type of the entity's identifier column.
  ///
  /// It is used when converting identifier values for statements and filters.
  ///
  /// ### Returns
  /// The `@Id` column's field type, or [String] when the entity declares no
  /// `@Id` column.
  /// {@endtemplate}
  Type getIdColumnFieldType() => _metadata.getIdColumn()?.getFieldType() ?? String;

  /// {@template jetleaf_data_abstract_repository_fetch_rows}
  /// Executes [criteria] and maps the result rows to entities.
  ///
  /// For a document dialect it builds the filter and optional sort documents,
  /// calls `findDocuments` with the criteria limit and skip, and maps each
  /// document through [_fromDocument] and [_rowMapper]. For SQL it renders the
  /// criteria with the dialect, runs the statement with its parameters, and
  /// maps each row.
  ///
  /// After the root result is mapped, to-many relationships requested through
  /// [QueryCriteria.getFetchPaths] (or declared eager) are loaded in batches:
  /// one follow-up query per collection, keyed by the owner ids from the root
  /// result, never by joining the collection into the root query. Grouping the
  /// children back into their owners happens after mapping. Root limit and
  /// offset therefore still bound only the root rows, and duplicate owners
  /// (same id) are collapsed before batching.
  ///
  /// Operations use [getActiveClient], so they join the current transaction
  /// when one is bound.
  ///
  /// ### Parameters
  /// - [criteria]: the select criteria - predicate, sort, limit, offset and
  ///   fetch paths.
  ///
  /// ### Returns
  /// The mapped entities, in result order.
  ///
  /// ### Notes
  /// A soft-delete predicate is merged into [criteria] first (see
  /// [_applySoftDeleteFilter]), so deleted rows are never returned.
  /// {@endtemplate}
  Future<List<T>> _fetchRows(QueryCriteria criteria) async {
    final effective = _applySoftDeleteFilter(_metadata, _converters, criteria);
    if (_dialect is DocumentDialect) {
      final sort = effective.getSort().isSorted()
        ? _dialect.buildSortDocument(effective.getSort(), _metadata)
        : null;
      final documents = await getActiveClient().findDocumentsWithOptions(
        _metadata.getTableName(),
        _dialect.buildFilterDocument(effective),
        sort: sort,
        limit: effective.getLimit(),
        skip: effective.getOffset(),
        options: _dialect.buildFindOptions(effective),
      );

      final entities = [
        for (final document in documents) ...[
          _rowMapper.mapRow(_fromDocument(document))
        ],
      ];
      await DocumentReferenceResolver(
        registry: _dialect.getMetadataRegistry(),
        converters: _converters,
        client: getActiveClient(),
        context: PersistenceContextHolder.getCurrent(),
      ).resolveAll(entities.cast<Object>());
      return entities;
    }

    final rendered = _dialect.renderQuery(effective);
    final result = await getActiveClient().query(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );

    final entities = [
      for (final row in result.getRows()) ...[
        _rowMapper.mapRow(row)
      ],
    ];

    await fetchCollectionsForCriteria(effective, entities);
    return entities;
  }

  /// {@template jetleaf_data_abstract_repository_stream_criteria}
  /// Streams the entities matching [criteria], one row at a time.
  ///
  /// This is the streaming counterpart of [_fetchRows]: instead of collecting
  /// every row into a list, it renders the statement once and opens a cursor
  /// through the active client. Each row is mapped to an entity lazily as the
  /// consumer asks for it, and the cursor is closed when the stream completes,
  /// fails or is cancelled.
  ///
  /// For a relational dialect the statement is rendered with the dialect and
  /// executed with [DatabaseClient.openCursor]. For a document dialect the
  /// filter, sort, limit and skip are passed to
  /// [DatabaseClient.openDocumentCursor], which uses a native document cursor
  /// when the driver provides one and otherwise materializes the matching
  /// documents.
  ///
  /// ### Parameters
  /// - [criteria]: the select criteria - predicate, sort, limit, offset and
  ///   fetch paths.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities, in result order.
  ///
  /// ### Behavior
  /// Nothing is read before the stream is listened to. A soft-delete predicate
  /// is merged into [criteria] first (see [_applySoftDeleteFilter]), so deleted
  /// rows are never streamed. The active client is resolved when the stream is
  /// listened to, so a stream started inside a transaction uses the
  /// transaction's connection.
  ///
  /// ### Notes
  /// To-many collection hydration ([fetchCollectionsForCriteria]) needs every
  /// owner before it can batch its follow-up queries, so it is not performed
  /// while streaming. Use [_fetchRows] or a non-streaming repository method
  /// when [QueryCriteria.getFetchPaths] must be hydrated.
  ///
  /// The active client is the one bound when the stream is listened to, not
  /// when it is created. Consume the stream inside the transaction that should
  /// own the read: if that transaction commits or rolls back while rows
  /// remain, the cursor is still holding a connection the transaction has
  /// already released, and the driver may fail the next pull. The cursor is
  /// always closed when the stream ends, so it does not outlive its
  /// subscription.
  ///
  /// ### See Also
  /// - [_fetchRows] for the materialized variant.
  /// - [DatabaseClient.openCursor]
  /// {@endtemplate}
  Stream<T> streamCriteria(QueryCriteria criteria) async* {
    final effective = _applySoftDeleteFilter(_metadata, _converters, criteria);
    final client = getActiveClient();

    if (_dialect is DocumentDialect) {
      final sort = effective.getSort().isSorted()
          ? _dialect.buildSortDocument(effective.getSort(), _metadata)
          : null;
      final cursor = await client.openDocumentCursor(
        _metadata.getTableName(),
        _dialect.buildFilterDocument(effective),
        sort: sort,
        limit: effective.getLimit(),
        skip: effective.getOffset(),
      );
      final references = DocumentReferenceResolver(
        registry: _dialect.getMetadataRegistry(),
        converters: _converters,
        client: client,
        context: PersistenceContextHolder.getCurrent(),
      );
      try {
        await for (final document in cursor.rows()) {
          final entity = _rowMapper.mapRow(_fromDocument(document));
          if (entity is Object) {
            await references.resolveAll([entity]);
          }
          yield entity;
        }
      } finally {
        await cursor.close();
      }
      return;
    }

    final rendered = _dialect.renderQuery(effective);
    final cursor = await client.openCursor(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );
    try {
      await for (final row in cursor.rows()) {
        yield _rowMapper.mapRow(row);
      }
    } finally {
      await cursor.close();
    }
  }

  /// {@template jetleaf_data_abstract_repository_stream_all_rows}
  /// Streams every entity of this repository, in storage order.
  ///
  /// It is the cursor-backed form of `findAll`: the select has no predicate or
  /// bound, so a driver streams the whole table instead of materializing it.
  /// A consumer that needs only some rows should cancel the subscription as
  /// soon as it has them.
  ///
  /// ### Returns
  /// A single-subscription stream of every entity.
  ///
  /// ### See Also
  /// - [streamAllSortedRows] for an ordered variant.
  /// - [streamCriteria] for a filtered or bounded stream.
  /// {@endtemplate}
  Stream<T> streamAllRows() => streamCriteria(QueryCriteria.select(metadata: _metadata));

  /// {@template jetleaf_data_abstract_repository_stream_all_sorted_rows}
  /// Streams every entity of this repository in [sort] order.
  ///
  /// The ordering is applied by the store, not by the caller, so each row
  /// arrives in its final position.
  ///
  /// ### Parameters
  /// - [sort]: the ordering to apply; [Sort.UNSORTED] leaves it to the store.
  ///
  /// ### Returns
  /// A single-subscription stream of every entity in [sort] order.
  ///
  /// ### See Also
  /// - [streamAllRows] for the unordered variant.
  /// {@endtemplate}
  Stream<T> streamAllSortedRows(Sort sort) =>
      streamCriteria(QueryCriteria.select(metadata: _metadata, sort: sort));

  /// {@template jetleaf_data_abstract_repository_stream_by_ids}
  /// Streams the entities whose identifier is in [ids].
  ///
  /// It builds one `IN` predicate over the identifier column and streams the
  /// matching rows through [streamCriteria], so the result is read
  /// incrementally instead of being collected first. Identifier values are
  /// converted to their column representation before binding.
  ///
  /// ### Parameters
  /// - [ids]: the identifiers to load. An empty iterable returns an empty
  ///   stream without running a statement.
  ///
  /// ### Returns
  /// A single-subscription stream of matching entities, in storage order.
  ///
  /// ### Notes
  /// The whole set is bound in one statement, so a very large [ids] can exceed
  /// the driver's bound-parameter limit; callers should chunk it. Missing
  /// identifiers are simply not matched, and an entity repeated in [ids] is
  /// still returned once by the store.
  ///
  /// ### See Also
  /// - [streamAllRows] for every entity.
  /// {@endtemplate}
  Stream<T> streamByIds(Iterable<ID> ids) {
    final idColumn = _metadata.getIdColumn();
    if (idColumn == null) {
      return const Stream.empty();
    }

    final values = [
      for (final id in ids) _converters.toColumn(id, idColumn.getFieldType()),
    ];
    if (values.isEmpty) {
      return const Stream.empty();
    }

    // An IN part binds one list value; the dialect expands it into as many
    // placeholders as the list has elements.
    return streamCriteria(
      QueryCriteria.select(
        metadata: _metadata,
        predicate: PartCriterion(
          Part(property: idColumn.getName(), operator_: PartOperator.in_),
        ),
        values: [values],
      ),
    );
  }

  /// {@template jetleaf_data_abstract_repository_cast_owners}
  /// Casts a dynamic owner list to [T], translating a failed cast into an
  /// [EntityMappingException].
  ///
  /// The proxy resolves this repository through a `dynamic` type argument, so
  /// owner lists arrive as `List<Object?>` even though every entry is really a
  /// [T]. This view performs the runtime generic check once, before collection
  /// hydration, and rethrows a [TypeError] as an [EntityMappingException] that
  /// names the owner count and the expected type.
  ///
  /// ### Parameters
  /// - [owners]: the already-mapped root entities.
  ///
  /// ### Returns
  /// The same owners as a fixed-length `List<T>`.
  ///
  /// ### Throws
  /// [EntityMappingException] when an owner is not a [T].
  /// {@endtemplate}
  List<T> _castOwners(List<Object?> owners) {
    try {
      return owners.cast<T>().toList(growable: false);
    } on TypeError catch (error) {
      throw EntityMappingException(
        'Cannot hydrate collections for ${owners.length} owner(s) as $T: $error',
        entityType: T,
      );
    }
  }

  /// {@template jetleaf_data_abstract_repository_fetch_collections}
  /// Fetches every requested to-many relationship for [owners] in batches.
  ///
  /// Paths come from [QueryCriteria.getFetchPaths] first, then from eager
  /// collection relationships on the root entity. Each path is resolved
  /// through its to-one prefix (if any) to the entities that actually own the
  /// collection, and each collection is loaded with one follow-up query for
  /// all owners at once. Invalid or non-collection paths are skipped.
  ///
  /// This is the post-query hydration step: the root rows have already been
  /// mapped to entities, and the collections that a single row cannot carry are
  /// filled in afterwards, avoiding one query per owner.
  ///
  /// ### Parameters
  /// - [criteria]: the criteria whose fetch paths were requested.
  /// - [owners]: the already-mapped root entities.
  ///
  /// ### Behavior
  /// Duplicate paths are removed while preserving order. Returns immediately
  /// when [owners] is empty, so a query with no rows costs no follow-up work.
  /// Each path is loaded with one query for all owners, not one per owner.
  /// {@endtemplate}
  Future<void> fetchCollectionsForCriteria(QueryCriteria criteria, List<Object?> owners) async {
    if (owners.isEmpty) return;

    // The proxy resolves this repository through a `dynamic` type argument,
    // while the concrete instance may be typed for the real entity. Cast the
    // owner list through a view so the runtime generic check succeeds.
    final typedOwners = _castOwners(owners);

    final paths = <String>[];
    final seen = <String>{};
    void addPaths(Iterable<String> values) {
      for (final raw in values) {
        final path = raw.trim();
        if (path.isNotEmpty && seen.add(path)) paths.add(path);
      }
    }

    addPaths(criteria.getFetchPaths());
    addPaths([
      for (final relationship in _metadata.getRelationships())
        if (relationship.isToMany() && relationship.getFetch().toString().toLowerCase().endsWith('eager'))
          relationship.getProperty(),
    ]);

    for (final path in paths) {
      await _fetchCollection(path, typedOwners);
    }
  }

  /// {@template jetleaf_data_abstract_repository_fetch_collection}
  /// Resolves [path] and batches the final collection relationship.
  ///
  /// Intermediate segments must be to-one relationships that were hydrated on
  /// the root entities; they are followed in memory so nested collections work
  /// without another root query.
  ///
  /// ### Parameters
  /// - [path]: a dotted property path, such as `orders` or `customer.orders`.
  /// - [owners]: the root entities whose collections are filled.
  ///
  /// ### Behavior
  /// Owners are indexed by id, then each intermediate segment is walked: a
  /// missing relationship, a non-to-one segment, an unknown target type or a
  /// missing child id aborts the path silently. The last segment must be a
  /// to-many relationship; otherwise nothing is loaded.
  /// {@endtemplate}
  Future<void> _fetchCollection(String path, List<T> owners) async {
    final segments = path.split('.');
    var currentMetadata = _metadata as EntityMetadata<dynamic>;
    var currentOwners = <Object?, Object>{};

    final rootIdProperty = currentMetadata.getIdColumn()?.getProperty();
    if (rootIdProperty == null) return;
    for (final owner in owners) {
      final id = currentMetadata.readAttribute(owner, rootIdProperty);
      if (id != null) currentOwners.putIfAbsent(id, () => owner as Object);
    }

    for (var i = 0; i < segments.length - 1; i++) {
      if (currentOwners.isEmpty) return;
      final relationship = currentMetadata.getRelationshipByProperty(segments[i]);
      if (relationship == null || !relationship.isToOne()) return;

      final EntityMetadata<dynamic> target;
      try {
        target = _dialect.getMetadataRegistry().getForType(relationship.getTargetEntity());
      } on Object {
        return;
      }

      final idProperty = target.getIdColumn()?.getProperty();
      if (idProperty == null) return;
      final next = <Object?, Object>{};
      for (final owner in currentOwners.values) {
        final child = currentMetadata.readAttribute(owner, relationship.getProperty());
        if (child == null) continue;
        final id = target.readAttribute(child, idProperty);
        if (id != null) next.putIfAbsent(id, () => child);
      }

      currentMetadata = target;
      currentOwners = next;
    }

    if (currentOwners.isEmpty) return;
    final relationship = currentMetadata.getRelationshipByProperty(segments.last);
    if (relationship == null || !relationship.isToMany()) return;

    await _fetchCollectionChildren(currentMetadata, relationship, currentOwners);
  }

  /// {@template jetleaf_data_abstract_repository_fetch_collection_children}
  /// Runs the batched query for one collection [relationship] and attaches the
  /// grouped children to each owner in [owners] (id to entity).
  ///
  /// It resolves the target metadata, detects whether the relationship is
  /// stored in a join table (an explicit join table, an inverse join column, or
  /// a mapped-by target that owns a join table), converts the owner ids to their
  /// column representation and delegates to [_fetchManyToManyRows] or
  /// [_fetchOneToManyRows].
  ///
  /// ### Parameters
  /// - [ownerMetadata]: metadata of the entities that own the collection.
  /// - [relationship]: the to-many relationship to load.
  /// - [owners]: owner entities keyed by id.
  ///
  /// ### Behavior
  /// Children are grouped by owner id. When the relationship field is an
  /// existing [List] or [Set], it is cleared and repopulated in place so
  /// references to it stay valid; otherwise a reified collection is written
  /// back through the metadata. A type reifier is used when available so the
  /// collection matches the declared element type; a plain `List<dynamic>` is
  /// the fallback.
  /// {@endtemplate}
  Future<void> _fetchCollectionChildren(
    EntityMetadata<dynamic> ownerMetadata,
    RelationshipMetadata relationship,
    Map<Object?, Object> owners,
  ) async {
    if (relationship.isElementCollection()) {
      await _fetchElementCollection(ownerMetadata, relationship, owners);
      return;
    }

    final EntityMetadata<dynamic> target;
    try {
      target = _dialect.getMetadataRegistry().getForType(relationship.getTargetEntity());
    } on Object {
      return;
    }

    final ownerIdColumn = ownerMetadata.getIdColumn();
    if (ownerIdColumn == null) return;

    final mappedBy = relationship.getMappedBy();
    final isJoinTable = relationship.getJoinTable() != null ||
      relationship.getInverseJoinColumn() != null ||
      (mappedBy != null && target.getRelationshipByProperty(mappedBy)?.getJoinTable() != null);

    final ownerKeys = <Object?, Object>{};
    for (final entry in owners.entries) {
      ownerKeys[_converters.toColumn(entry.key, ownerIdColumn.getFieldType())] = entry.value;
    }
    if (ownerKeys.isEmpty) return;

    final grouped = isJoinTable
      ? await _fetchManyToManyRows(ownerMetadata, target, relationship, ownerKeys)
      : await _fetchOneToManyRows(ownerMetadata, target, relationship, ownerKeys);

    final property = relationship.getProperty();
    final declaresSet = relationship.getFieldType().toString().startsWith('Set');
    final elementReifier = MaterializedLibrary.lookupTypeReifier(
      type: relationship.getTargetEntity(),
    );

    for (final owner in ownerKeys.values) {
      final existing = ownerMetadata.readAttribute(owner, property);
      final children = grouped[owner] ?? const [];

      // Build a genuinely reified collection: a plain List<dynamic> cannot be
      // assigned to (or added to) a List<Entity> field.
      final typed = elementReifier == null
          ? null
          : declaresSet
              ? elementReifier.createSet(children)
              : elementReifier.createList(children);

      if (existing is List && typed is Iterable) {
        existing
          ..clear()
          ..addAll(typed);
        continue;
      }
      if (existing is Set && typed is Iterable) {
        existing
          ..clear()
          ..addAll(typed);
        continue;
      }
      if (typed != null) {
        ownerMetadata.writeAttribute(owner, property, typed);
        continue;
      }

      final collection = declaresSet ? <dynamic>{...children} : <dynamic>[...children];
      ownerMetadata.writeAttribute(owner, property, collection);
    }
  }

  /// {@template jetleaf_data_abstract_repository_fetch_element_collection}
  /// Loads one `@ElementCollection` for [owners] from its collection table.
  ///
  /// It selects the owner join column and value column for every owner in one
  /// query, groups rows by owner, converts each value with the element column
  /// metadata, and writes a reified `List` or `Set` back to the relationship
  /// property. Existing mutable collections are updated in place.
  ///
  /// ### Parameters
  /// - [ownerMetadata]: metadata of the owning entity.
  /// - [relationship]: the element-collection relationship.
  /// - [owners]: owner entities keyed by their converted id.
  ///
  /// ### Behavior
  /// Does nothing when the owner has no id column, no owners were supplied, or
  /// the dialect is not relational.
  /// {@endtemplate}
  Future<void> _fetchElementCollection(
    EntityMetadata<dynamic> ownerMetadata,
    RelationshipMetadata relationship,
    Map<Object?, Object> owners,
  ) async {
    final ownerIdColumn = ownerMetadata.getIdColumn();
    if (ownerIdColumn == null || owners.isEmpty || !_dialect.isRelational()) return;

    final dialect = _dialect;
    final parameterKeys = <Object?, Object>{};
    for (final entry in owners.entries) {
      parameterKeys[_converters.toColumn(entry.key, ownerIdColumn.getFieldType())] = entry.value;
    }
    if (parameterKeys.isEmpty) return;

    final table = dialect.escapeIdentifier(
      relationship.resolveCollectionTable(ownerMetadata.getTableName()),
    );
    final joinColumn = dialect.escapeIdentifier(
      relationship.resolveJoinColumn(ownerMetadata.getTableName(), ownerIdColumn.getName()),
    );
    final valueName = relationship.resolveValueColumn();
    final valueColumn = dialect.escapeIdentifier(valueName);
    final isMap = relationship.isMapCollection();
    final keyName = isMap ? relationship.resolveMapKeyColumn() : null;
    final keyColumn = keyName == null ? null : dialect.escapeIdentifier(keyName);
    final parameters = parameterKeys.keys.toList(growable: false);

    final projection = keyColumn == null
        ? '$valueColumn AS __value'
        : '$keyColumn AS __key, $valueColumn AS __value';
    final sql = 'SELECT $joinColumn AS __owner_id, $projection '
        'FROM $table WHERE $joinColumn IN (${_inPlaceholders(dialect, parameters.length)})';
    final result = await getActiveClient().query(sql, parameters: parameters);

    final grouped = <Object?, List<({Object? key, Object? value})>>{};
    for (final row in result.getRows()) {
      final owner = _ownerForKey(parameterKeys, _rowValue(row, '__owner_id'));
      if (owner == null) continue;
      grouped
          .putIfAbsent(owner, () => [])
          .add((key: keyName == null ? null : _rowValue(row, '__key'), value: _rowValue(row, '__value')));
    }

    final valueMetadata = ColumnMetadata(
      name: valueName,
      property: relationship.getProperty(),
      fieldType: relationship.getTargetEntity(),
    );
    final keyMetadata = keyName == null
        ? null
        : ColumnMetadata(
            name: keyName,
            property: relationship.getProperty(),
            fieldType: relationship.getMapKeyType()!,
          );
    final elementReifier = MaterializedLibrary.lookupTypeReifier(
      type: relationship.getTargetEntity(),
    );
    final keyReifier = keyMetadata == null
        ? null
        : MaterializedLibrary.lookupTypeReifier(type: keyMetadata.getFieldType());
    final declaresSet = relationship.getFieldType().toString().startsWith('Set');
    final property = relationship.getProperty();

    for (final owner in parameterKeys.values) {
      final entries = grouped[owner] ?? const [];
      final existing = ownerMetadata.readAttribute(owner, property);

      if (keyMetadata != null) {
        final converted = <Object?, Object?>{
          for (final entry in entries)
            if (entry.key != null && entry.value != null)
              _converters.fromColumnValue(keyMetadata, entry.key):
                  _converters.fromColumnValue(valueMetadata, entry.value),
        };
        final typed = keyReifier == null || elementReifier == null
            ? null
            : keyReifier.createMapWithValue(elementReifier, converted);

        if (existing is Map && typed is Map) {
          existing
            ..clear()
            ..addAll(typed);
        } else {
          ownerMetadata.writeAttribute(owner, property, typed ?? converted);
        }
        continue;
      }

      final converted = [
        for (final entry in entries)
          if (entry.value != null) _converters.fromColumnValue(valueMetadata, entry.value),
      ];
      final typed = elementReifier == null
          ? null
          : declaresSet
              ? elementReifier.createSet(converted)
              : elementReifier.createList(converted);

      if (existing is List && typed is Iterable) {
        existing
          ..clear()
          ..addAll(typed);
      } else if (existing is Set && typed is Iterable) {
        existing
          ..clear()
          ..addAll(typed);
      } else {
        ownerMetadata.writeAttribute(owner, property, typed ?? converted);
      }
    }
  }

  /// {@template jetleaf_data_abstract_repository_fetch_one_to_many_rows}
  /// Batch-loads a one-to-many collection through its foreign-key column.
  ///
  /// The owner ids are bound once in an `IN` list; the foreign-key column of
  /// every returned child row is read from the raw row (it may be a join column
  /// that is not mapped as an entity column) and used to group children.
  ///
  /// ### Parameters
  /// - [ownerMetadata]: metadata of the owner entities.
  /// - [target]: metadata of the child entities.
  /// - [relationship]: the one-to-many relationship.
  /// - [ownerKeys]: owner entities keyed by their converted id.
  ///
  /// ### Returns
  /// Child entities grouped by owner, or an empty map when no foreign-key
  /// column can be resolved.
  ///
  /// ### Notes
  /// The soft-delete predicate is appended to the generated SQL, and a fresh
  /// [EntityRowMapper] for [target] maps each child row.
  /// {@endtemplate}
  Future<Map<Object?, List<dynamic>>> _fetchOneToManyRows(
    EntityMetadata<dynamic> ownerMetadata,
    EntityMetadata<dynamic> target,
    RelationshipMetadata relationship,
    Map<Object?, Object> ownerKeys,
  ) async {
    final foreignKey = _foreignKeyColumn(ownerMetadata, target, relationship);
    if (foreignKey == null) return {};

    final fkColumn = target.getColumnByName(foreignKey);
    final parameterKeys = <Object?, Object>{};
    for (final entry in ownerKeys.entries) {
      parameterKeys[_converters.toColumn(
        entry.key,
        fkColumn?.getFieldType() ?? ownerMetadata.getIdColumn()!.getFieldType(),
      )] = entry.value;
    }

    final dialect = _dialect;
    final parameters = parameterKeys.keys.toList(growable: false);
    final sql = StringBuffer('SELECT * FROM ${dialect.getQualifiedTable(target)}'
        ' WHERE ${dialect.escapeIdentifier(foreignKey)} '
        'IN (${_inPlaceholders(dialect, parameters.length)})');
    _appendSoftDeleteSql(sql, parameters, target, dialect);

    final result = await getActiveClient().query(sql.toString(), parameters: parameters);
    final mapper = EntityRowMapper<dynamic>(target, _converters, _dialect.getMetadataRegistry());
    final grouped = <Object?, List<dynamic>>{};
    for (final row in result.getRows()) {
      final owner = _ownerForKey(parameterKeys, _rowValue(row, foreignKey));
      if (owner == null) continue;
      grouped.putIfAbsent(owner, () => []).add(mapper.mapRow(row));
    }
    return grouped;
  }

  /// {@template jetleaf_data_abstract_repository_fetch_many_to_many_rows}
  /// Batch-loads a many-to-many collection through its join table.
  ///
  /// One query joins the target table to the join table and projects the owner
  /// key as an extra `__owner_id` column, so every child row can be grouped
  /// without a query per owner.
  ///
  /// ### Parameters
  /// - [ownerMetadata]: metadata of the owner entities.
  /// - [target]: metadata of the target entities.
  /// - [relationship]: the collection relationship.
  /// - [ownerKeys]: owner entities keyed by their converted id.
  ///
  /// ### Returns
  /// Target entities grouped by owner.
  ///
  /// ### Notes
  /// When the relationship is the inverse side (`mappedBy`), the owning
  /// relationship supplies the join table and its column names. Any missing
  /// piece is derived from the table names and id columns, so a conventionally
  /// named join table works without explicit configuration. The soft-delete
  /// predicate is appended to the generated SQL.
  /// {@endtemplate}
  Future<Map<Object?, List<dynamic>>> _fetchManyToManyRows(
    EntityMetadata<dynamic> ownerMetadata,
    EntityMetadata<dynamic> target,
    RelationshipMetadata relationship,
    Map<Object?, Object> ownerKeys,
  ) async {
    final dialect = _dialect;
    var joinTable = relationship.getJoinTable();
    var ownerForeignKey = relationship.getJoinColumn();
    var targetForeignKey = relationship.getInverseJoinColumn();

    final mappedBy = relationship.getMappedBy();
    if (mappedBy != null) {
      final owning = target.getRelationshipByProperty(mappedBy);
      if (owning != null) {
        joinTable = owning.getJoinTable() ?? joinTable;
        ownerForeignKey = owning.getInverseJoinColumn() ?? ownerForeignKey;
        targetForeignKey = owning.getJoinColumn() ?? targetForeignKey;
      }
    }

    final targetId = target.getIdColumn()?.getName() ?? 'id';

    // Normalize deriving defaults to the owning side so an inverse query uses
    // the same join table and column names as the owning write path.
    final inverse = mappedBy != null;
    final owningMetadata = inverse ? target : ownerMetadata;
    final inverseMetadata = inverse ? ownerMetadata : target;
    final owningId = owningMetadata.getIdColumn()?.getName() ?? 'id';
    final inverseId = inverseMetadata.getIdColumn()?.getName() ?? 'id';

    joinTable ??= '${_snake(owningMetadata.getTableName())}_${_snake(inverseMetadata.getTableName())}';
    ownerForeignKey ??= '${_snake(inverseMetadata.getTableName())}_$inverseId';
    targetForeignKey ??= '${_snake(owningMetadata.getTableName())}_$owningId';

    final parameterKeys = <Object?, Object>{};
    for (final entry in ownerKeys.entries) {
      parameterKeys[_converters.toColumn(entry.key, ownerMetadata.getIdColumn()!.getFieldType())] = entry.value;
    }

    final parameters = parameterKeys.keys.toList(growable: false);
    final marker = '__owner_id';
    final sql = StringBuffer(
      'SELECT t.*, ${dialect.escapeIdentifier('jt')}.${dialect.escapeIdentifier(ownerForeignKey)} '
      'AS ${dialect.escapeIdentifier(marker)} '
      'FROM ${dialect.getQualifiedTable(target)} AS ${dialect.escapeIdentifier('t')} '
      'INNER JOIN ${dialect.escapeIdentifier(joinTable)} AS ${dialect.escapeIdentifier('jt')} '
      'ON ${dialect.escapeIdentifier('jt')}.${dialect.escapeIdentifier(targetForeignKey)} '
      '= ${dialect.escapeIdentifier('t')}.${dialect.escapeIdentifier(targetId)} '
      'WHERE ${dialect.escapeIdentifier('jt')}.${dialect.escapeIdentifier(ownerForeignKey)} '
      'IN (${_inPlaceholders(dialect, parameters.length)})',
    );
    _appendSoftDeleteSql(sql, parameters, target, dialect);

    final result = await getActiveClient().query(sql.toString(), parameters: parameters);
    final mapper = EntityRowMapper<dynamic>(target, _converters, _dialect.getMetadataRegistry());
    final grouped = <Object?, List<dynamic>>{};
    for (final row in result.getRows()) {
      final owner = _ownerForKey(parameterKeys, _rowValue(row, marker));
      if (owner == null) continue;
      grouped.putIfAbsent(owner, () => []).add(mapper.mapRow(row));
    }
    return grouped;
  }

  /// {@template jetleaf_data_abstract_repository_foreign_key_column}
  /// Resolves the child foreign-key column name for a one-to-many relationship.
  ///
  /// Resolution order: the column mapped by `mappedBy`, then the join column of
  /// the child relationship named by `mappedBy` (falling back to a derived
  /// `<mappedBy>_<id>` name), then the relationship's own join column.
  ///
  /// ### Parameters
  /// - [ownerMetadata]: metadata of the owner entities.
  /// - [target]: metadata of the child entities.
  /// - [relationship]: the one-to-many relationship.
  ///
  /// ### Returns
  /// The foreign-key column name, or `null` when none can be determined.
  /// {@endtemplate}
  String? _foreignKeyColumn(
    EntityMetadata<dynamic> ownerMetadata,
    EntityMetadata<dynamic> target,
    RelationshipMetadata relationship,
  ) {
    final mappedBy = relationship.getMappedBy();
    if (mappedBy != null) {
      final column = target.getColumnByProperty(mappedBy);
      if (column != null) return column.getName();

      final childRelationship = target.getRelationshipByProperty(mappedBy);
      if (childRelationship != null) {
        return childRelationship.getJoinColumn() ??
            '${_snake(mappedBy)}_${target.getIdColumn()?.getName() ?? 'id'}';
      }
    }

    return relationship.getJoinColumn();
  }

  /// {@template jetleaf_data_abstract_repository_in_placeholders}
  /// Renders `count` bind placeholders in the dialect's parameter style.
  ///
  /// Used by the collection fetch queries, which build their `IN (...)` list
  /// by hand instead of going through the query renderer.
  ///
  /// ### Parameters
  /// - [dialect]: the SQL dialect.
  /// - [count]: number of placeholders.
  ///
  /// ### Returns
  /// `?, ?, ...` for question-mark dialects or `$1, $2, ...` for
  /// dollar-numbered ones.
  /// {@endtemplate}
  String _inPlaceholders(DatabaseDialect dialect, int count) => [
    for (var i = 0; i < count; i++) dialect.getPlaceholder(i),
  ].join(', ');

  /// {@template jetleaf_data_abstract_repository_append_soft_delete_sql}
  /// Appends the soft-delete predicate (if any) to a raw batch query.
  ///
  /// It writes `AND <column> = ?` with the converted active value, or
  /// `AND <column> IS NULL` when the active value is `null`, and adds the
  /// parameter to [parameters]. It is a no-op when the entity does not use soft
  /// deletes or has no soft-delete column.
  ///
  /// ### Parameters
  /// - [buffer]: the SQL being built; the predicate is appended to it.
  /// - [parameters]: the positional parameters; one value may be added.
  /// - [metadata]: metadata of the queried entity.
  /// - [dialect]: the dialect used to escape the column name.
  /// {@endtemplate}
  void _appendSoftDeleteSql(
    StringBuffer buffer,
    List<Object?> parameters,
    EntityMetadata<dynamic> metadata,
    DatabaseDialect dialect,
  ) {
    if (!metadata.isSoftDeleteEnabled()) return;
    final column = metadata.getSoftDeleteColumn();
    if (column == null) return;

    final active = metadata.getSoftDeleteActiveValue();
    if (active == null) {
      buffer.write(' AND ${dialect.escapeIdentifier(column.getName())} IS NULL');
      return;
    }

    final placeholder = dialect.getPlaceholder(parameters.length);
    buffer.write(' AND ${dialect.escapeIdentifier(column.getName())} = $placeholder');
    parameters.add(_converters.toColumnValue(column, active));
  }

  /// {@template jetleaf_data_abstract_repository_owner_for_key}
  /// Returns the owner stored for a raw foreign-key value, tolerating differing
  /// numeric or string representations between the driver and the id values.
  ///
  /// It first tries an exact map lookup, then compares each candidate with
  /// `==`, numeric equality and `toString()` equality. That covers drivers that
  /// return `int64` ids for keys registered as `int` or `String`.
  ///
  /// ### Parameters
  /// - [owners]: owner entities keyed by their converted id.
  /// - [key]: the raw foreign-key value from a result row.
  ///
  /// ### Returns
  /// The matching owner, or `null` when [key] is `null` or nothing matches.
  /// {@endtemplate}
  Object? _ownerForKey(Map<Object?, Object> owners, Object? key) {
    if (key == null) return null;
    if (owners.containsKey(key)) return owners[key];

    for (final entry in owners.entries) {
      final candidate = entry.key;
      if (candidate == key) return entry.value;
      if (candidate is num && key is num && candidate == key) return entry.value;
      if (candidate?.toString() == key.toString()) return entry.value;
    }
    return null;
  }

  /// {@template jetleaf_data_abstract_repository_row_value}
  /// Reads a row value by column name, preferring an exact match and then
  /// ignoring case and underscores.
  ///
  /// The fallback normalizes both sides by lowercasing and removing `_`, so a
  /// driver that returns `OWNER_ID` still matches `owner_id`.
  ///
  /// ### Parameters
  /// - [row]: the raw result row.
  /// - [column]: the column name to read.
  ///
  /// ### Returns
  /// The value, or `null` when the column is absent.
  /// {@endtemplate}
  Object? _rowValue(Map<String, Object?> row, String column) {
    if (row.containsKey(column)) return row[column];

    final wanted = column.toLowerCase().replaceAll('_', '');
    for (final entry in row.entries) {
      if (entry.key.toLowerCase().replaceAll('_', '') == wanted) return entry.value;
    }
    return null;
  }

  /// {@template jetleaf_data_abstract_repository_snake}
  /// Converts a camelCase or PascalCase name to snake_case for derived
  /// table/column names.
  ///
  /// An underscore is inserted between a lowercase letter or digit and a
  /// following uppercase letter, then the result is lowercased - for example
  /// `OrderItem` becomes `order_item`.
  ///
  /// ### Parameters
  /// - [value]: the identifier to convert.
  ///
  /// ### Returns
  /// The snake_case form.
  /// {@endtemplate}
  String _snake(String value) => value
      .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (match) => '${match[1]}_${match[2]}')
      .toLowerCase();

  /// {@template jetleaf_data_abstract_repository_count_by_criteria}
  /// Counts the rows or documents matching [criteria].
  ///
  /// For a document dialect it calls `countDocuments` with the built filter.
  /// For SQL it executes the rendered statement and reads the first numeric
  /// value of the first row.
  ///
  /// ### Parameters
  /// - [criteria]: the count criteria; a soft-delete predicate is merged in
  ///   first.
  ///
  /// ### Returns
  /// The count, or `0` when the statement returns no rows or the first value
  /// is not numeric.
  ///
  /// ### Notes
  /// The SQL path assumes the statement projects a single numeric column - use
  /// the count criteria ([QueryCriteria.count]), not a select.
  /// {@endtemplate}
  Future<int> countByCriteria(QueryCriteria criteria) async {
    final effective = _applySoftDeleteFilter(_metadata, _converters, criteria);
    if (_dialect is DocumentDialect) {
      final filter = _dialect.buildFilterDocument(effective);
      return getActiveClient().countDocuments(_metadata.getTableName(), filter);
    }

    final rendered = _dialect.renderQuery(effective);
    final result = await getActiveClient().query(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );
    if (result.getRows().isEmpty) {
      return 0;
    }

    final firstRow = result.getRows().first;
    final value = firstRow.values.firstOrNull;
    return value is num ? value.toInt() : 0;
  }

  /// {@template jetleaf_data_abstract_repository_from_document}
  /// Returns a shallow copy of a document map.
  ///
  /// The copy lets the row mapper normalize keys without mutating the map owned
  /// by the driver.
  ///
  /// ### Parameters
  /// - [document]: the document returned by the document client.
  ///
  /// ### Returns
  /// A new map with the same entries; nested values are shared, not copied.
  /// {@endtemplate}
  Map<String, Object?> _fromDocument(Map<String, Object?> document) => Map<String, Object?>.from(document);
}