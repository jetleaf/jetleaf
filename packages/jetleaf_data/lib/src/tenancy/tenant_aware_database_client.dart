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

import '../annotation/transactional.dart';
import '../driver/client/database_client.dart';
import '../driver/client/query_result.dart';
import '../driver/execution/row_cursor.dart';
import '../driver/execution/statement_options.dart';
import '../driver/execution/tailable_query_client.dart';
import './tenant_context.dart';
import './tenant_resolver.dart';

/// {@template jetleaf_tenant_sql_predicate}
/// A SQL statement rewritten with a tenant predicate plus its parameters.
///
/// [SqlTenantPredicateRenderer] produces it; the tenant-aware client executes
/// [getSql] with [getParameters].
///
/// ### See Also
/// - [SqlTenantPredicateRenderer]
/// {@endtemplate}
final class TenantSqlPredicate with EqualsAndHashCode {
  /// {@template jetleaf_tenant_sql_predicate_class}
  /// Reflective [Class] handle for [TenantSqlPredicate].
  /// {@endtemplate}
  static final Class<TenantSqlPredicate> CLASS = Class<TenantSqlPredicate>(null, PackageNames.DATA);

  /// {@template jetleaf_tenant_sql_predicate_sql_field}
  /// The rewritten SQL text.
  ///
  /// Returned by [getSql] and executed by the tenant-aware client.
  /// {@endtemplate}
  final String _sql;

  /// {@template jetleaf_tenant_sql_predicate_parameters_field}
  /// The bind values for [_sql], in placeholder order.
  ///
  /// Returned by [getParameters]. It is the complete list for the rewritten
  /// statement, including any tenant parameter the renderer added.
  /// {@endtemplate}
  final List<Object?> _parameters;

  /// {@template jetleaf_tenant_sql_predicate_constructor}
  /// Creates a rewritten statement.
  ///
  /// Both arguments are stored by reference; the renderer is responsible for
  /// keeping them consistent.
  ///
  /// ### Parameters
  /// - `sql`: the final SQL text, returned by [getSql].
  /// - `parameters`: bind values for it, in placeholder order, returned by
  ///   [getParameters].
  /// {@endtemplate}
  const TenantSqlPredicate(this._sql, this._parameters);

  /// {@template jetleaf_tenant_sql_predicate_get_sql}
  /// Returns the rewritten SQL text.
  ///
  /// ### Returns
  /// The statement with the tenant predicate applied, or the original text
  /// when no renderer rewrote it.
  /// {@endtemplate}
  String getSql() => _sql;

  /// {@template jetleaf_tenant_sql_predicate_get_parameters}
  /// Returns the bind values.
  ///
  /// ### Returns
  /// The parameter list matching [getSql], including any tenant value.
  /// {@endtemplate}
  List<Object?> getParameters() => _parameters;

  @override
  List<Object?> equalizedProperties() => [_sql, _parameters];
}

/// {@template jetleaf_sql_tenant_predicate_renderer}
/// Hook that injects a tenant predicate into a SQL statement.
///
/// SQL has no generic way to add a filter: the predicate must be placed in the
/// right clause, joined to existing conditions and bound with the right
/// placeholder syntax for the dialect. That is dialect-specific work, so the
/// tenant-aware client delegates it to this contract instead of guessing.
///
/// ### Contract and invariants
/// - [render] must return a statement that is valid for the target dialect and
///   semantically restricted to [tenantId].
/// - It receives the original parameters and must return the complete final
///   parameter list, including any tenant parameter it adds.
/// - It is called for both [SqlCapableClient.query] and
///   [SqlCapableClient.execute]; implementations must handle writes as well as
///   reads, or return the statement unchanged when a predicate cannot be
///   applied.
///
/// ### See Also
/// - [TenantAwareDatabaseClient]
/// - [TenantSqlPredicate]
/// {@endtemplate}
abstract interface class SqlTenantPredicateRenderer {
  /// {@template jetleaf_sql_tenant_predicate_renderer_class}
  /// Reflective [Class] handle for [SqlTenantPredicateRenderer].
  /// {@endtemplate}
  static final Class<SqlTenantPredicateRenderer> CLASS = Class<SqlTenantPredicateRenderer>(null, PackageNames.DATA);

  /// {@template jetleaf_sql_tenant_predicate_renderer_render}
  /// Rewrites [sql] so it only touches [tenantId].
  ///
  /// ### Parameters
  /// - [sql]: the original statement.
  /// - [parameters]: its bind values.
  /// - [tenantId]: the tenant to restrict to.
  ///
  /// ### Returns
  /// The rewritten statement and complete parameter list.
  /// {@endtemplate}
  TenantSqlPredicate render(String sql, List<Object?> parameters, String tenantId);
}

