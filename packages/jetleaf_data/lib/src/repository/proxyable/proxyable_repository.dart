import 'package:jetleaf_core/lang.dart';

import '../../dialect/base/database_dialect.dart';
import '../../dialect/base/document_dialect.dart';
import '../../dialect/base/sql_dialect.dart';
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
  /// Reflective class descriptor for [ProxyableRepository].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<ProxyableRepository>()` comparisons and type lookups work without
  /// mirrors.
  static final Class<ProxyableRepository> CLASS = Class<ProxyableRepository>(null, PackageNames.DATA);

  /// The repository contract this proxy stands in for.
  ///
  /// It is used to look up a reflected [Method] by name and to describe the
  /// proxy in diagnostics.
  final Class<dynamic> _repositoryClass;

  /// The client used when no transaction-bound connection is active.
  ///
  /// A [DatabaseClient] is the execution boundary: it runs queries and
  /// statements, exposes transaction control and document operations, and is
  /// normally backed by a pooled connection. Inside a transaction the proxy
  /// uses the zone-bound connection instead of this one.
  final DatabaseClient _client;

  /// Binds method arguments to query parameters.
  ///
  /// It is created with the default [TypeConverterRegistry], which converts
  /// Dart values to their column representations and is shared with the rest
  /// of the data layer. The binder is stateless between calls.
  final ParameterBinder _binder = ParameterBinder();

  /// Optional factory that builds a page typed for the repository entity.
  ///
  /// The executor supplies it from the repository instance, whose generic
  /// arguments are reified (`JetleafRepository<Account, String>`), so the
  /// produced object is a real `Page<Account>` rather than
  /// `SimplePage<dynamic>`. Without it the proxy falls back to the dynamic
  /// page.
  final PageFactory? _pageFactory;

  /// Optional strategy deciding between declared and derived execution.
  ///
  /// `null` keeps the framework default. The strategy cannot affect CRUD
  /// dispatch, which runs before [QueryMethod] is built.
  final RepositoryQueryLookupStrategy? _lookupStrategy;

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
  ///   `_pageFactory`.
  ///
  /// {@macro jetleaf_dynamic_repository_proxy}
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
  Class<dynamic> getRepositoryClass() => _repositoryClass;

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
  EntityMetadata<dynamic> getMetadata() => metadata;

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
  DatabaseClient getClient() => _client;

  /// Returns the [DatabaseDialect] producing SQL or document queries.
  ///
  /// A dialect is the engine-specific half of the data layer: it escapes
  /// identifiers, renders a [QueryCriteria] into a [RenderedQuery] (SQL text
  /// plus parameters, or a document filter), builds DDL, and supplies the type
  /// mapper. The concrete type decides the execution path here: a
  /// [DocumentDialect] uses document operations, a [SqlDialect] renders SQL.
  ///
  /// ### Returns
  /// The dialect supplied at construction.
  DatabaseDialect getDialect() => dialect;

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
  SimpleJetleafRepository<dynamic, Object?> getSimpleRepository() => simple;

  @override
  String toString() => 'ProxyableRepository<${_repositoryClass.getName()}>';

  @override
  int get hashCode => _repositoryClass.getName().hashCode;

  @override
  bool operator ==(Object other) =>
    other is ProxyableRepository &&
    other._repositoryClass == _repositoryClass;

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

  /// Invokes a reflected repository [method] with [positional] and [named]
  /// arguments.
  ///
  /// ### Parameters
  /// - [method]: the reflected repository method.
  /// - [positional]: its positional arguments.
  /// - [named]: its named arguments, keyed by [Symbol].
  ///
  /// ### Returns
  /// The CRUD result, the mapped query result, a count, a boolean, or `null`,
  /// depending on the method and its return kind.
  ///
  /// ### Behavior
  /// CRUD operations are dispatched first. Anything else is analyzed by
  /// [QueryMethod], its arguments are normalized to declaration order, and it
  /// runs as a declared `@Query` or a derived query.
  ///
  /// ### Throws
  /// [QueryDerivationException] for an unparsable method name, and
  /// [IncorrectResultSizeDataAccessException] when a single-result query
  /// matches more than one row.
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

    final queryMethod = QueryMethod.of(method, metadata);
    final ordered = ParameterBinder.normalizeArguments(
      positional,
      named,
      method,
      methodName: memberName,
    );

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

  /// Dispatches an intercepted call by member name.
  ///
  /// Tries the CRUD operations first, then looks the method up on the
  /// repository contract and delegates to [invokeMethod].
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when the contract declares no method with
  /// that name.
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
        );
        return _fetchMapped(criteria);
      case ReturnKind.page:
      case ReturnKind.slice:
        final effectivePageable = pageable ?? PageRequest(0, 20);
        final criteria = _selectCriteria(
          tree,
          bound.getPositional(),
          null,
          effectivePageable,
          cap: effectivePageable.getPageSize(),
        );
        final rows = await _fetchMapped(criteria);
        final total = queryMethod.getReturnKind() == ReturnKind.page
          ? await simple.countByCriteria(
              QueryCriteria.count(
                metadata: metadata,
                predicate: tree.getPredicate(),
                values: bound.getPositional(),
              ),
            )
          : rows.length;
        final pageFactory = _pageFactory;
        if (pageFactory != null) {
          return pageFactory(rows, effectivePageable, total);
        }
        return SimplePage<dynamic>(rows, effectivePageable, total);
      case ReturnKind.count:
        return simple.executeQueryCount(tree, bound.getPositional());
      case ReturnKind.exists:
        return simple.executeQueryExists(tree, bound.getPositional());
      case ReturnKind.scalar:
        return simple.executeQueryCount(tree, bound.getPositional());
      case ReturnKind.void$:
        await simple.executeQueryDelete(tree, bound.getPositional());
        return null;
    }
  }

  /// Builds the select criteria for a derived query.
  ///
  /// Sort precedence is the [Pageable]'s sort (when sorted), then an explicit
  /// [Sort] argument, then the tree's `OrderBy`.
  ///
  /// The limit is the page size when [pageable] is paged, otherwise the tree
  /// limit and then [cap]. The offset is applied only for a paged request.
  /// `distinct` comes from the tree.
  QueryCriteria _selectCriteria(
    PartTree tree,
    List<Object?> values,
    Sort? sort,
    Pageable? pageable, {
    int? cap,
  }) {
    final selectSort = pageable != null && pageable.getSort().isSorted()
      ? pageable.getSort()
      : (sort ?? tree.getSort());

    return QueryCriteria.select(
      metadata: metadata,
      predicate: tree.getPredicate(),
      values: values,
      sort: selectSort,
      limit: pageable?.isPaged() ?? false
          ? pageable!.getPageSize()
          : tree.getLimit() ?? cap,
      offset: pageable?.isPaged() ?? false ? pageable!.getOffset() : null,
      distinct: tree.isDistinct(),
    );
  }

  /// Runs [criteria] and maps the result rows to entity instances.
  ///
  /// For a document dialect it calls `findDocuments` with the built filter,
  /// an optional sort, the limit and the skip. Otherwise it renders the
  /// criteria with the SQL dialect and calls `query` with the rendered
  /// parameters. Both use the ambient client and map each row with
  /// [EntityRowMapper].
  ///
  /// ### Returns
  /// The mapped entities, in result order.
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
      return [for (final document in documents) mapper.mapRow(document)];
    }

    final rendered = (dialect as SqlDialect).renderQuery(criteria);
    final result = await _getAmbientClient().query(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );
    final mapper = EntityRowMapper<dynamic>(metadata);
    return [for (final row in result.getRows()) mapper.mapRow(row)];
  }

  /// Returns the client operations should use.
  ///
  /// Inside a transaction it is the zone-bound [PooledConnection], so every
  /// statement joins the same transaction. Outside one it is the fallback
  /// [_client].
  DatabaseClient _getAmbientClient() => ZoneTransactionHolder.getCurrent()?.getResourceOrNull()?.getClient() ?? _client;

  // =========================================================================
  // Declared queries (@Query)
  // =========================================================================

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
  Future<dynamic> _executeDeclared(QueryMethod queryMethod, List<Object?> orderedArguments) async {
    final declared = queryMethod.getDeclaredQuery()!;
    final bound = _binder.bindNamed(
      orderedArguments,
      queryMethod.getMethod(),
      methodName: queryMethod.getName(),
      query: declared.value,
    );

    final sql = declared.nativeQuery
        ? declared.value
        : translateJql(declared.value);
    final expanded = expandNamedParameters(sql, bound.getNamed());

    if (queryMethod.isModifying()) {
      final affected = await _getAmbientClient().execute(
        expanded.sql,
        parameters: expanded.parameters,
      );
      return switch (queryMethod.getReturnKind()) {
        ReturnKind.count || ReturnKind.scalar => affected,
        _ => null,
      };
    }

    final result = await _getAmbientClient().query(
      expanded.sql,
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
        return (result.getRows().firstOrNull?.values.first as num?)?.toInt() ?? 0;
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

  /// Returns the plain name of [symbol].
  ///
  /// `Symbol.toString()` yields `Symbol("name")` on the VM; the name is
  /// extracted from that form, with a fallback that strips a leading `#`.
  static String _symbolName(Symbol symbol) {
    final raw = symbol.toString();
    final match = RegExp(r'Symbol\("([A-Za-z_][A-Za-z0-9_]*)"\)').firstMatch(raw);
    return match?.group(1) ?? (raw.startsWith('#') ? raw.substring(1) : raw);
  }
}