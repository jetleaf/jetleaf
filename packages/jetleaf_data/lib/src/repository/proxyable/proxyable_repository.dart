import 'dart:convert';

import 'package:jetleaf_core/lang.dart';

import '../../dialect/base/database_dialect.dart';
import '../../dialect/base/document_dialect.dart';
import '../../annotation/query.dart';
import '../../annotation/query_advanced.dart';
import '../../driver/client/database_client.dart';
import '../../driver/mapping/entity_row_mapper.dart';
import '../../exception/result_exception.dart';
import '../../exception/mapping_exception.dart';
import '../../mapping/entity_metadata.dart';
import '../../paging/page.dart';
import '../../paging/page_request.dart';
import '../../paging/pageable.dart';
import '../../paging/simple_page.dart';
import '../../paging/sort.dart';
import '../../query/parameter_binder.dart';
import '../../query/part.dart';
import '../../query/part_tree.dart';
import '../../query/query_criteria.dart';
import '../../query/query_method.dart';
import '../../transaction/holder/zone_transaction_holder.dart';
import '../core/simple_jetleaf_repository.dart';
import '../query_lookup_strategy.dart';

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
/// - [_QueryingRepository] for JQL translation and `:name` expansion;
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
  /// {@endtemplate}
  ProxyableRepository({
    required Class<dynamic> repositoryClass,
    required super.metadata,
    required DatabaseClient client,
    required super.dialect,
    SimpleJetleafRepository<dynamic, Object?>? simple,
    PageFactory? pageFactory,
    RepositoryQueryLookupStrategy? lookupStrategy,
  })  : _repositoryClass = repositoryClass,
        _client = client,
        _pageFactory = pageFactory,
        _lookupStrategy = lookupStrategy,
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

  @override
  List<Object?> equalizedProperties() => [_repositoryClass];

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
  /// the same name carrying [Lock], [EntityGraph], [Procedure], [QueryHint] or
  /// [QueryHints]; the first match is returned, and [method] is the fallback.
  /// {@endtemplate}
  Method _annotationMethod(Method method) {
    bool interesting(Method candidate) =>
      candidate.getDirectAnnotation<Lock>() != null ||
      candidate.getDirectAnnotation<EntityGraph>() != null ||
      candidate.getDirectAnnotation<Procedure>() != null ||
      candidate.getDirectAnnotation<QueryHint>() != null ||
      candidate.getDirectAnnotation<QueryHints>() != null;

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
      return crud;
    }

    final annotationMethod = _annotationMethod(method);
    final ordered = ParameterBinder.normalizeArguments(
      positional,
      named,
      annotationMethod,
      methodName: memberName,
    );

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
      return _executeDeclared(queryMethod, ordered);
    }

    return _executeDerived(queryMethod, ordered);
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
      case ReturnKind.stream:
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          explicitSort,
          pageable,
          cap: tree.getLimit(),
          queryMethod: queryMethod,
        );
        return _fetchMapped(criteria);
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
      final documents = await _getAmbientClient().findDocuments(
        metadata.getTableName(),
        documentDialect.buildFilterDocument(criteria),
        sort: criteria.getSort().isSorted()
            ? documentDialect.buildSortDocument(criteria.getSort(), metadata)
            : null,
        limit: criteria.getLimit(),
        skip: criteria.getOffset(),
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
      final documents = await _getAmbientClient().findDocuments(
        metadata.getTableName(),
        documentDialect.buildFilterDocument(criteria),
        sort: criteria.getSort().isSorted()
          ? documentDialect.buildSortDocument(criteria.getSort(), metadata)
          : null,
        limit: criteria.getLimit(),
        skip: criteria.getOffset(),
      );

      final mapper = EntityRowMapper<dynamic>(metadata);
      final entities = [for (final document in documents) mapper.mapRow(document)];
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
  /// Binds the named arguments, uses the statement as written for a native
  /// query or translates it with [translateJql] otherwise, and expands
  /// `:name` placeholders.
  ///
  /// A modifying query runs through `execute` and returns the affected count
  /// for count/scalar return kinds (and `null` otherwise). A select runs
  /// through `query` and maps the rows by [ReturnKind]:
  ///
  /// - single: `null` when empty, a mapped row when exactly one, otherwise
  ///   [IncorrectResultSizeDataAccessException].
  /// - collection: every row mapped.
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

    final sql = declared.nativeQuery
        ? declared.value
        : translateJql(declared.value);
    final expanded = expandNamedParameters(sql, bound.getNamed());
    final lock = queryMethod.getLock()?.getValue();
    final lockClause = lock == null || lock.isOptimistic() || queryMethod.isModifying()
        ? ''
        : lock.isExclusive()
            ? ' FOR UPDATE'
            : ' FOR SHARE';
    final statement = '${expanded.sql}$lockClause';

    if (queryMethod.isModifying()) {
      final affected = await _getAmbientClient().execute(
        statement,
        parameters: expanded.parameters,
      );
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    final result = await _getAmbientClient().query(
      statement,
      parameters: expanded.parameters,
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
      case ReturnKind.stream:
        return [
          for (final row in result.getRows()) ...[
            mapper.mapRow(row)
          ]
        ];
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
  /// [UnsupportedOperationException] for non-native JQL and page/slice results,
  /// and [IllegalArgumentException] for invalid JSON or a missing update block.
  /// {@endtemplate}
  Future<dynamic> _executeDeclaredDocument(
    QueryMethod queryMethod,
    Query declared,
    BoundParameters bound,
  ) async {
    if (!declared.nativeQuery) {
      if (queryMethod.isModifying()) {
        final parsed = _parseSimpleDocumentUpdateJql(declared.value, bound.getNamed());
        if (parsed == null) {
          throw UnsupportedOperationException(
            'JQL modifying @Query on a document store must look like '
            'UPDATE Entity [alias] SET prop = :param [, ...] [WHERE ...]: ${declared.value}',
          );
        }

        final affected = await _getAmbientClient().updateDocuments(
          metadata.getTableName(),
          parsed.filter,
          parsed.update,
        );
        return switch (queryMethod.getReturnKind()) {
          ReturnKind.count || ReturnKind.scalar => affected,
          _ => null,
        };
      }

      final criteria = _parseSimpleDocumentJql(declared.value, bound.getNamed());
      final filter = (dialect as DocumentDialect).buildFilterDocument(criteria);
      final client = _getAmbientClient();
      final table = metadata.getTableName();
      final mapper = EntityRowMapper<dynamic>(metadata);

      switch (queryMethod.getReturnKind()) {
        case ReturnKind.count:
          return await client.countDocuments(table, filter);
        case ReturnKind.exists:
          return (await client.findDocuments(table, filter, limit: 1)).isNotEmpty;
        case ReturnKind.single:
          final documents = await client.findDocuments(table, filter, limit: 2);
          if (documents.length > 1) {
            throw IncorrectResultSizeDataAccessException(
              'Expected at most one document for ${queryMethod.getName()}, got ${documents.length}',
              1,
              documents.length,
            );
          }
          return documents.firstOrNull == null ? null : mapper.mapRow(documents.first);
        case ReturnKind.collection:
        case ReturnKind.stream:
          final documents = await client.findDocuments(table, filter);
          return [for (final document in documents) mapper.mapRow(document)];
        case ReturnKind.scalar:
          final documents = await client.findDocuments(table, filter, limit: 1);
          return documents.firstOrNull?.values.firstOrNull;
        case ReturnKind.void$:
          await client.findDocuments(table, filter, limit: 1);
          return null;
        case ReturnKind.page:
        case ReturnKind.slice:
          throw UnsupportedOperationException(
            'JQL document @Query methods returning Page/Slice are not supported',
          );
      }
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

    if (queryMethod.isModifying()) {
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

    final documents = await client.findDocuments(
      table,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
    );
    final mapper = EntityRowMapper<dynamic>(metadata);
    final entities = [for (final row in documents) mapper.mapRow(row)];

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
      case ReturnKind.stream:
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
    }
  }

  /// {@template jetleaf_proxyable_repository_parse_simple_document_jql}
  /// Parses a minimal JQL `SELECT` into [QueryCriteria].
  ///
  /// Supported shape:
  /// `SELECT <projection> FROM <Entity> [alias] [WHERE alias.prop OP :param
  /// [AND ...]]`. Operators are `=`, `<>`, `!=`, `>`, `>=`, `<`, `<=` and
  /// `LIKE`. Anything else (joins, OR, ORDER BY, subqueries) is rejected with
  /// [UnsupportedOperationException].
  ///
  /// ### Parameters
  /// - [jql]: the statement text.
  /// - [named]: the bound named values.
  ///
  /// ### Returns
  /// Select criteria whose predicate is the AND of the parsed terms.
  /// {@endtemplate}
  QueryCriteria _parseSimpleDocumentJql(String jql, Map<String, Object?> named) {
    final statement = RegExp(
      r'^\s*SELECT\s+.+?\s+FROM\s+([A-Za-z_]\w*)(?:\s+(?:AS\s+)?([A-Za-z_]\w*))?(?:\s+WHERE\s+(.+?))?\s*$',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(jql);

    if (statement == null) {
      throw UnsupportedOperationException(
        'Unsupported document JQL (expected SELECT ... FROM Entity [alias] [WHERE ...]): $jql',
      );
    }

    final entityName = statement.group(1)!;
    if (entityName != metadata.getSimpleName()) {
      throw UnsupportedOperationException(
        'Document JQL must select from ${metadata.getSimpleName()}, got $entityName',
      );
    }

    final alias = statement.group(2);
    final where = statement.group(3);
    final criteria = <Criterion>[];
    final values = <Object?>[];

    if (where != null && where.trim().isNotEmpty) {
      for (final term in where.split(RegExp(r'\s+AND\s+', caseSensitive: false))) {
        final match = RegExp(
          r'^\s*(?:([A-Za-z_]\w*)\.)?([A-Za-z_]\w*)\s*(=|<>|!=|>=|<=|>|<|LIKE)\s*:([A-Za-z_]\w*)\s*$',
          caseSensitive: false,
        ).firstMatch(term);

        if (match == null) {
          throw UnsupportedOperationException(
            'Unsupported document JQL term "$term" (only simple AND comparisons are supported)',
          );
        }

        final qualifier = match.group(1);
        if (qualifier != null && alias != null && qualifier != alias) {
          throw UnsupportedOperationException(
            'Document JQL alias "$qualifier" does not match "$alias"',
          );
        }

        final property = match.group(2)!;
        final operator = switch (match.group(3)!.toUpperCase()) {
          '=' => PartOperator.equals,
          '<>' || '!=' => PartOperator.notEquals,
          '>' => PartOperator.greaterThan,
          '>=' => PartOperator.greaterThanEqual,
          '<' => PartOperator.lessThan,
          '<=' => PartOperator.lessThanEqual,
          'LIKE' => PartOperator.like,
          _ => throw UnsupportedOperationException('Unsupported operator ${match.group(3)}'),
        };
        final parameter = match.group(4)!;
        if (!named.containsKey(parameter)) {
          throw QueryDerivationException(
            'No argument bound for parameter ":$parameter"',
            methodName: parameter,
          );
        }

        criteria.add(PartCriterion(Part(property: property, operator_: operator)));
        values.add(named[parameter]);
      }
    }

    return QueryCriteria.select(
      metadata: metadata,
      predicate: criteria.isEmpty ? null : CompositeCriterion.and(criteria),
      values: values,
    );
  }

  /// {@template jetleaf_proxyable_repository_parse_simple_document_update_jql}
  /// Parses a minimal document `UPDATE Entity SET prop = :param [WHERE ...]`.
  ///
  /// The `SET` properties are resolved to column names and the `WHERE` clause
  /// is parsed with [_parseSimpleDocumentJql] by synthesizing a `SELECT`.
  ///
  /// ### Parameters
  /// - [jql]: the update statement.
  /// - [named]: the bound named values.
  ///
  /// ### Returns
  /// A filter and `$set` update, or `null` when the statement is not a simple
  /// document update.
  ///
  /// ### Throws
  /// - [UnsupportedOperationException] when the entity name or alias does not
  ///   match the repository metadata, or a `SET` term is not `prop = :param`.
  /// - [QueryDerivationException] when a property has no column or a parameter
  ///   is not bound.
  /// {@endtemplate}
  ({Map<String, Object?> filter, Map<String, Object?> update})? _parseSimpleDocumentUpdateJql(
    String jql,
    Map<String, Object?> named,
  ) {
    final statement = RegExp(
      r'^\s*UPDATE\s+([A-Za-z_]\w*)(?:\s+(?:AS\s+)?([A-Za-z_]\w*))?\s+SET\s+(.+?)(?:\s+WHERE\s+(.+))?\s*$',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(jql);

    if (statement == null) return null;

    final entityName = statement.group(1)!;
    if (entityName != metadata.getSimpleName()) {
      throw UnsupportedOperationException(
        'Document JQL must update ${metadata.getSimpleName()}, got $entityName',
      );
    }

    final alias = statement.group(2);
    final update = <String, Object?>{};
    for (final term in statement.group(3)!.split(',')) {
      final match = RegExp(
        r'^\s*(?:([A-Za-z_]\w*)\.)?([A-Za-z_]\w*)\s*=\s*:([A-Za-z_]\w*)\s*$',
      ).firstMatch(term);
      if (match == null) {
        throw UnsupportedOperationException('Unsupported document JQL SET term "$term"');
      }

      final qualifier = match.group(1);
      if (qualifier != null && alias != null && qualifier != alias) {
        throw UnsupportedOperationException(
          'Document JQL alias "$qualifier" does not match "$alias"',
        );
      }

      final column = metadata.getColumnByProperty(match.group(2)!);
      if (column == null) {
        throw QueryDerivationException(
          'No column for property "${match.group(2)}" on ${metadata.getSimpleName()}',
        );
      }

      final parameter = match.group(3)!;
      if (!named.containsKey(parameter)) {
        throw QueryDerivationException(
          'No argument bound for parameter ":$parameter"',
          methodName: parameter,
        );
      }
      update[column.getName()] = named[parameter];
    }

    final where = statement.group(4);
    final whereAlias = alias ?? 'e';
    final criteria = where == null || where.trim().isEmpty
        ? QueryCriteria.select(metadata: metadata)
        : _parseSimpleDocumentJql(
            'SELECT $whereAlias FROM ${metadata.getSimpleName()} $whereAlias WHERE $where',
            named,
          );

    return (
      filter: (dialect as DocumentDialect).buildFilterDocument(criteria),
      update: {'\$set': update},
    );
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