/// {@template jetleaf_tenant_aware_database_client}
/// [DatabaseClient] decorator that scopes operations to a tenant.
///
/// For **document operations** it appends a tenant field to every filter
/// (and to inserted documents), so reads and writes can only see one tenant's
/// data. For **SQL** it applies an optional [SqlTenantPredicateRenderer] hook.
///
/// ### The SQL limitation
/// Unlike document filters, a SQL statement cannot be tenant-scoped by
/// appending a map entry. The predicate has to be injected into the correct
/// clause with the dialect's placeholder syntax, and the parameter list has to
/// be updated consistently. This decorator deliberately does not parse SQL:
/// without a [SqlTenantPredicateRenderer] the SQL path passes statements
/// through **unchanged**, which means SQL isolation depends entirely on the
/// statements the caller writes. Supply a dialect-specific renderer to enforce
/// it centrally.
///
/// ### Tenant resolution
/// [TenantResolver] (with [TenantResolutionContext] from the optional
/// context provider) is consulted first; its result wins. When it returns
/// `null`, the ambient [TenantContext] value is used. With no tenant at all,
/// operations are delegated unchanged.
///
/// ### Example
/// ```dart
/// final client = TenantAwareDatabaseClient(
///   delegate: mongoClient,
///   resolver: const FixedTenantResolver('acme'),
/// );
/// await client.findDocuments('users', {'active': true});
/// // delegate receives {'active': true, 'tenant_id': 'acme'}
/// ```
///
/// ### See Also
/// - [DatabaseClient]
/// - [TenantContext]
/// - [TenantResolver]
/// - [SqlTenantPredicateRenderer]
/// {@endtemplate}
final class TenantAwareDatabaseClient extends DatabaseClient implements TailableQueryClient {
  /// {@template jetleaf_tenant_aware_database_client_class}
  /// Reflective [Class] handle for [TenantAwareDatabaseClient].
  /// {@endtemplate}
  static final Class<TenantAwareDatabaseClient> CLASS = Class<TenantAwareDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_tenant_aware_database_client_default_tenant_field}
  /// Default document field carrying the tenant: `tenant_id`.
  ///
  /// Used when the constructor's `tenantField` is omitted. It is also the field
  /// the example filters show, so documents written by this client are
  /// readable by another client that keeps the default.
  /// {@endtemplate}
  static const String defaultTenantField = 'tenant_id';

  /// {@template jetleaf_tenant_aware_database_client_delegate_field}
  /// The client every operation is delegated to, after tenant scoping.
  ///
  /// Captured by the constructor and never replaced. Operations that carry no
  /// tenant filter forward to it unchanged.
  /// {@endtemplate}
  final DatabaseClient _delegate;

  /// {@template jetleaf_tenant_aware_database_client_resolver_field}
  /// Optional resolver consulted before the ambient tenant.
  ///
  /// `null` when the constructor was not given one; [_resolveTenant] then falls
  /// back to [TenantContext.getCurrent].
  /// {@endtemplate}
  final TenantResolver? _resolver;

  /// {@template jetleaf_tenant_aware_database_client_context_provider_field}
  /// Optional supplier of the [TenantResolutionContext] passed to [_resolver].
  ///
  /// `null` means an empty context is used, so resolvers that read request
  /// headers need one that returns the current request data.
  /// {@endtemplate}
  final TenantResolutionContext Function()? _contextProvider;

  /// {@template jetleaf_tenant_aware_database_client_tenant_field}
  /// Document field used for tenant isolation.
  ///
  /// Defaults to [defaultTenantField]. It is added to inserted documents and
  /// to every filter handled by [_withTenant].
  /// {@endtemplate}
  final String _tenantField;

  /// {@template jetleaf_tenant_aware_database_client_sql_predicate_renderer_field}
  /// Optional hook that rewrites SQL with a tenant predicate.
  ///
  /// `null` when the constructor was not given one, in which case SQL passes
  /// through unchanged. [_renderSql] calls it only when a tenant is resolved.
  /// {@endtemplate}
  final SqlTenantPredicateRenderer? _sqlPredicateRenderer;

  /// {@template jetleaf_tenant_aware_database_client_constructor}
  /// Creates the tenant-aware decorator.
  ///
  /// ### Parameters
  /// - [delegate]: the client that performs the real work.
  /// - [resolver]: optional tenant resolver. When omitted only the ambient
  ///   [TenantContext] is consulted.
  /// - [contextProvider]: optional supplier of the resolution context (for
  ///   example the current request's headers).
  /// - [tenantField]: document field used for tenant isolation. Defaults to
  ///   [defaultTenantField].
  /// - [sqlPredicateRenderer]: optional hook that rewrites SQL with a tenant
  ///   predicate. Without it SQL is not filtered.
  /// {@endtemplate}
  TenantAwareDatabaseClient({
    required DatabaseClient delegate,
    TenantResolver? resolver,
    TenantResolutionContext Function()? contextProvider,
    String tenantField = defaultTenantField,
    SqlTenantPredicateRenderer? sqlPredicateRenderer,
  })  : _delegate = delegate,
        _resolver = resolver,
        _contextProvider = contextProvider,
        _tenantField = tenantField,
        _sqlPredicateRenderer = sqlPredicateRenderer;

  /// {@template jetleaf_tenant_aware_database_client_get_delegate}
  /// Returns the wrapped client.
  ///
  /// ### Returns
  /// The [DatabaseClient] passed to the constructor.
  /// {@endtemplate}
  DatabaseClient getDelegate() => _delegate;

  /// {@template jetleaf_tenant_aware_database_client_get_resolver}
  /// Returns the configured resolver, if any.
  ///
  /// ### Returns
  /// The [TenantResolver] passed to the constructor, or `null`.
  /// {@endtemplate}
  TenantResolver? getResolver() => _resolver;

  /// {@template jetleaf_tenant_aware_database_client_get_tenant_field}
  /// Returns the document field used for tenant isolation.
  ///
  /// ### Returns
  /// The configured field, [defaultTenantField] unless overridden.
  /// {@endtemplate}
  String getTenantField() => _tenantField;

  /// {@template jetleaf_tenant_aware_database_client_get_sql_predicate_renderer}
  /// Returns the SQL predicate hook, if any.
  ///
  /// ### Returns
  /// The [SqlTenantPredicateRenderer] passed to the constructor, or `null`
  /// when SQL is not tenant-filtered.
  /// {@endtemplate}
  SqlTenantPredicateRenderer? getSqlPredicateRenderer() => _sqlPredicateRenderer;

  /// {@template jetleaf_tenant_aware_database_client_resolve_tenant}
  /// Resolves the tenant for one operation.
  ///
  /// The configured [TenantResolver] is consulted first, with the context from
  /// [_contextProvider] or an empty one. When it returns `null` - or no resolver
  /// is configured - the ambient [TenantContext] value is used. A `null` result
  /// means the operation runs without tenant scoping.
  /// {@endtemplate}
  Future<String?> _resolveTenant() async {
    final resolver = _resolver;
    if (resolver != null) {
      final context = _contextProvider?.call() ?? const TenantResolutionContext();
      final resolved = await resolver.resolve(context);
      if (resolved != null) {
        return resolved;
      }
    }
    return TenantContext.getCurrent();
  }

  /// {@template jetleaf_tenant_aware_database_client_with_tenant}
  /// Returns [filter] restricted to [tenant].
  ///
  /// When the filter has no tenant field, the field is added as a plain entry.
  /// When it already has one - a caller may target a specific tenant - the
  /// result is `$and: [filter, {tenantField: tenant}]`, so both conditions must
  /// hold instead of silently overwriting the caller's value.
  /// {@endtemplate}
  Map<String, Object?> _withTenant(Map<String, Object?> filter, String tenant) {
    if (!filter.containsKey(_tenantField)) {
      return <String, Object?>{...filter, _tenantField: tenant};
    }

    return <String, Object?>{
      r'$and': <Object?>[filter, <String, Object?>{_tenantField: tenant}],
    };
  }

  /// {@template jetleaf_tenant_aware_database_client_render_sql}
  /// Rewrites [sql] for the resolved tenant, when possible.
  ///
  /// Returns the statement unchanged when no tenant is resolved or no
  /// [SqlTenantPredicateRenderer] is configured; otherwise it delegates to the
  /// renderer with the tenant and the original parameters.
  /// {@endtemplate}
  Future<TenantSqlPredicate> _renderSql(String sql, List<Object?> parameters) async {
    final tenant = await _resolveTenant();
    final renderer = _sqlPredicateRenderer;
    if (tenant == null || renderer == null) {
      return TenantSqlPredicate(sql, parameters);
    }
    return renderer.render(sql, parameters, tenant);
  }

  @override
  bool supportsSql() => _delegate.supportsSql();

  @override
  bool supportsDocuments() => _delegate.supportsDocuments();

  @override
  bool hasTransactionSupport() => _delegate.hasTransactionSupport();

  @override
  bool supportsStreaming() => _delegate.supportsStreaming();

  @override
  bool supportsDocumentStreaming() => _delegate.supportsDocumentStreaming();

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    final rendered = await _renderSql(sql, parameters);
    return _delegate.query(rendered.getSql(), parameters: rendered.getParameters());
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    final rendered = await _renderSql(sql, parameters);
    return _delegate.execute(rendered.getSql(), parameters: rendered.getParameters());
  }

  @override
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) async {
    final rendered = await _renderSql(sql, parameters);
    return _delegate.queryWithOptions(
      rendered.getSql(),
      parameters: rendered.getParameters(),
      options: options,
    );
  }

  @override
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) async {
    final rendered = await _renderSql(sql, parameters);
    return _delegate.executeWithOptions(
      rendered.getSql(),
      parameters: rendered.getParameters(),
      options: options,
    );
  }

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    final rendered = await _renderSql(sql, parameters);
    return _delegate.openCursor(
      rendered.getSql(),
      parameters: rendered.getParameters(),
      requireStreaming: requireStreaming,
    );
  }

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    final tenant = await _resolveTenant();
    return _delegate.openDocumentCursor(
      collection,
      tenant == null ? filter : _withTenant(filter, tenant),
      sort: sort,
      limit: limit,
      skip: skip,
    );
  }

  @override
  Future<int?> getLastInsertId() => _delegate.getLastInsertId();

  @override
  Future<int?> lastInsertId() => _delegate.lastInsertId();

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) async {
    final tenant = await _resolveTenant();
    if (tenant == null) {
      return _delegate.insertDocument(collection, document);
    }

    return _delegate.insertDocument(collection, <String, Object?>{...document, _tenantField: tenant});
  }

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) async {
    final tenant = await _resolveTenant();
    return _delegate.updateDocuments(collection, tenant == null ? filter : _withTenant(filter, tenant), update);
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) async {
    final tenant = await _resolveTenant();
    return _delegate.deleteDocuments(collection, tenant == null ? filter : _withTenant(filter, tenant));
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    final tenant = await _resolveTenant();
    return _delegate.findDocuments(
      collection,
      tenant == null ? filter : _withTenant(filter, tenant),
      sort: sort,
      limit: limit,
      skip: skip,
    );
  }

  @override
  Future<List<Map<String, Object?>>> findDocumentsWithOptions(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
    StatementOptions options = StatementOptions.defaults,
  }) async {
    final tenant = await _resolveTenant();
    return _delegate.findDocumentsWithOptions(
      collection,
      tenant == null ? filter : _withTenant(filter, tenant),
      sort: sort,
      limit: limit,
      skip: skip,
      options: options,
    );
  }

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) async* {
    final tenant = await _resolveTenant();
    final delegate = _delegate;
    if (delegate is! TailableQueryClient) {
      throw UnsupportedOperationException(
        '${delegate.runtimeType} does not support tailable cursors.',
      );
    }
    yield* (delegate as TailableQueryClient).tailDocuments(
      collection,
      tenant == null ? filter : _withTenant(filter, tenant),
      awaitData: awaitData,
      maxAwaitTimeMS: maxAwaitTimeMS,
    );
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) async {
    final tenant = await _resolveTenant();
    return _delegate.countDocuments(collection, tenant == null ? filter : _withTenant(filter, tenant));
  }

  @override
  Future<bool> isValid([String validationQuery = 'SELECT 1']) => _delegate.isValid(validationQuery);

  @override
  Future<void> beginTransaction() => _delegate.beginTransaction();

  @override
  Future<void> commitTransaction() => _delegate.commitTransaction();

  @override
  Future<void> rollbackTransaction() => _delegate.rollbackTransaction();

  @override
  Future<void> setReadOnly(bool readOnly) => _delegate.setReadOnly(readOnly);

  @override
  bool supportsIsolationLevels() => _delegate.supportsIsolationLevels();

  @override
  Future<void> setIsolationLevel(Isolation isolation) => _delegate.setIsolationLevel(isolation);

  @override
  bool supportsSavepoints() => _delegate.supportsSavepoints();

  @override
  Future<void> createSavepoint(String name) => _delegate.createSavepoint(name);

  @override
  Future<void> rollbackToSavepoint(String name) => _delegate.rollbackToSavepoint(name);

  @override
  Future<void> releaseSavepoint(String name) => _delegate.releaseSavepoint(name);

  @override
  Future<void> resetTransactionState() => _delegate.resetTransactionState();

  @override
  Future<void> close() => _delegate.close();
}