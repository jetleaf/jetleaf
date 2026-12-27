import 'dart:convert';

import 'package:jetleaf_core/lang.dart';

import '../../dialect/base/database_dialect.dart';
import '../../dialect/base/document_dialect.dart';
import '../../annotation/document.dart';
import '../../annotation/inheritance.dart';
import '../../annotation/query.dart';
import '../../annotation/query_advanced.dart';
import '../../driver/client/database_client.dart';
import '../../driver/client/query_result.dart';
import '../../driver/execution/row_cursor.dart';
import '../../driver/execution/statement_options.dart';
import '../../driver/execution/tailable_query_client.dart';
import '../../driver/mapping/entity_row_mapper.dart';
import '../../exception/result_exception.dart';
import '../../exception/mapping_exception.dart';
import '../../mapping/default_type_converter_registry.dart';
import '../../mapping/entity_metadata.dart';
import '../../paging/page.dart';
import '../../paging/page_request.dart';
import '../../paging/pageable.dart';
import '../../paging/simple_page.dart';
import '../../paging/sort.dart';
import '../../query/jql/jql_parser.dart';
import '../../query/jql/jql_translator.dart';
import '../../query/parameter_binder.dart';
import '../../query/part.dart';
import '../../query/part_tree.dart';
import '../../query/query_criteria.dart';
import '../../persistence/persistence_context_holder.dart';
import '../../persistence/reference/document_reference_resolver.dart';
import '../../query/query_method.dart';
import '../../transaction/holder/zone_transaction_holder.dart';
import '../core/simple_jetleaf_repository.dart';
import '../query_lookup_strategy.dart';
import './dynamic_projection.dart';
import './repository_fragments.dart';

export './dynamic_projection.dart';
export './repository_fragments.dart';

part '_dispatching_crud_repository.dart';
part '_querying_repository.dart';

/// {@template jetleaf_page_factory}
/// Builds a [Page] for a repository entity from already-mapped rows.
///
/// The proxy uses it for derived queries that return [Page] or [Slice]. A
/// repository's generic arguments are reified at runtime (for example
/// `JetleafRepository<Account, String>`), so the executor can supply a factory
/// that creates a real `Page<Account>` instead of the dynamically typed
/// `SimplePage<dynamic>` the proxy would otherwise return. The static return
/// type here stays [Page]`<dynamic>`; the value's runtime type carries the
/// entity type.
///
/// ### Parameters
/// - [rows]: the mapped entity instances for this page.
/// - [pageable]: the effective page request - the caller's [Pageable], or a
///   default `PageRequest(0, 20)` when none was supplied.
/// - [total]: the total number of matching rows for a [Page], or the number of
///   rows in this chunk for a [Slice].
///
/// ### Returns
/// A [Page] over [rows]. The proxy also uses it for a [Slice] return kind, so
/// build a page whose content is the chunk in that case.
///
/// ### Example
/// ```dart
/// final PageFactory accountPageFactory = (rows, pageable, total) =>
///     SimplePage<Account>(rows.whereType<Account>(), pageable, total);
/// ```
/// {@endtemplate}
typedef PageFactory = Page<dynamic> Function(List<dynamic> rows, Pageable pageable, int total);

/// {@template jetleaf_proxyable_repository}
/// The runtime implementation behind a repository contract.
///
/// Calls to a `@Repository` pod are intercepted and routed through this class:
/// a call is first matched against the standard CRUD operations, then parsed
/// as a derived query or a declared `@Query`, executed through the dialect,
/// and mapped back to entities.
///
/// It combines three layers:
/// - [_DispatchingCrudRepository] for standard CRUD methods;
/// - [_QueryingRepository] for `:name` expansion and dialect rendering;
/// - the execution helpers in this file, which build criteria, render them
///   with the dialect and map rows to entity instances.
///
/// It also exposes [invokeMethod] for callers that already hold a reflected
/// [Method], such as the default repository executor.
///
/// ### See Also
/// - [QueryMethod]
/// - [ParameterBinder]
/// - [EntityRowMapper]
/// {@endtemplate}
final class ProxyableRepository extends _QueryingRepository with EqualsAndHashCode {
  /// {@template jetleaf_proxyable_repository_class}
  /// Reflective class descriptor for [ProxyableRepository].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<ProxyableRepository>()` comparisons and type lookups work without
  /// mirrors.
  /// {@endtemplate}
  static final Class<ProxyableRepository> CLASS = Class<ProxyableRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_proxyable_repository_repository_class}
  /// The repository contract this proxy stands in for.
  ///
  /// It is used to look up a reflected [Method] by name and to describe the
  /// proxy in diagnostics.
  /// {@endtemplate}
  final Class<dynamic> _repositoryClass;

  /// {@template jetleaf_proxyable_repository_client}
  /// The client used when no transaction-bound connection is active.
  ///
  /// A [DatabaseClient] is the execution boundary: it runs queries and
  /// statements, exposes transaction control and document operations, and is
  /// normally backed by a pooled connection. Inside a transaction the proxy
  /// uses the zone-bound connection instead of this one.
  /// {@endtemplate}
  final DatabaseClient _client;

  /// {@template jetleaf_proxyable_repository_binder}
  /// Binds method arguments to query parameters.
  ///
  /// It is created with the default [TypeConverterRegistry], which converts
  /// Dart values to their column representations and is shared with the rest
  /// of the data layer. The binder is stateless between calls.
  /// {@endtemplate}
  final ParameterBinder _binder = ParameterBinder();

  /// {@template jetleaf_proxyable_repository_page_factory}
  /// Optional factory that builds a page typed for the repository entity.
  ///
  /// The executor supplies it from the repository instance, whose generic
  /// arguments are reified (`JetleafRepository<Account, String>`), so the
  /// produced object is a real `Page<Account>` rather than
  /// `SimplePage<dynamic>`. Without it the proxy falls back to the dynamic
  /// page.
  /// {@endtemplate}
  final PageFactory? _pageFactory;

  /// {@template jetleaf_proxyable_repository_lookup_strategy}
  /// Optional strategy deciding between declared and derived execution.
  ///
  /// `null` keeps the framework default. The strategy cannot affect CRUD
  /// dispatch, which runs before [QueryMethod] is built.
  /// {@endtemplate}
  final RepositoryQueryLookupStrategy? _lookupStrategy;

  /// {@template jetleaf_proxyable_repository_fragments}
  /// Optional runtime fragment composition.
  ///
  /// When supplied, a method the CRUD dispatcher does not handle is first
  /// offered to the fragment implementations. This mirrors generated
  /// repositories, which inject fragment implementations as dependencies and
  /// delegate to them, for hand-written repositories that compose fragments
  /// without code generation.
  /// {@endtemplate}
  final RepositoryFragments? _fragments;

  /// {@template jetleaf_proxyable_repository_constructor}
  /// Creates a proxy for [repositoryClass].
  ///
  /// ### Parameters
  /// - [repositoryClass]: the contract being proxied.
  /// - [metadata]: the entity metadata.
  /// - [client]: the fallback client.
  /// - [dialect]: the rendering dialect.
  /// - [simple]: the backing repository. When omitted, a
  ///   [SimpleJetleafRepository] is created from the metadata, client and
  ///   dialect.
  /// - [pageFactory]: optional strongly typed page factory; see
  ///   [_pageFactory].
  /// - [lookupStrategy]: optional strategy deciding between declared and
  ///   derived query execution; see [_lookupStrategy].
  /// - [fragments]: optional runtime fragment composition; see [_fragments].
  /// {@endtemplate}
  ProxyableRepository({
    required Class<dynamic> repositoryClass,
    required super.metadata,
    required DatabaseClient client,
    required super.dialect,
    SimpleJetleafRepository<dynamic, Object?>? simple,
    PageFactory? pageFactory,
    RepositoryQueryLookupStrategy? lookupStrategy,
    RepositoryFragments? fragments,
  })  : _repositoryClass = repositoryClass,
        _client = client,
        _pageFactory = pageFactory,
        _lookupStrategy = lookupStrategy,
        _fragments = fragments,
        super(simple: simple ?? SimpleJetleafRepository<dynamic, Object?>(metadata, client, dialect));

  /// {@template jetleaf_proxyable_repository_get_repository_class}
  /// Returns the reflective [Class] of the proxied repository contract.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the type's
  /// name, qualified name and package, and gives access to its members,
  /// annotations and supertypes. Here it describes the repository contract
  /// (usually a user type extending `Repository<T, ID>`), which is why it is
  /// used to look up a [Method] by name during interception and to name the
  /// proxy in diagnostics.
  ///
  /// ### Returns
  /// The contract type supplied at construction.
  ///
  /// ### See Also
  /// - [invokeMethod], which receives a method reflected from this type.
  /// {@endtemplate}
  Class<dynamic> getRepositoryClass() => _repositoryClass;

  /// {@template jetleaf_proxyable_repository_get_metadata}
  /// Returns the [EntityMetadata] for the proxied entity.
  ///
  /// Entity metadata is the mapped description of one `@Entity`: its table
  /// name, columns and their property mapping, id/version/auditing columns,
  /// relationships, indexes and the insert/update/select column sets. The
  /// dialect renders statements from it, and the row mapper uses it to rebuild
  /// entity instances.
  ///
  /// ### Returns
  /// The same metadata the backing repository uses.
  ///
  /// ### See Also
  /// - [EntityRowMapper]
  /// - [DatabaseDialect]
  /// {@endtemplate}
  EntityMetadata<dynamic> getMetadata() => metadata;

  /// {@template jetleaf_proxyable_repository_get_client}
  /// Returns the fallback [DatabaseClient].
  ///
  /// A [DatabaseClient] is the execution boundary below the dialect: it runs
  /// `query`/`execute`, exposes transaction control and document operations,
  /// and is normally backed by a pooled connection. This getter returns the
  /// client the proxy was built with; inside a transaction, statements use the
  /// zone-bound connection instead.
  ///
  /// ### Returns
  /// The client supplied at construction.
  ///
  /// ### See Also
  /// - [_getAmbientClient], which chooses between this client and the
  ///   transaction-bound connection.
  /// {@endtemplate}
  DatabaseClient getClient() => _client;

  /// {@template jetleaf_proxyable_repository_get_dialect}
  /// Returns the [DatabaseDialect] producing SQL or document queries.
  ///
  /// A dialect is the engine-specific half of the data layer: it escapes
  /// identifiers, renders a [QueryCriteria] into a [RenderedQuery] (SQL text
  /// plus parameters, or a document filter), builds DDL, and supplies the type
  /// mapper. The concrete type decides the execution path here: a
  /// [DocumentDialect] uses document operations, a relational [DatabaseDialect] renders SQL.
  ///
  /// ### Returns
  /// The dialect supplied at construction.
  /// {@endtemplate}
  DatabaseDialect getDialect() => dialect;

  /// {@template jetleaf_proxyable_repository_get_simple_repository}
  /// Returns the underlying [SimpleJetleafRepository].
  ///
  /// [SimpleJetleafRepository] is the concrete entity repository that
  /// implements the full contract - CRUD, paging, batch operations and query
  /// execution - on top of entity metadata, a client, a dialect, the type
  /// converters and an optional auditor provider. The proxy reuses it for both
  /// standard CRUD dispatch and derived-query execution.
  ///
  /// ### Returns
  /// The repository supplied at construction, or the one created for the
  /// metadata, client and dialect.
  ///
  /// ### See Also
  /// - [JetleafRepository] for the contract it implements.
  /// {@endtemplate}
  SimpleJetleafRepository<dynamic, Object?> getSimpleRepository() => simple;

  /// {@template jetleaf_proxyable_repository_get_fragments}
  /// Returns the runtime fragment composition, or `null` when none was
  /// supplied.
  ///
  /// Fragments are non-repository interfaces composed into a repository
  /// contract. Their implementations are dispatched before query derivation,
  /// so fragment methods do not need to follow the derived-query grammar.
  /// {@endtemplate}
  RepositoryFragments? getFragments() => _fragments;

  @override
  List<Object?> equalizedProperties() => [_repositoryClass, _fragments];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final memberName = _symbolName(invocation.memberName);

    if (memberName == 'toString') {
      return toString();
    }

    if (memberName == 'hashCode') {
      return hashCode;
    }

    if (memberName == '==') {
      return invocation.positionalArguments.isNotEmpty && this == invocation.positionalArguments.first;
    }

    final method = _repositoryClass.getMethod(memberName);
    if (method != null && _returnsStream(method)) {
      return _dispatchStream(
        memberName,
        method,
        invocation.positionalArguments,
        invocation.namedArguments,
      );
    }

    return _dispatchAsync(
      memberName,
      invocation.positionalArguments,
      invocation.namedArguments,
    );
  }

  /// {@template jetleaf_proxyable_repository_annotation_method}
  /// Returns the method that carries the query-shaping annotations.
  ///
  /// The generated proxy method copies `@Query`/`@Modifying` but not every
  /// advanced annotation. When the proxy method lacks them, the matching
  /// method on one of the proxy's interfaces is used instead.
  ///
  /// ### Parameters
  /// - [method]: the reflected proxy method.
  ///
  /// ### Returns
  /// [method] or a contract method with richer annotations.
  ///
  /// ### Behavior
  /// The method's own annotations win. Otherwise the proxy's repository class,
  /// its interfaces and its superclasses are searched in order for a method of
  /// the same name carrying [Lock], [EntityGraph], [Procedure], [QueryHint],
  /// [QueryHints] or a [TailableQuery] annotation; the first match is returned,
  /// and [method] is the fallback.
  /// {@endtemplate}
  Method _annotationMethod(Method method) {
    bool interesting(Method candidate) =>
      candidate.getDirectAnnotation<Lock>() != null ||
      candidate.getDirectAnnotation<EntityGraph>() != null ||
      candidate.getDirectAnnotation<Procedure>() != null ||
      candidate.getDirectAnnotation<QueryHint>() != null ||
      candidate.getDirectAnnotation<QueryHints>() != null ||
      candidate.getAllDirectAnnotations().any(_isTailableAnnotation);

    if (interesting(method)) return method;

    final name = method.getName();
    final candidates = <Class>[_repositoryClass, ..._repositoryClass.getInterfaces()];
    Class? current = _repositoryClass.getSuperClass();
    while (current != null) {
      candidates.add(current);
      current = current.getSuperClass();
    }


    for (final contract in candidates) {
      final candidate = contract.getMethod(name);
      if (candidate != null && interesting(candidate)) {
        return candidate;
      }
    }

    return method;
  }

  /// {@template jetleaf_proxyable_repository_query_hints}
  /// Collects the `@QueryHint`/`@QueryHints` values declared on [queryMethod].
  ///
  /// The method is the annotation-bearing contract method resolved by
  /// [_annotationMethod], so hints declared on an interface are seen even when
  /// the generated proxy method does not copy them. A single `@QueryHint` is
  /// applied first, then the grouped `@QueryHints` in declaration order, so a
  /// later hint with the same name overrides an earlier one.
  ///
  /// ### Parameters
  /// - [queryMethod]: the analyzed repository method, or `null`.
  ///
  /// ### Returns
  /// A mutable map from hint name to value, empty when none are declared.
  /// {@endtemplate}
  Map<String, Object?> _queryHints(QueryMethod? queryMethod) {
    final method = queryMethod?.getMethod();
    if (method == null) return <String, Object?>{};

    final hints = <String, Object?>{};
    final single = method.getDirectAnnotation<QueryHint>();
    if (single != null) hints[single.name] = single.value;
    final grouped = method.getDirectAnnotation<QueryHints>();
    if (grouped != null) {
      for (final hint in grouped.getValue()) {
        hints[hint.name] = hint.value;
      }
    }
    return hints;
  }

  /// {@template jetleaf_proxyable_repository_tailable}
  /// Returns the `@Tailable` annotation on [queryMethod], if any.
  ///
  /// The annotation is recognised through the engine-neutral [TailableQuery]
  /// contract rather than by importing the document engine, so the proxy works
  /// with any engine that implements it.
  ///
  /// ### Parameters
  /// - [queryMethod]: the analyzed repository method, or `null`.
  ///
  /// ### Returns
  /// The first tailable annotation, or `null`.
  /// {@endtemplate}
  TailableQuery? _tailable(QueryMethod? queryMethod) {
    final method = queryMethod?.getMethod();
    if (method == null) return null;
    for (final annotation in method.getAllDirectAnnotations()) {
      try {
        final instance = annotation.getInstance<Object>();
        if (instance is TailableQuery) return instance;
      } on Object {
        // An annotation whose constructor cannot be materialized is not a
        // tailable marker for this call.
      }
    }
    return null;
  }

  /// {@template jetleaf_proxyable_repository_is_tailable_annotation}
  /// Whether [annotation] materializes to a [TailableQuery].
  ///
  /// Reflection hands back an annotation wrapper, not the annotation instance,
  /// so the marker interface can only be tested after [Annotation.getInstance].
  /// A constructor that cannot be materialized is treated as not tailable.
  /// {@endtemplate}
  bool _isTailableAnnotation(Annotation annotation) {
    try {
      return annotation.getInstance<Object>() is TailableQuery;
    } on Object {
      return false;
    }
  }

  /// {@template jetleaf_proxyable_repository_stream_tailable}
  /// Streams entities from a tailable cursor.
  ///
  /// The generator defers every check and the cursor open until the caller
  /// listens. Rows are mapped to entities as they arrive and the driver's
  /// stream is left open until the subscription is cancelled.
  ///
  /// ### Parameters
  /// - [criteria]: the select criteria carrying the filter.
  /// - [tailable]: the annotation's await-data and poll-time settings.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities.
  ///
  /// ### Throws
  /// On listen, [UnsupportedOperationException] when the dialect is not a
  /// document dialect or the client does not implement [TailableQueryClient].
  /// {@endtemplate}
  Stream<dynamic> _streamTailable(QueryCriteria criteria, TailableQuery tailable) {
    if (dialect is! DocumentDialect) {
      return Stream.error(
        UnsupportedOperationException(
          '@Tailable requires a document dialect, but ${dialect.getName()} is relational',
        ),
      );
    }
    return _streamTailableFilter(
      (dialect as DocumentDialect).buildFilterDocument(criteria),
      tailable,
    );
  }

  /// {@template jetleaf_proxyable_repository_stream_tailable_filter}
  /// Streams entities from a tailable cursor over an already-built [filter].
  ///
  /// Used by both the derived and the declared document paths. The generator
  /// opens the cursor on listen and maps each document to an entity.
  ///
  /// ### Parameters
  /// - [filter]: the document filter to tail.
  /// - [tailable]: the annotation's await-data and poll-time settings.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities.
  ///
  /// ### Throws
  /// On listen, [UnsupportedOperationException] when the client does not
  /// implement [TailableQueryClient].
  /// {@endtemplate}
  Stream<dynamic> _streamTailableFilter(Map<String, Object?> filter, TailableQuery tailable) async* {
    final client = _getAmbientClient();
    if (client is! TailableQueryClient) {
      throw UnsupportedOperationException(
        '@Tailable requires a client with tailable-cursor support, but '
        '${client.runtimeType} does not implement TailableQueryClient.',
      );
    }

    final mapper = EntityRowMapper<dynamic>(metadata);
    final stream = (client as TailableQueryClient).tailDocuments(
      metadata.getTableName(),
      filter,
      awaitData: tailable.isAwaitData(),
      maxAwaitTimeMS: tailable.getMaxAwaitTimeMS(),
    );
    await for (final row in stream) {
      yield mapper.mapRow(row);
    }
  }

  /// {@template jetleaf_proxyable_repository_resolve_document_references}
  /// Resolves eager `@DBRef` properties on [entities] after mapping.
  ///
  /// Lazy references keep their identifier stub; eager ones are loaded through
  /// [DocumentReferenceResolver], which caches per pass and terminates cycles.
  /// A no-op for a relational dialect or an empty result.
  ///
  /// ### Parameters
  /// - [entities]: the mapped entities to complete in place.
  /// {@endtemplate}
  Future<void> _resolveDocumentReferences(Iterable<Object?> entities) async {
    final owners = entities.whereType<Object>();
    if (dialect is! DocumentDialect || owners.isEmpty) return;
    await DocumentReferenceResolver(
      registry: dialect.getMetadataRegistry(),
      converters: DefaultTypeConverterRegistry.getSharedInstance(),
      client: _getAmbientClient(),
      context: PersistenceContextHolder.getCurrent(),
    ).resolveAll(owners);
  }

  /// {@template jetleaf_proxyable_repository_delete_hierarchy_by_criteria}
  /// Deletes the rows matching a hierarchy delete through the repository's
  /// multi-table fan-out.
  ///
  /// A single `DELETE` cannot span the tables of a joined hierarchy or a
  /// table-per-class root. Instead the matching identifiers are selected with
  /// the same predicate and handed to [SimpleJetleafRepository.deleteAllById],
  /// which removes collection and join rows first and then each hierarchy table
  /// leaf-to-root inside one write scope (savepoint inside a transaction).
  ///
  /// ### Parameters
  /// - [criteria]: the delete criteria.
  /// - [methodName]: used in diagnostics.
  ///
  /// ### Returns
  /// The number of deleted identifiers, or `null` when the entity is not a
  /// multi-table hierarchy and the caller should render one statement.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the entity has no id column.
  /// {@endtemplate}
  Future<int?> _deleteHierarchyByCriteria(QueryCriteria criteria, String methodName) async {
    final strategy = metadata.getInheritanceStrategy();
    final multiTable = strategy == InheritanceType.joined ||
        (strategy == InheritanceType.tablePerClass && metadata.getRootEntityType() == null);
    if (!multiTable) return null;

    final idColumn = metadata.getIdColumn();
    if (idColumn == null) {
      throw QueryDerivationException(
        'A hierarchy delete needs an @Id column on ${metadata.getSimpleName()}',
        methodName: methodName,
      );
    }

    final select = QueryCriteria.select(
      metadata: metadata,
      predicate: criteria.getPredicate(),
      values: criteria.getValues(),
      queryHints: criteria.getQueryHints(),
    );
    final rendered = dialect.renderQuery(select);
    final result = await _getAmbientClient().query(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );

    final converters = DefaultTypeConverterRegistry.getSharedInstance();
    final ids = <Object>[];
    for (final row in result.getRows()) {
      final raw = row[idColumn.getName()] ?? row[idColumn.getProperty()];
      if (raw == null) continue;
      ids.add(converters.fromColumn(raw, idColumn.getFieldType()) as Object);
    }
    if (ids.isEmpty) return 0;

    await simple.deleteAllById(ids);
    return ids.length;
  }

  /// {@template jetleaf_proxyable_repository_sql_hint_names}
  /// Hint names the relational execution path understands.
  ///
  /// `comment` becomes a leading SQL comment, `timeout` a statement timeout in
  /// milliseconds, and `fetchSize`/`maxRows` are forwarded through
  /// [StatementOptions]. Any other name is rejected instead of ignored.
  /// {@endtemplate}
  static const Set<String> _sqlHintNames = {'comment', 'timeout', 'fetchSize', 'maxRows'};

  /// {@template jetleaf_proxyable_repository_sql_statement}
  /// Applies SQL query hints to [sql] and derives statement options.
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  /// - [hints]: the hints collected by [_queryHints].
  ///
  /// ### Returns
  /// The statement, prefixed with a comment when a `comment` hint is present,
  /// and the matching [StatementOptions].
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when a hint name is not one of
  /// [_sqlHintNames].
  /// {@endtemplate}
  ({String sql, StatementOptions options}) _applySqlHints(
    String sql,
    Map<String, Object?> hints,
  ) {
    if (hints.isEmpty) return (sql: sql, options: StatementOptions.defaults);

    final unsupported = hints.keys.where((name) => !_sqlHintNames.contains(name)).toList();
    if (unsupported.isNotEmpty) {
      throw UnsupportedOperationException(
        'Unsupported SQL query hint(s): ${unsupported.join(', ')}. '
        'Supported hints are: ${_sqlHintNames.join(', ')}.',
      );
    }

    final comment = hints['comment'];
    final statement = comment == null ? sql : '/* ${comment.toString().replaceAll('*/', '* /')} */ $sql';

    return (sql: statement, options: _statementOptionsForHints(hints));
  }

  /// {@template jetleaf_proxyable_repository_statement_options_for_hints}
  /// Maps the execution-related query hints onto [StatementOptions].
  ///
  /// `timeout` is read as milliseconds, `fetchSize` and `maxRows` as integers.
  /// A value that cannot be parsed is treated as absent so a malformed hint
  /// cannot silently become zero.
  ///
  /// ### Parameters
  /// - [hints]: hint names and values.
  ///
  /// ### Returns
  /// Options carrying whichever of the three hints were present.
  /// {@endtemplate}
  StatementOptions _statementOptionsForHints(Map<String, Object?> hints) {
    final rawTimeout = hints['timeout'];
    final timeout = rawTimeout == null ? null : Duration(milliseconds: int.tryParse(rawTimeout.toString()) ?? 0);
    final fetchSize = int.tryParse(hints['fetchSize']?.toString() ?? '');
    final maxRows = int.tryParse(hints['maxRows']?.toString() ?? '');
    return StatementOptions(fetchSize: fetchSize, queryTimeout: timeout, maxRows: maxRows);
  }

  /// {@template jetleaf_proxyable_repository_invoke_method}
  /// Invokes one intercepted repository method and returns its result.
  ///
  /// This is the dispatch point of the proxy. It first offers the call to
  /// CRUD dispatch; when that does not handle it, the method is classified as
  /// a `@Procedure`, a declared `@Query` or a derived query, and the matching
  /// path runs.
  ///
  /// ### Parameters
  /// - [method]: the repository method being called.
  /// - [positional]: the positional arguments.
  /// - [named]: the named arguments, keyed by symbol.
  ///
  /// ### Returns
  /// Whatever the dispatched operation returns, already shaped to the
  /// method's return kind.
  ///
  /// ### Behavior
  /// Arguments are normalized against the annotation-bearing method before
  /// dispatch. A [RepositoryQueryLookupStrategy] may override the default
  /// declared/derived decision; see [RepositoryQueryLookupStrategy.resolve].
  ///
  /// ### Throws
  /// - [QueryDerivationException] when the strategy selects a declared query
  ///   for a method without `@Query`, or when a derived name cannot be parsed.
  /// - [UnsupportedOperationException] when no method with that name exists on
  ///   the repository class.
  /// {@endtemplate}
  Future<dynamic> invokeMethod(
    Method method,
    List<Object?> positional, [
    Map<Symbol, Object?> named = const {},
  ]) async {
    final memberName = method.getName();

    final crud = await dispatchCrud(memberName, positional);
    if (crud != _NotHandled.instance) {
      if (!DynamicProjection.hasProjectionParameter(method)) return crud;
      final ordered = ParameterBinder.normalizeArguments(
        positional,
        named,
        method,
        methodName: memberName,
      );
      final projection = DynamicProjection.resolve(method, ordered);
      return projection == null
          ? crud
          : _applyProjection(projection, QueryMethod.resolveReturnKind(method), crud);
    }

    // Fragment implementations are delegated before query derivation: a
    // fragment method need not follow the derived-query grammar.
    final fragments = _fragments;
    if (fragments != null && fragments.handles(memberName)) {
      return fragments.invoke(memberName, positional, named);
    }

    final annotationMethod = _annotationMethod(method);
    final ordered = ParameterBinder.normalizeArguments(
      positional,
      named,
      annotationMethod,
      methodName: memberName,
    );
    final projection = DynamicProjection.resolve(annotationMethod, ordered);

    final procedure = annotationMethod.getDirectAnnotation<Procedure>();
    if (procedure != null) {
      return _executeProcedure(procedure, annotationMethod, ordered);
    }

    final queryMethod = QueryMethod.of(annotationMethod, metadata);

    final defaultExecution = queryMethod.getExecution();
    final execution = _lookupStrategy?.resolve(queryMethod, defaultExecution) ?? defaultExecution;

    if (execution == QueryExecution.declared) {
      if (queryMethod.getDeclaredQuery() == null) {
        throw QueryDerivationException(
          'Lookup strategy selected a declared query for $memberName, but the '
          'method has no @Query',
          methodName: memberName,
        );
      }
      final result = await _executeDeclared(queryMethod, ordered);
      return projection == null
          ? result
          : _applyProjection(projection, queryMethod.getReturnKind(), result);
    }

    // The projection only chooses a result type; it is not a predicate value.
    final effective = projection == null ? ordered : projection.withoutArgument(ordered);
    final result = await _executeDerived(queryMethod, effective);
    return projection == null
        ? result
        : _applyProjection(projection, queryMethod.getReturnKind(), result);
  }

  /// {@template jetleaf_proxyable_repository_apply_projection}
  /// Maps a query result to a dynamic projection selected at runtime.
  ///
  /// The [kind] decides how the result is shaped: a single entity is projected
  /// directly, a collection is projected element-wise, and count, exists,
  /// scalar and void results carry no entity and are returned unchanged.
  ///
  /// ### Parameters
  /// - [projection]: the resolved runtime projection.
  /// - [kind]: the method's classified return shape.
  /// - [result]: the executed query result, already mapped to entities.
  ///
  /// ### Returns
  /// The projected result in the same container shape, or [result] when it
  /// does not match the expected container.
  ///
  /// ### Throws
  /// - [DynamicProjectionException] from [DynamicProjection.project] when the
  ///   projection is unsupported.
  /// - [DynamicProjectionException] for `Page`/`Slice` results: the paged
  ///   container's element type is fixed when it is built, so an erased runtime
  ///   projection cannot produce a correctly typed page. Use a static
  ///   projection or return a `List` and build the page from it.
  /// {@endtemplate}
  dynamic _applyProjection(DynamicProjection projection, ReturnKind kind, dynamic result) {
    dynamic projectItem(dynamic item) => projection.project(item as Object, metadata);

    switch (kind) {
      case ReturnKind.single:
        return result == null ? null : projectItem(result);
      case ReturnKind.collection:
        if (result is! Iterable) return result;
        return [for (final item in result) projectItem(item)];
      case ReturnKind.stream:
        if (result is Stream) {
          return result.map((item) => projectItem(item));
        }
        if (result is Iterable) {
          return Stream.fromIterable(result).map((item) => projectItem(item));
        }
        return result;
      case ReturnKind.page:
      case ReturnKind.slice:
        throw DynamicProjectionException(
          'Cannot project a ${kind.name} result to '
          '${projection.getProjectionType().getSimpleName()} at runtime: the '
          'paged container element type is fixed at construction. Use a static '
          'projection or return a List and build the page from it.',
          projectionType: projection.getProjectionType().getSimpleName(),
        );
      case ReturnKind.count:
      case ReturnKind.exists:
      case ReturnKind.scalar:
      case ReturnKind.void$:
        return result;
    }
  }

  /// {@template jetleaf_proxyable_repository_execute_procedure}
  /// Executes a `@Procedure` method.
  ///
  /// Builds `CALL <name>(<placeholders>)` with the dialect's parameter style
  /// and the normalized positional arguments, then shapes the result by the
  /// method's return kind: a single row for `single`, every row for
  /// `collection`/`stream`, the first column for `count`/`scalar`, presence for
  /// `exists`, and `null` for `void`.
  ///
  /// ### Parameters
  /// - [procedure]: the `@Procedure` annotation.
  /// - [method]: the repository method, for its name and return kind.
  /// - [ordered]: the normalized positional arguments.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for document dialects and for
  /// `Page`/`Slice` return kinds.
  /// {@endtemplate}
  Future<dynamic> _executeProcedure(Procedure procedure, Method method, List<Object?> ordered) async {
    if (dialect is DocumentDialect) {
      throw UnsupportedOperationException('Stored procedures are not supported by document dialect ${dialect.getName()}');
    }
    if (!dialect.isRelational()) {
      throw UnsupportedOperationException('Stored procedures require a relational dialect, got ${dialect.getName()}');
    }

    final name = procedure.getProcedureName() ?? method.getName();
    final placeholders = [
      for (var i = 0; i < ordered.length; i++) dialect.getPlaceholder(i),
    ].join(', ');
    final result = await _getAmbientClient().query(
      'CALL $name($placeholders)',
      parameters: ordered,
    );
    final rows = result.getRows();

    switch (QueryMethod.resolveReturnKind(method)) {
      case ReturnKind.single:
        return rows.firstOrNull;
      case ReturnKind.collection:
      case ReturnKind.stream:
        return rows;
      case ReturnKind.count:
      case ReturnKind.scalar:
        return rows.firstOrNull?.values.first;
      case ReturnKind.exists:
        return rows.isNotEmpty;
      case ReturnKind.void$:
        return null;
      case ReturnKind.page:
      case ReturnKind.slice:
        throw UnsupportedOperationException('@Procedure methods cannot return Page/Slice');
    }
  }

  /// {@template jetleaf_proxyable_repository_dispatch_async}
  /// Dispatches an intercepted call by member name.
  ///
  /// Tries the CRUD operations first, then looks the method up on the
  /// repository contract and delegates to [invokeMethod].
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when the contract declares no method with
  /// that name.
  /// {@endtemplate}
  Future<dynamic> _dispatchAsync(String memberName, List<Object?> positional, Map<Symbol, Object?> named) async {
    final crud = await dispatchCrud(memberName, positional);
    if (crud != _NotHandled.instance) {
      return crud;
    }

    final method = _repositoryClass.getMethod(memberName);
    if (method == null) {
      throw UnsupportedOperationException('${_repositoryClass.getName()} has no method "$memberName"');
    }

    return invokeMethod(method, positional, named);
  }

  /// {@template jetleaf_proxyable_repository_returns_stream}
  /// Whether [method] is a streaming method.
  ///
  /// A method returning `Stream<...>` is streaming by its declared return
  /// type. On a reactive contract ([ReactiveCrudRepository] or
  /// [ReactivePagingAndSortingRepository]) the multi-result CRUD names are
  /// treated as streaming even when the reflected return type cannot be read,
  /// because those contracts define them as streams.
  ///
  /// ### Parameters
  /// - [method]: the reflected contract method.
  ///
  /// ### Returns
  /// `true` when the call must produce a [Stream].
  /// {@endtemplate}
  bool _returnsStream(Method method) {
    final raw = method.getReturnType().toString().trim();
    if (raw.startsWith('Stream<') || raw == 'Stream') {
      return true;
    }
    return _isReactiveContract(_repositoryClass) &&
        const {'findAll', 'findAllById', 'saveAll'}.contains(method.getName());
  }

  /// {@template jetleaf_proxyable_repository_dispatch_stream}
  /// Dispatches a streaming call without forcing it into a [Future].
  ///
  /// [noSuchMethod] returns this stream directly, so a `Stream<T>` method on
  /// the contract receives a stream rather than a future of a list. The body
  /// is an async generator: nothing is read until the caller listens, and
  /// cancelling the subscription stops the work.
  ///
  /// The multi-row CRUD reads (`findAll`, `findAllById`) are served by the
  /// cursor-backed `SimpleJetleafRepository` streams, so they never build a
  /// full list first. Every other CRUD method is served by
  /// [_DispatchingCrudRepository.dispatchCrud]; anything else is offered to
  /// [invokeMethod], which routes fragments, declared queries and derived
  /// queries. Whatever comes back - a stream, an iterable or a single value -
  /// is flattened lazily by [_asStream].
  ///
  /// ### Parameters
  /// - [memberName]: the invoked method's name.
  /// - [method]: the reflected contract method.
  /// - [positional], [named]: the invocation arguments.
  ///
  /// ### Returns
  /// A lazy stream of the method's elements.
  /// {@endtemplate}
  Stream<dynamic> _dispatchStream(
    String memberName,
    Method method,
    List<Object?> positional,
    Map<Symbol, Object?> named,
  ) async* {
    // findAll has a cursor-backed form: stream the select instead of loading
    // every row into a list and iterating it afterwards.
    if (memberName == 'findAll') {
      final sort = positional.whereType<Sort>().firstOrNull;
      yield* sort == null ? simple.streamAllRows() : simple.streamAllSortedRows(sort);
      return;
    }

    if (memberName == 'findAllById') {
      final ids = positional.whereType<Iterable>().firstOrNull ?? const <Object>[];
      yield* simple.streamByIds(ids.cast<Object>());
      return;
    }

    final crud = await dispatchCrud(memberName, positional);
    if (crud != _NotHandled.instance) {
      yield* _asStream(crud);
      return;
    }

    yield* _asStream(await invokeMethod(method, positional, named));
  }

  /// {@template jetleaf_proxyable_repository_as_stream}
  /// Flattens [value] into a stream without materializing an iterable first.
  ///
  /// A [Stream] is forwarded as is, an [Iterable] is yielded element by
  /// element, `null` yields nothing and any other value is a one-element
  /// stream.
  /// {@endtemplate}
  Stream<dynamic> _asStream(dynamic value) async* {
    if (value == null) {
      return;
    }
    if (value is Stream) {
      yield* value;
      return;
    }
    if (value is Iterable) {
      for (final item in value) {
        yield item;
      }
      return;
    }
    yield value;
  }

  /// {@template jetleaf_proxyable_repository_is_reactive_contract}
  /// Whether [type] is or extends a reactive repository contract.
  ///
  /// It walks the superclass chain and implemented interfaces by simple name,
  /// so it needs no import of the reactive library and works with the
  /// mirror-free [Class] graph: a contract is reactive when
  /// `ReactiveCrudRepository` or `ReactivePagingAndSortingRepository` appears
  /// anywhere in its hierarchy.
  ///
  /// ### Parameters
  /// - [type]: the repository contract class.
  ///
  /// ### Returns
  /// `true` for a reactive contract.
  /// {@endtemplate}
  static bool _isReactiveContract(Class<dynamic> type) {
    final visited = <String>{};
    bool walk(Class<dynamic> current) {
      final name = current.getSimpleName();
      if (name == 'ReactiveCrudRepository' ||
          name == 'ReactivePagingAndSortingRepository') {
        return true;
      }
      final key = current.getQualifiedName();
      if (!visited.add(key)) {
        return false;
      }
      final superClass = current.getSuperClass();
      if (superClass != null && walk(superClass)) {
        return true;
      }
      for (final interface in current.getInterfaces()) {
        if (walk(interface)) {
          return true;
        }
      }
      return false;
    }

    try {
      return walk(type);
    } on Object {
      return false;
    }
  }

  // =========================================================================
  // Derived queries
  // =========================================================================

  /// {@template jetleaf_proxyable_repository_execute_derived}
  /// Executes a derived query.
  ///
  /// Binds [orderedArguments] against the method's [PartTree], then chooses
  /// the operation from the tree subject and the method's [ReturnKind]:
  ///
  /// | Kind | Result |
  /// | --- | --- |
  /// | count / exists / delete | The matching simple-repository operation. |
  /// | single | At most one mapped entity; more than one throws. |
  /// | collection | All mapped entities, capped by the tree limit. |
  /// | page / slice | A [SimplePage]; page runs a count query, slice uses the row count. |
  /// | count / exists | The simple-repository count or existence probe. |
  /// | scalar | A count query. |
  /// | void | Runs a delete and returns `null`. |
  ///
  /// A [Pageable] or [Sort] among the arguments is extracted rather than bound
  /// as a value.
  /// {@endtemplate}
  Future<dynamic> _executeDerived(QueryMethod queryMethod, List<Object?> orderedArguments) async {
    // A lookup strategy may force the derived path for a method that also has
    // @Query; in that case the tree was not parsed up front.
    final tree = queryMethod.getTree() ?? PartTree.parse(queryMethod.getName(), metadata: metadata);
    final pageable = orderedArguments.whereType<Pageable>().firstOrNull;
    final explicitSort = orderedArguments.whereType<Sort>().firstOrNull;

    final bound = _binder.bindDerived(
      orderedArguments,
      tree,
      methodName: queryMethod.getName(),
    );

    // Count, exists and delete execute through the simple repository, whose
    // statement is built without the criteria hints. Reject them instead of
    // running as if the hint had been applied.
    if (_queryHints(queryMethod).isNotEmpty && (tree.isCount() || tree.isExists() || tree.isDelete())) {
      throw UnsupportedOperationException(
        'Query hints are not supported on derived count, exists or delete methods; '
        'apply them to a select method instead.',
      );
    }

    if (tree.isCount()) {
      return simple.executeQueryCount(tree, bound.getPositional());
    }

    if (tree.isExists()) {
      return simple.executeQueryExists(tree, bound.getPositional());
    }

    if (tree.isDelete()) {
      return simple.executeQueryDelete(tree, bound.getPositional());
    }

    switch (queryMethod.getReturnKind()) {
      case ReturnKind.single:
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          explicitSort,
          pageable,
          cap: 2,
          queryMethod: queryMethod,
        );
        final rows = await _fetchMapped(criteria);
        if (rows.length > 1) {
          throw IncorrectResultSizeDataAccessException(
            'Expected at most one ${metadata.getSimpleName()} for ${queryMethod.getName()}, got ${rows.length}',
            1,
            rows.length,
          );
        }

        return rows.firstOrNull;
      case ReturnKind.collection:
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          explicitSort,
          pageable,
          cap: tree.getLimit(),
          queryMethod: queryMethod,
        );
        return _fetchMapped(criteria);
      case ReturnKind.stream:
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          explicitSort,
          pageable,
          cap: tree.getLimit(),
          queryMethod: queryMethod,
        );
        // The generator defers the read until the caller listens; no list is
        // built at invocation time.
        final tailable = _tailable(queryMethod);
        return tailable == null ? _streamMapped(criteria) : _streamTailable(criteria, tailable);
      case ReturnKind.page:
        final effectivePageable = pageable ?? PageRequest(0, 20);
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          null,
          effectivePageable,
          cap: effectivePageable.isPaged() ? effectivePageable.getPageSize() : null,
          queryMethod: queryMethod,
        );
        final rows = await _fetchMapped(criteria);
        final total = await simple.countByCriteria(
          QueryCriteria.count(
            metadata: metadata,
            predicate: tree.getPredicate(),
            values: bound.getPositional(),
          ),
        );
        final pageFactory = _pageFactory;
        if (pageFactory != null) {
          return pageFactory(rows, effectivePageable, total);
        }
        return metadata.createPage(rows, effectivePageable, total);
      case ReturnKind.slice:
        final effectivePageable = pageable ?? PageRequest(0, 20);
        final pageSize = effectivePageable.isPaged() ? effectivePageable.getPageSize() : null;
        // Fetch one extra row so hasNext is known without a count query.
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          null,
          effectivePageable,
          limit: pageSize == null ? null : pageSize + 1,
          queryMethod: queryMethod,
        );
        final rows = await _fetchMapped(criteria);
        final hasNext = pageSize != null && rows.length > pageSize;
        final content = hasNext ? rows.sublist(0, pageSize) : rows;
        return metadata.createSlice(content, effectivePageable, hasNext: hasNext);
      case ReturnKind.count:
        return simple.executeQueryCount(tree, bound.getPositional());
      case ReturnKind.exists:
        return simple.executeQueryExists(tree, bound.getPositional());
      case ReturnKind.scalar:
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          explicitSort,
          pageable,
          cap: 1,
          queryMethod: queryMethod,
        );
        return _fetchScalar(criteria);
      case ReturnKind.void$:
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          explicitSort,
          pageable,
          cap: 1,
          queryMethod: queryMethod,
        );
        await _fetchMapped(criteria);
        return null;
    }
  }

  /// {@template jetleaf_proxyable_repository_select_criteria}
  /// Builds the select criteria for a derived query.
  ///
  /// Sort precedence is the [Pageable]'s sort (when sorted), then an explicit
  /// [Sort] argument, then the tree's `OrderBy`.
  ///
  /// The limit is the page size when [pageable] is paged, otherwise the tree
  /// limit and then [cap]. The offset is applied only for a paged request.
  /// `distinct` comes from the tree.
  /// {@endtemplate}
  QueryCriteria _selectCriteria(
    PartTree tree,
    List<Object?> values,
    Sort? sort,
    Pageable? pageable, {
    int? cap,
    int? limit,
    QueryMethod? queryMethod,
  }) {
    final selectSort = pageable != null && pageable.getSort().isSorted()
      ? pageable.getSort()
      : (sort ?? tree.getSort());

    return QueryCriteria.select(
      metadata: metadata,
      predicate: tree.getPredicate(),
      values: values,
      sort: selectSort,
      limit: limit ?? (pageable?.isPaged() ?? false
        ? pageable!.getPageSize()
        : tree.getLimit() ?? cap),
      offset: pageable?.isPaged() ?? false ? pageable!.getOffset() : null,
      distinct: tree.isDistinct(),
      fetchPaths: queryMethod?.getEntityGraph()?.attributePaths ?? const [],
      lockMode: queryMethod?.getLock()?.getValue(),
      queryHints: _queryHints(queryMethod),
    );
  }

  /// {@template jetleaf_proxyable_repository_fetch_scalar}
  /// Runs [criteria] and returns the first column of the first row.
  ///
  /// Used by derived methods with a scalar return type. Unlike a count, it
  /// preserves whatever the projection produced (an aggregate, a single
  /// selected column, ...).
  ///
  /// ### Parameters
  /// - [criteria]: the statement to run.
  ///
  /// ### Returns
  /// The first value, or `null` when no row matched.
  /// {@endtemplate}
  Future<Object?> _fetchScalar(QueryCriteria criteria) async {
    if (dialect is DocumentDialect) {
      final documentDialect = dialect as DocumentDialect;
      final documents = await _getAmbientClient().findDocumentsWithOptions(
        metadata.getTableName(),
        documentDialect.buildFilterDocument(criteria),
        sort: criteria.getSort().isSorted()
            ? documentDialect.buildSortDocument(criteria.getSort(), metadata)
            : null,
        limit: criteria.getLimit(),
        skip: criteria.getOffset(),
        options: documentDialect.buildFindOptions(criteria),
      );
      return documents.firstOrNull?.values.firstOrNull;
    }

    final rendered = dialect.renderQuery(criteria);
    final result = await _getAmbientClient().query(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );
    return result.getRows().firstOrNull?.values.firstOrNull;
  }

  /// {@template jetleaf_proxyable_repository_fetch_mapped}
  /// Runs [criteria], maps the result rows or documents and hydrates
  /// collections.
  ///
  /// A document dialect finds documents with the rendered filter, sort, limit
  /// and skip; a SQL dialect renders and executes the query. Each row is mapped
  /// to an entity with an [EntityRowMapper], and
  /// [SimpleJetleafRepository.fetchCollectionsForCriteria] fills the requested
  /// to-many relationships on the mapped entities.
  ///
  /// ### Parameters
  /// - [criteria]: the query to run.
  ///
  /// ### Returns
  /// The mapped entities, in result order.
  /// {@endtemplate}
  Future<List<dynamic>> _fetchMapped(QueryCriteria criteria) async {
    if (dialect is DocumentDialect) {
      final documentDialect = dialect as DocumentDialect;
      final documents = await _getAmbientClient().findDocumentsWithOptions(
        metadata.getTableName(),
        documentDialect.buildFilterDocument(criteria),
        sort: criteria.getSort().isSorted()
          ? documentDialect.buildSortDocument(criteria.getSort(), metadata)
          : null,
        limit: criteria.getLimit(),
        skip: criteria.getOffset(),
        options: documentDialect.buildFindOptions(criteria),
      );

      final mapper = EntityRowMapper<dynamic>(metadata);
      final entities = [for (final document in documents) mapper.mapRow(document)];
      await _resolveDocumentReferences(entities);
      await simple.fetchCollectionsForCriteria(criteria, entities);
      return entities;
    }

    final rendered = dialect.renderQuery(criteria);
    final result = await _getAmbientClient().query(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );
    final mapper = EntityRowMapper<dynamic>(metadata);
    final entities = [for (final row in result.getRows()) mapper.mapRow(row)];
    await simple.fetchCollectionsForCriteria(criteria, entities);
    return entities;
  }

  /// {@template jetleaf_proxyable_repository_stream_mapped}
  /// Streams the mapped entities of [criteria] lazily through a cursor.
  ///
  /// The query runs when the stream is listened to, not when this method is
  /// called, and entities are yielded in result order as the cursor produces
  /// them. It delegates to [SimpleJetleafRepository.streamCriteria], which
  /// renders the statement, opens a cursor, maps each row and closes the cursor
  /// on completion, error or cancellation.
  ///
  ///### Parameters
  /// - [criteria]: the query to run.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities.
  ///
  /// ### Notes
  /// To-many collection hydration is not performed while streaming, because it
  /// needs every owner first; use [_fetchMapped] when fetch paths must be
  /// hydrated.
  /// {@endtemplate}
  Stream<dynamic> _streamMapped(QueryCriteria criteria) => simple.streamCriteria(criteria);

  /// {@template jetleaf_proxyable_repository_get_ambient_client}
  /// Returns the client operations should use.
  ///
  /// Inside a transaction it is the zone-bound [PooledConnection], so every
  /// statement joins the same transaction. Outside one it is the fallback
  /// [_client].
  /// {@endtemplate}
  DatabaseClient _getAmbientClient() => ZoneTransactionHolder.getCurrent()?.getResourceOrNull()?.getClient() ?? _client;

  // =========================================================================
  // Declared queries (@Query)
  // =========================================================================

  /// {@template jetleaf_proxyable_repository_execute_declared}
  /// Executes a declared `@Query` method.
  ///
  /// Binds the named arguments and executes the statement. A native query is
  /// used as written, with `:name` placeholders expanded; a non-native one is
  /// parsed as JQL by [JqlParser] and translated to criteria by
  /// [JqlTranslator], then rendered by the active dialect.
  ///
  /// A modifying query runs through `execute` and returns the affected count
  /// for count/scalar return kinds (and `null` otherwise). A select runs
  /// through `query` and maps the rows by [ReturnKind]:
  ///
  /// - single: `null` when empty, a mapped row when exactly one, otherwise
  ///   [IncorrectResultSizeDataAccessException].
  /// - collection: every row mapped.
  /// - stream: a lazy stream that runs the query on listen.
  /// - count: the first column of the first row as an int, or `0`.
  /// - exists: whether any row came back.
  /// - scalar: the first column of the first row.
  /// - void: `null`.
  /// - page/slice: throws [UnsupportedOperationException]; derive a page from
  ///   a list instead.
  /// {@endtemplate}
  Future<dynamic> _executeDeclared(QueryMethod queryMethod, List<Object?> orderedArguments) async {
    final declared = queryMethod.getDeclaredQuery()!;
    final bound = _binder.bindNamed(
      orderedArguments,
      queryMethod.getMethod(),
      methodName: queryMethod.getName(),
      query: declared.value,
    );

    if (dialect is DocumentDialect) {
      return _executeDeclaredDocument(queryMethod, declared, bound);
    }

    if (_tailable(queryMethod) != null) {
      throw UnsupportedOperationException(
        '@Tailable requires a document dialect, but ${dialect.getName()} is relational',
      );
    }

    if (!declared.nativeQuery) {
      final statement = JqlParser.parse(declared.value, methodName: queryMethod.getName());
      final translated = JqlTranslator.translate(
        statement,
        metadata: metadata,
        named: bound.getNamed(),
        registry: dialect.getMetadataRegistry(),
        methodName: queryMethod.getName(),
      );
      return _executeJqlSql(queryMethod, translated);
    }

    final expanded = expandNamedParameters(declared.value, bound.getNamed());
    final lock = queryMethod.getLock()?.getValue();
    final lockClause = lock == null || lock.isOptimistic() || queryMethod.isModifying()
        ? ''
        : lock.isExclusive()
            ? ' FOR UPDATE'
            : ' FOR SHARE';
    final applied = _applySqlHints('${expanded.sql}$lockClause', _queryHints(queryMethod));
    final statement = applied.sql;

    if (queryMethod.isModifying()) {
      final affected = await _getAmbientClient().executeWithOptions(
        statement,
        parameters: expanded.parameters,
        options: applied.options,
      );
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    if (queryMethod.getReturnKind() == ReturnKind.stream) {
      final client = _getAmbientClient();
      return _streamCursor(
        () => client.openCursor(statement, parameters: expanded.parameters),
      );
    }

    final result = await _getAmbientClient().queryWithOptions(
      statement,
      parameters: expanded.parameters,
      options: applied.options,
    );
    final mapper = EntityRowMapper<dynamic>(metadata);

    switch (queryMethod.getReturnKind()) {
      case ReturnKind.single:
        if (result.getRows().isEmpty) {
          return null;
        }

        if (result.getRows().length > 1) {
          throw IncorrectResultSizeDataAccessException(
            'Expected at most one row for ${queryMethod.getName()}, got ${result.getRows().length}',
            1,
            result.getRows().length,
          );
        }

        return mapper.mapRow(result.getRows().single);
      case ReturnKind.collection:
        return [
          for (final row in result.getRows()) ...[
            mapper.mapRow(row)
          ]
        ];
      case ReturnKind.stream:
        return _streamRows(() async => result);
      case ReturnKind.count:
        final value = result.getRows().firstOrNull?.values.firstOrNull;
        return value is num ? value.toInt() : 0;
      case ReturnKind.exists:
        return result.getRows().isNotEmpty;
      case ReturnKind.scalar:
        return result.getRows().firstOrNull?.values.first;
      case ReturnKind.void$:
        return null;
      case ReturnKind.page:
      case ReturnKind.slice:
        throw UnsupportedOperationException('@Query methods returning Page/Slice are not supported — derive a page from a list instead');
    }
  }

  /// {@template jetleaf_proxyable_repository_execute_jql_sql}
  /// Executes a translated JQL statement against a relational dialect.
  ///
  /// Select and delete criteria are rendered by the dialect itself
  /// ([DatabaseDialect.renderQuery]). An update has no criteria-side assignment
  /// support, so its `SET` clause is assembled here from the resolved columns
  /// and its `WHERE` clause is rendered from the same predicate and values as a
  /// select (see [_renderWhereClause]), keeping the dialect's escaping,
  /// embedded-path and join decisions intact.
  ///
  /// ### Parameters
  /// - [queryMethod]: the analyzed method, for its return kind and modifying flag.
  /// - [jql]: the translated statement.
  ///
  /// ### Returns
  /// The shaped result: mapped entities, a count, a boolean, the affected count,
  /// a lazy stream, or `null`.
  ///
  /// ### Throws
  /// [QueryDerivationException] when an update targets a non-column, or its
  /// predicate needs a join the generated update cannot express.
  /// {@endtemplate}
  Future<dynamic> _executeJqlSql(QueryMethod queryMethod, JqlQuery jql) async {
    final client = _getAmbientClient();
    final hints = _queryHints(queryMethod);
    var criteria = hints.isEmpty ? jql.criteria : jql.criteria.copyWith(queryHints: hints);

    if (criteria.getType() == QueryType.select) {
      switch (queryMethod.getReturnKind()) {
        case ReturnKind.count:
          criteria = QueryCriteria.count(
            metadata: metadata,
            predicate: criteria.getPredicate(),
            values: criteria.getValues(),
          );
        case ReturnKind.exists:
          criteria = QueryCriteria.exists(
            metadata: metadata,
            predicate: criteria.getPredicate(),
            values: criteria.getValues(),
          );
        default:
          break;
      }
      if (hints.isNotEmpty) {
        criteria = criteria.copyWith(queryHints: hints);
      }
    }

    if (criteria.getType() == QueryType.update) {
      final setColumns = <String>[];
      final setValues = <Object?>[];
      for (final assignment in jql.assignments) {
        final column = metadata.getColumnByProperty(assignment.property);
        if (column == null) {
          throw QueryDerivationException(
            'Cannot assign JQL property "${assignment.property}" on '
            '${metadata.getSimpleName()}: no such column',
            methodName: queryMethod.getName(),
          );
        }
        setColumns.add(dialect.escapeIdentifier(column.getName()));
        setValues.add(assignment.value);
      }

      String? whereSql;
      List<Object?> whereParameters = const [];
      var target = dialect.qualifiedTable(metadata);

      if (criteria.hasPredicate()) {
        if (_needsRelationshipJoin(criteria.getPredicate())) {
          // A predicate through a to-one relationship needs a join, which a
          // portable UPDATE cannot carry in its WHERE clause. Match the rows
          // with an id subquery instead; the derived table keeps MySQL happy
          // when the subquery reads the table being updated.
          final id = metadata.getIdColumn();
          if (id == null) {
            throw QueryDerivationException(
              'A relationship predicate on a JQL update needs an @Id column '
              'on ${metadata.getSimpleName()} to build a subquery',
              methodName: queryMethod.getName(),
            );
          }
          final idColumn = dialect.escapeIdentifier(id.getName());
          final rootAlias = dialect.escapeIdentifier('_jql_root');
          final subquery = _renderIdSubquery(
            criteria,
            offset: setValues.length,
            outerId: '$rootAlias.$idColumn',
            methodName: queryMethod.getName(),
          );
          target = '${dialect.qualifiedTable(metadata)} AS $rootAlias';
          whereSql = subquery.sql;
          whereParameters = subquery.parameters;
        } else {
          final rendered = _renderWhereClause(criteria, methodName: queryMethod.getName());
          whereSql = _shiftPlaceholders(rendered.sql, setValues.length);
          whereParameters = rendered.parameters;
          if (_referencesAlias(whereSql, 'e')) {
            target = '${dialect.qualifiedTable(metadata)} AS ${dialect.escapeIdentifier('e')}';
          }
        }
      }

      final sets = [
        for (var index = 0; index < setColumns.length; index++)
          '${setColumns[index]} = ${dialect.getPlaceholder(index)}',
      ];
      final buffer = StringBuffer('UPDATE $target SET ${sets.join(', ')}');
      if (whereSql != null) {
        buffer.write(' WHERE $whereSql');
      }

      final affected = await client.execute(
        buffer.toString(),
        parameters: [...setValues, ...whereParameters],
      );
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    if (criteria.getType() == QueryType.delete) {
      final deleted = await _deleteHierarchyByCriteria(criteria, queryMethod.getName());
      if (deleted != null) {
        return switch (queryMethod.getReturnKind()) {
          ReturnKind.count || ReturnKind.scalar => deleted,
          _ => null,
        };
      }
    }

    if (criteria.getType() == QueryType.delete &&
        _needsRelationshipJoin(criteria.getPredicate())) {
      final id = metadata.getIdColumn();
      if (id == null) {
        throw QueryDerivationException(
          'A relationship predicate on a JQL delete needs an @Id column on '
          '${metadata.getSimpleName()} to build a subquery',
          methodName: queryMethod.getName(),
        );
      }
      final idColumn = dialect.escapeIdentifier(id.getName());
      final subquery = _renderIdSubquery(
        criteria,
        offset: 0,
        outerId: idColumn,
        methodName: queryMethod.getName(),
      );
      final affected = await client.execute(
        'DELETE FROM ${dialect.qualifiedTable(metadata)} WHERE ${subquery.sql}',
        parameters: subquery.parameters,
      );
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    final rendered = dialect.renderQuery(criteria);
    final isMutation = criteria.getType() == QueryType.delete || queryMethod.isModifying();

    if (isMutation) {
      final affected = await client.executeWithOptions(
        rendered.getSql(),
        parameters: rendered.getParameters(),
        options: _statementOptionsForHints(_queryHints(queryMethod)),
      );
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    final lock = queryMethod.getLock()?.getValue();
    final lockClause = lock == null || lock.isOptimistic()
        ? ''
        : lock.isExclusive()
            ? ' FOR UPDATE'
            : ' FOR SHARE';
    final statement = '${rendered.getSql()}$lockClause';

    if (queryMethod.getReturnKind() == ReturnKind.stream) {
      return _streamCursor(
        () => client.openCursor(statement, parameters: rendered.getParameters()),
      );
    }

    final result = await client.queryWithOptions(
      statement,
      parameters: rendered.getParameters(),
      options: _statementOptionsForHints(_queryHints(queryMethod)),
    );
    final mapper = EntityRowMapper<dynamic>(metadata);

    switch (queryMethod.getReturnKind()) {
      case ReturnKind.single:
        if (result.getRows().isEmpty) {
          return null;
        }
        if (result.getRows().length > 1) {
          throw IncorrectResultSizeDataAccessException(
            'Expected at most one row for ${queryMethod.getName()}, got ${result.getRows().length}',
            1,
            result.getRows().length,
          );
        }
        return mapper.mapRow(result.getRows().single);
      case ReturnKind.collection:
        return [for (final row in result.getRows()) mapper.mapRow(row)];
      case ReturnKind.stream:
        return _streamRows(() async => result);
      case ReturnKind.count:
        final value = result.getRows().firstOrNull?.values.firstOrNull;
        return value is num ? value.toInt() : 0;
      case ReturnKind.exists:
        return result.getRows().isNotEmpty;
      case ReturnKind.scalar:
        return result.getRows().firstOrNull?.values.first;
      case ReturnKind.void$:
        return null;
      case ReturnKind.page:
      case ReturnKind.slice:
        throw UnsupportedOperationException('@Query methods returning Page/Slice are not supported — derive a page from a list instead');
    }
  }

  /// {@template jetleaf_proxyable_repository_stream_cursor}
  /// Builds a lazy stream of mapped rows from a cursor.
  ///
  /// The [open] callback runs only when the stream is listened to, so no
  /// statement is executed before then. Rows are pulled one at a time, mapped
  /// to entities and yielded as they arrive. The cursor is closed when the
  /// stream completes, when mapping or reading throws, and when the
  /// subscription is cancelled, so a live result set never outlives its
  /// consumer.
  ///
  /// ### Parameters
  /// - [open]: opens the cursor, usually `DatabaseClient.openCursor`.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities.
  /// {@endtemplate}
  Stream<dynamic> _streamCursor(Future<QueryCursor> Function() open) async* {
    final mapper = EntityRowMapper<dynamic>(metadata);
    final cursor = await open();
    try {
      await for (final row in cursor.rows()) {
        yield mapper.mapRow(row);
      }
    } finally {
      await cursor.close();
    }
  }

  /// {@template jetleaf_proxyable_repository_stream_rows}
  /// Builds a lazy stream of mapped rows from an already materialized read.
  ///
  /// The read callback runs only when the stream is listened to, and rows are
  /// mapped and yielded one at a time rather than as a pre-built list. It is
  /// the fallback for paths without a cursor, such as a document result that
  /// was already fetched.
  ///
  /// ### Parameters
  /// - [read]: performs the query and returns its result.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities.
  /// {@endtemplate}
  Stream<dynamic> _streamRows(Future<QueryResult> Function() read) async* {
    final mapper = EntityRowMapper<dynamic>(metadata);
    final result = await read();
    for (final row in result.getRows()) {
      yield mapper.mapRow(row);
    }
  }

  /// {@template jetleaf_proxyable_repository_render_where_clause}
  /// Renders only the `WHERE` clause of [criteria].
  ///
  /// A JQL update needs the predicate text to append to a hand-built `UPDATE`,
  /// but a criteria of type [QueryType.update] has no `SET` assignments and the
  /// dialect refuses to render it. Re-rendering the same predicate and values
  /// as a select gives the dialect's own escaping, embedded-path and join
  /// decisions while keeping the statement valid; the text after `WHERE` is
  /// then extracted.
  ///
  /// ### Parameters
  /// - [criteria]: the translated statement; its predicate and values are used.
  /// - [methodName]: used in the diagnostic when no predicate is present.
  ///
  /// ### Returns
  /// The predicate text and its parameters, without the `WHERE` keyword.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the rendered statement has no `WHERE`.
  /// {@endtemplate}
  ({String sql, List<Object?> parameters}) _renderWhereClause(
    QueryCriteria criteria, {
    required String? methodName,
  }) {
    final rendered = dialect.renderQuery(
      QueryCriteria.select(
        metadata: criteria.getMetadata(),
        predicate: criteria.getPredicate(),
        values: criteria.getValues(),
      ),
    );

    final sql = rendered.getSql();
    final whereIndex = sql.toUpperCase().indexOf(' WHERE ');
    if (whereIndex < 0) {
      throw QueryDerivationException(
        'Could not render the WHERE clause of the JQL update',
        methodName: methodName,
      );
    }

    return (
      sql: sql.substring(whereIndex + ' WHERE '.length),
      parameters: rendered.getParameters(),
    );
  }

  /// {@template jetleaf_proxyable_repository_shift_placeholders}
  /// Renumbers numbered placeholders by [offset].
  ///
  /// Dialects with question-mark placeholders need no change. Dollar-numbered
  /// dialects (`$1`, `$2`, ...) number binds by position, so a predicate
  /// rendered on its own starts at `$1` and must be shifted past the update's
  /// `SET` binds.
  ///
  /// ### Parameters
  /// - [sql]: the fragment to renumber.
  /// - [offset]: how many binds precede it.
  ///
  /// ### Returns
  /// The fragment with shifted placeholders.
  ///
  /// ### Notes
  /// The rewrite is textual, so a dollar-numbered sequence inside a string
  /// literal would also be shifted. JQL predicates bind parameters rather than
  /// embedding such text, so this is not reachable from the supported grammar.
  /// {@endtemplate}
  String _shiftPlaceholders(String sql, int offset) {
    if (offset == 0 || dialect.getPlaceholder(0) == '?') {
      return sql;
    }
    return sql.replaceAllMapped(
      RegExp(r'\$(\d+)'),
      (match) => '\$${int.parse(match.group(1)!) + offset}',
    );
  }

  /// {@template jetleaf_proxyable_repository_references_alias}
  /// Whether [sql] references [alias] as a qualifier.
  ///
  /// The alias may appear plain (`e.col`) or escaped the way the dialect
  /// quotes identifiers (`` `e`.col `` for MySQL, `"e".col` for PostgreSQL),
  /// so both forms are checked.
  ///
  /// ### Parameters
  /// - [sql]: the rendered fragment.
  /// - [alias]: the unescaped alias name.
  ///
  /// ### Returns
  /// `true` when the alias qualifies at least one reference.
  /// {@endtemplate}
  bool _referencesAlias(String sql, String alias) {
    final escaped = RegExp.escape(dialect.escapeIdentifier(alias));
    final plain = RegExp.escape(alias);
    return RegExp('(?:^|[^A-Za-z0-9_])$escaped\\.').hasMatch(sql) ||
        RegExp('(?:^|[^A-Za-z0-9_])$plain\\.').hasMatch(sql);
  }

  /// {@template jetleaf_proxyable_repository_needs_relationship_join}
  /// Whether [predicate] traverses a relationship.
  ///
  /// Embedded paths such as `address.city` contain a dot but stay on the root
  /// table, so a dot alone is not enough: each non-final segment is resolved
  /// against the current entity metadata and the first relationship decides.
  ///
  /// ### Parameters
  /// - [predicate]: the criterion tree, or `null`.
  ///
  /// ### Returns
  /// `true` when a join is required to evaluate the predicate.
  /// {@endtemplate}
  bool _needsRelationshipJoin(Criterion? predicate) {    for (final part in predicate?.getParts() ?? const <Part>[]) {
      final segments = part.getProperty().split('.');
      if (segments.length < 2) {
        continue;
      }
      // resolvePath() emits a relationship as the first segment when the path
      // leaves the root; an embedded path keeps its embedded prefix instead.
      if (metadata.getRelationshipByProperty(segments.first) != null) {
        return true;
      }
    }
    return false;
  }

  /// {@template jetleaf_proxyable_repository_render_id_subquery}
  /// Renders `outerId IN (SELECT id FROM (<matching select>) AS _jql_match)`.
  ///
  /// The inner select reuses the dialect's predicate rendering, including its
  /// joins, but projects only the id column so the derived table has a single,
  /// unambiguous column. Wrapping it in a derived table also avoids the
  /// engine restriction on reading the table being updated.
  ///
  /// ### Parameters
  /// - [criteria]: the translated statement; its predicate and values are used.
  /// - [offset]: how many binds precede the subquery, for numbered placeholders.
  /// - [outerId]: the escaped id expression of the outer statement.
  /// - [methodName]: used in diagnostics.
  ///
  /// ### Returns
  /// The `IN (...)` expression and its ordered parameters.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the rendered statement has no `FROM`.
  /// {@endtemplate}
  ({String sql, List<Object?> parameters}) _renderIdSubquery(
    QueryCriteria criteria, {
    required int offset,
    required String outerId,
    required String? methodName,
  }) {
    final id = metadata.getIdColumn()!;
    final idColumn = dialect.escapeIdentifier(id.getName());
    final rendered = dialect.renderQuery(
      QueryCriteria.select(
        metadata: metadata,
        predicate: criteria.getPredicate(),
        values: criteria.getValues(),
      ),
    );
    final sql = rendered.getSql();
    final fromIndex = sql.toUpperCase().indexOf(' FROM ');
    if (fromIndex < 0) {
      throw QueryDerivationException(
        'Could not render the matching select for a JQL relationship predicate',
        methodName: methodName,
      );
    }

    final alias = dialect.escapeIdentifier('e');
    final usesAlias = sql.contains(' AS $alias');
    final idReference = usesAlias ? 'e.$idColumn' : idColumn;
    final inner = 'SELECT $idReference${sql.substring(fromIndex)}';
    final shifted = _shiftPlaceholders(inner, offset);

    return (
      sql: '$outerId IN (SELECT $idColumn FROM ($shifted) AS _jql_match)',
      parameters: rendered.getParameters(),
    );
  }


  /// {@template jetleaf_proxyable_repository_execute_declared_document}
  /// Executes a native `@Query` against a document store.
  ///
  /// The statement must be JSON. `:name` placeholders are substituted with the
  /// JSON encoding of their bound values before decoding. A select accepts
  /// either a plain filter object or an object with `filter`, `sort`, `limit`
  /// and `skip` keys. A modifying query must provide `filter` and `update`.
  ///
  /// ### Parameters
  /// - [queryMethod]: the analyzed method, for its return kind and modifying flag.
  /// - [declared]: the `@Query` annotation.
  /// - [bound]: the bound method arguments.
  ///
  /// ### Returns
  /// The shaped result: mapped entities, a count, a boolean, the affected count,
  /// or `null`.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for page/slice results,
  /// and [IllegalArgumentException] for invalid JSON or a missing update block.
  /// {@endtemplate}
  Future<dynamic> _executeDeclaredDocument(
    QueryMethod queryMethod,
    Query declared,
    BoundParameters bound,
  ) async {
    if (!declared.nativeQuery) {
      final statement = JqlParser.parse(declared.value, methodName: queryMethod.getName());
      final translated = JqlTranslator.translate(
        statement,
        metadata: metadata,
        named: bound.getNamed(),
        registry: dialect.getMetadataRegistry(),
        methodName: queryMethod.getName(),
      );
      return _executeJqlDocument(queryMethod, translated);
    }

    var raw = declared.value;
    for (final entry in bound.getNamed().entries) {
      final String encoded;
      try {
        encoded = jsonEncode(entry.value);
      } on JsonUnsupportedObjectError catch (error) {
        throw IllegalArgumentException(
          'Cannot bind :${entry.key} to a JSON document query: $error',
        );
      }
      raw = raw.replaceAll(':${entry.key}', encoded);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (error) {
      throw IllegalArgumentException('A document @Query must be valid JSON: $error');
    }
    if (decoded is! Map<String, dynamic>) {
      throw IllegalArgumentException(
        'A document @Query must decode to a JSON object, got ${decoded.runtimeType}',
      );
    }
    final document = decoded.cast<String, Object?>();
    final client = _getAmbientClient();
    final table = metadata.getTableName();
    final findOptions = (dialect as DocumentDialect).buildFindOptions(
      QueryCriteria.select(metadata: metadata, queryHints: _queryHints(queryMethod)),
    );

    if (queryMethod.isModifying()) {
      if (_queryHints(queryMethod).isNotEmpty) {
        throw UnsupportedOperationException(
          'Query hints are not supported on modifying document @Query methods; '
          'apply them to a find method instead.',
        );
      }
      final filter = (document['filter'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
      final update = (document['update'] as Map?)?.cast<String, Object?>();
      if (update == null) {
        throw IllegalArgumentException(
          'A modifying document @Query needs {"filter": {...}, "update": {...}}',
        );
      }

      final affected = await client.updateDocuments(table, filter, update);
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    final hasEnvelope = document.containsKey('filter') ||
        document.containsKey('sort') ||
        document.containsKey('limit') ||
        document.containsKey('skip');
    final filter = hasEnvelope
        ? (document['filter'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{}
        : document;
    final sort = (document['sort'] as Map?)?.cast<String, Object?>();
    final limit = document['limit'] as int?;
    final skip = document['skip'] as int?;

    if (queryMethod.getReturnKind() == ReturnKind.stream) {
      final tailable = _tailable(queryMethod);
      if (tailable != null) return _streamTailableFilter(filter, tailable);
      return _streamDocuments(
        () => client.findDocumentsWithOptions(
          table,
          filter,
          sort: sort,
          limit: limit,
          skip: skip,
          options: findOptions,
        ),
      );
    }

    final documents = await client.findDocumentsWithOptions(
      table,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
      options: findOptions,
    );
    final mapper = EntityRowMapper<dynamic>(metadata);
    final entities = [for (final row in documents) mapper.mapRow(row)];
    if (queryMethod.getReturnKind() == ReturnKind.single ||
        queryMethod.getReturnKind() == ReturnKind.collection) {
      await _resolveDocumentReferences(entities);
    }

    switch (queryMethod.getReturnKind()) {
      case ReturnKind.single:
        if (entities.length > 1) {
          throw IncorrectResultSizeDataAccessException(
            'Expected at most one document for ${queryMethod.getName()}, got ${entities.length}',
            1,
            entities.length,
          );
        }
        return entities.firstOrNull;
      case ReturnKind.collection:
        return entities;
      case ReturnKind.count:
        return await client.countDocuments(table, filter);
      case ReturnKind.exists:
        return entities.isNotEmpty;
      case ReturnKind.scalar:
        return entities.firstOrNull;
      case ReturnKind.void$:
        return null;
      case ReturnKind.page:
      case ReturnKind.slice:
        throw UnsupportedOperationException(
          '@Query document methods returning Page/Slice are not supported',
        );
      case ReturnKind.stream:
        return _streamDocuments(
          () => client.findDocumentsWithOptions(
            table,
            filter,
            sort: sort,
            limit: limit,
            skip: skip,
            options: findOptions,
          ),
        );
    }
  }

  /// {@template jetleaf_proxyable_repository_execute_jql_document}
  /// Executes a translated JQL statement against a document dialect.
  ///
  /// The predicate becomes a filter document through
  /// [DocumentDialect.buildFilterDocument]. A select honors sort, limit and
  /// offset; a delete calls `deleteDocuments`; an update builds the update
  /// document from the resolved `SET` columns with
  /// [DocumentDialect.buildUpdateDocument] and runs `updateDocuments`.
  ///
  /// ### Parameters
  /// - [queryMethod]: the analyzed method, for its return kind.
  /// - [jql]: the translated statement.
  ///
  /// ### Returns
  /// The shaped result: mapped entities, a count, a boolean, the affected
  /// count, a lazy stream, or `null`.
  ///
  /// ### Throws
  /// [QueryDerivationException] when an assigned property has no column.
  /// [UnsupportedOperationException] for page/slice results.
  /// {@endtemplate}
  Future<dynamic> _executeJqlDocument(QueryMethod queryMethod, JqlQuery jql) async {
    final documentDialect = dialect as DocumentDialect;
    final client = _getAmbientClient();
    final table = metadata.getTableName();
    final hints = _queryHints(queryMethod);
    final criteria = hints.isEmpty ? jql.criteria : jql.criteria.copyWith(queryHints: hints);
    final sort = criteria.getSort().isSorted()
        ? documentDialect.buildSortDocument(criteria.getSort(), metadata)
        : null;

    if (hints.isNotEmpty &&
        (criteria.getType() != QueryType.select || queryMethod.getReturnKind() == ReturnKind.count)) {
      throw UnsupportedOperationException(
        'Query hints are not supported on document ${criteria.getType().name} '
        '${queryMethod.getReturnKind() == ReturnKind.count ? 'count' : ''} operations; '
        'apply them to a find method instead.',
      );
    }
    final findOptions = documentDialect.buildFindOptions(criteria);

    if (criteria.getType() == QueryType.update) {
      final values = <String, Object?>{};
      for (final assignment in jql.assignments) {
        final column = metadata.getColumnByProperty(assignment.property);
        if (column == null) {
          throw QueryDerivationException(
            'Cannot assign JQL property "${assignment.property}" on '
            '${metadata.getSimpleName()}: no such column',
            methodName: queryMethod.getName(),
          );
        }
        values[column.getName()] = assignment.value;
      }

      final filter = documentDialect.buildFilterDocument(criteria);
      final update = documentDialect.buildUpdateDocument(metadata, values);
      final affected = await client.updateDocuments(table, filter, update);
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    if (criteria.getType() == QueryType.delete) {
      final filter = documentDialect.buildFilterDocument(criteria);
      final affected = await client.deleteDocuments(table, filter);
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    final filter = documentDialect.buildFilterDocument(criteria);
    final mapper = EntityRowMapper<dynamic>(metadata);

    switch (queryMethod.getReturnKind()) {
      case ReturnKind.count:
        return await client.countDocuments(table, filter);
      case ReturnKind.exists:
        return (await client.findDocumentsWithOptions(
          table,
          filter,
          limit: 1,
          options: findOptions,
        )).isNotEmpty;
      case ReturnKind.single:
        final documents = await client.findDocumentsWithOptions(
          table,
          filter,
          sort: sort,
          limit: 2,
          skip: criteria.getOffset(),
          options: findOptions,
        );
        if (documents.length > 1) {
          throw IncorrectResultSizeDataAccessException(
            'Expected at most one document for ${queryMethod.getName()}, got ${documents.length}',
            1,
            documents.length,
          );
        }
        if (documents.firstOrNull == null) return null;
        final single = mapper.mapRow(documents.first);
        await _resolveDocumentReferences([single]);
        return single;
      case ReturnKind.collection:
        final documents = await client.findDocumentsWithOptions(
          table,
          filter,
          sort: sort,
          limit: criteria.getLimit(),
          skip: criteria.getOffset(),
          options: findOptions,
        );
        final entities = [for (final document in documents) mapper.mapRow(document)];
        await _resolveDocumentReferences(entities);
        return entities;
      case ReturnKind.stream:
        return _streamDocuments(
          () => client.findDocumentsWithOptions(
            table,
            filter,
            sort: sort,
            limit: criteria.getLimit(),
            skip: criteria.getOffset(),
            options: findOptions,
          ),
        );
      case ReturnKind.scalar:
        final documents = await client.findDocumentsWithOptions(
          table,
          filter,
          sort: sort,
          limit: 1,
          skip: criteria.getOffset(),
          options: findOptions,
        );
        return documents.firstOrNull?.values.firstOrNull;
      case ReturnKind.void$:
        await client.findDocumentsWithOptions(table, filter, limit: 1, options: findOptions);
        return null;
      case ReturnKind.page:
      case ReturnKind.slice:
        throw UnsupportedOperationException(
          'JQL document @Query methods returning Page/Slice are not supported',
        );
    }
  }

  /// {@template jetleaf_proxyable_repository_stream_documents}
  /// Builds a lazy stream of mapped documents.
  ///
  /// The read callback runs only on listen, and documents are mapped and
  /// yielded one at a time.
  ///
  /// ### Parameters
  /// - [read]: performs the document read.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities.
  /// {@endtemplate}
  Stream<dynamic> _streamDocuments(
    Future<List<Map<String, Object?>>> Function() read,
  ) async* {
    final mapper = EntityRowMapper<dynamic>(metadata);
    final documents = await read();
    for (final document in documents) {
      final entity = mapper.mapRow(document);
      await _resolveDocumentReferences([entity]);
      yield entity;
    }
  }

  /// {@template jetleaf_proxyable_repository_symbol_name}
  /// Returns the plain name of [symbol].
  ///
  /// `Symbol.toString()` yields `Symbol("name")` on the VM; the name is
  /// extracted from that form, with a fallback that strips a leading `#`.
  /// {@endtemplate}
  static String _symbolName(Symbol symbol) {
    final raw = symbol.toString();
    final match = RegExp(r'Symbol\("([A-Za-z_][A-Za-z0-9_]*)"\)').firstMatch(raw);
    return match?.group(1) ?? (raw.startsWith('#') ? raw.substring(1) : raw);
  }
}