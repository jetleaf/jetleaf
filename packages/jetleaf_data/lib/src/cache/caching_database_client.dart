// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import '../annotation/transactional.dart';
import '../driver/client/database_client.dart';
import '../driver/client/query_result.dart';
import './repository_cache.dart';

/// {@template jetleaf_caching_database_client}
/// [DatabaseClient] decorator that memoizes read results.
///
/// It delegates every operation to an inner client and keeps the results of
/// **reads** in a [RepositoryCache]:
/// - SQL reads issued through [query].
/// - Document reads: [findDocuments] and [countDocuments].
///
/// Writes are never cached. [execute], [insertDocument], [updateDocuments]
/// and [deleteDocuments] always reach the delegate, and by default they also
/// clear the cache afterwards ([evictOnWrite]) so a stale read cannot survive
/// a mutation.
///
/// ### Scope and caveats
/// - [query] is assumed to be a read. The [SqlCapableClient] contract also
///   allows `INSERT ... RETURNING`, so a caller that uses [query] for writes
///   should pass a [cacheable] predicate that rejects them.
/// - Cached values are returned by reference. Mutating a returned
///   [QueryResult] row list or document map also mutates the cached copy.
/// - Transaction boundaries are not tracked: entries cached outside a
///   transaction are not rolled back with it. Eviction on write keeps this
///   conservative but not perfectly consistent.
///
/// ### Example
/// ```dart
/// final caching = CachingDatabaseClient(delegate: client);
/// await caching.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
/// await caching.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
/// // The delegate ran the statement once.
/// ```
///
/// ### See Also
/// - [DatabaseClient]
/// - [RepositoryCache]
/// {@endtemplate}
final class CachingDatabaseClient extends DatabaseClient {
  /// {@template jetleaf_caching_database_client_class}
  /// Reflective [Class] handle for [CachingDatabaseClient].
  /// {@endtemplate}
  static final Class<CachingDatabaseClient> CLASS = Class<CachingDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_caching_database_client_delegate_field}
  /// The inner client every operation is delegated to.
  ///
  /// Reads are served from [_cache] when possible, but writes, transaction
  /// control, savepoints and [close] always forward to this client. It is
  /// captured by the constructor and never replaced.
  /// {@endtemplate}
  final DatabaseClient _delegate;

  /// {@template jetleaf_caching_database_client_cache_field}
  /// Store for read results, keyed by statement or document operation.
  ///
  /// Defaults to an unbounded [DefaultRepositoryCache] when the constructor is
  /// not given one. Every cached read of this decorator shares it, and
  /// [_afterWrite] clears it wholesale after a write when [_evictOnWrite] is
  /// enabled.
  /// {@endtemplate}
  final RepositoryCache _cache;

  /// {@template jetleaf_caching_database_client_evict_on_write_field}
  /// Whether a write clears the cache.
  ///
  /// When `true` (the default), [execute], [insertDocument], [updateDocuments]
  /// and [deleteDocuments] call [_afterWrite] after the delegate succeeds, so a
  /// cached read cannot survive a mutation.
  /// {@endtemplate}
  final bool _evictOnWrite;

  /// {@template jetleaf_caching_database_client_cacheable_field}
  /// Optional predicate deciding whether a [query] may be cached.
  ///
  /// It receives the SQL text and bound parameters. `null` means every
  /// [query] is cached; supply one to exclude statements that are not pure
  /// reads, such as `INSERT ... RETURNING`.
  /// {@endtemplate}
  final bool Function(String sql, List<Object?> parameters)? _cacheable;

  /// {@template jetleaf_caching_database_client_constructor}
  /// Creates the caching decorator.
  ///
  /// ### Parameters
  /// - [delegate]: the client that performs the real work.
  /// - [cache]: the store for read results. Defaults to a new unbounded
  ///   [DefaultRepositoryCache].
  /// - [evictOnWrite]: whether writes clear the cache. Defaults to `true`.
  /// - [cacheable]: optional filter deciding whether a [query] statement may
  ///   be cached by its SQL text and parameters. When omitted every [query]
  ///   result is cached.
  /// {@endtemplate}
  CachingDatabaseClient({
    required DatabaseClient delegate,
    RepositoryCache? cache,
    bool evictOnWrite = true,
    bool Function(String sql, List<Object?> parameters)? cacheable,
  })  : _delegate = delegate,
        _cache = cache ?? DefaultRepositoryCache(),
        _evictOnWrite = evictOnWrite,
        _cacheable = cacheable;

  /// {@template jetleaf_caching_database_client_get_delegate}
  /// Returns the wrapped client.
  ///
  /// Exposed so callers can reach capabilities the decorator does not cache or
  /// forward specially, or inspect the client in tests.
  ///
  /// ### Returns
  /// The same [DatabaseClient] instance passed to the constructor.
  /// {@endtemplate}
  DatabaseClient getDelegate() => _delegate;

  /// {@template jetleaf_caching_database_client_get_cache}
  /// Returns the cache backing this decorator.
  ///
  /// Use it to inspect or clear entries directly, or to share the same region
  /// with another component.
  ///
  /// ### Returns
  /// The [RepositoryCache] instance passed to the constructor, or the default
  /// one created for this decorator.
  /// {@endtemplate}
  RepositoryCache getCache() => _cache;

  /// {@template jetleaf_caching_database_client_should_evict_on_write}
  /// Returns whether writes clear the cache.
  ///
  /// Read it before relying on cached reads after a mutation, or in tests that
  /// assert the eviction behaviour.
  ///
  /// ### Returns
  /// The `evictOnWrite` value given to the constructor, `true` by default.
  /// {@endtemplate}
  bool shouldEvictOnWrite() => _evictOnWrite;

  /// {@template jetleaf_caching_database_client_after_write}
  /// Invalidates the cache after a write when [_evictOnWrite] is enabled.
  ///
  /// Called by every mutating operation once the delegate has completed
  /// successfully. It clears the whole cache instead of tracking which entries
  /// a statement touched: that is conservative, but it never leaves a stale
  /// read behind.
  /// {@endtemplate}
  void _afterWrite() {
    if (_evictOnWrite) {
      _cache.evictAll();
    }
  }

  @override
  bool supportsSql() => _delegate.supportsSql();

  @override
  bool supportsDocuments() => _delegate.supportsDocuments();

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    if (_cacheable != null && !_cacheable(sql, parameters)) {
      return _delegate.query(sql, parameters: parameters);
    }

    final key = _StatementCacheKey(sql, parameters);
    if (_cache.contains(key)) {
      return _cache.get(key) as QueryResult;
    }

    final result = await _delegate.query(sql, parameters: parameters);
    _cache.put(key, result);
    return result;
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    final affected = await _delegate.execute(sql, parameters: parameters);
    _afterWrite();
    return affected;
  }

  @override
  Future<int?> getLastInsertId() => _delegate.getLastInsertId();

  @override
  Future<int?> lastInsertId() => _delegate.lastInsertId();

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) async {
    final inserted = await _delegate.insertDocument(collection, document);
    _afterWrite();
    return inserted;
  }

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) async {
    final affected = await _delegate.updateDocuments(collection, filter, update);
    _afterWrite();
    return affected;
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) async {
    final affected = await _delegate.deleteDocuments(collection, filter);
    _afterWrite();
    return affected;
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    final key = _DocumentCacheKey('find', collection, [filter, sort, limit, skip]);
    if (_cache.contains(key)) {
      return _cache.get(key) as List<Map<String, Object?>>;
    }

    final result = await _delegate.findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);
    _cache.put(key, result);
    return result;
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) async {
    final key = _DocumentCacheKey('count', collection, [filter]);
    if (_cache.contains(key)) {
      return _cache.get(key) as int;
    }

    final result = await _delegate.countDocuments(collection, filter);
    _cache.put(key, result);
    return result;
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

/// {@template jetleaf_statement_cache_key}
/// Cache key for a SQL statement and its bound parameters.
///
/// Equality is structural over the SQL text and every parameter, in order, so
/// `id = ?` with `[1]` and `id = ?` with `[2]` are different keys.
/// {@endtemplate}
final class _StatementCacheKey with EqualsAndHashCode {
  /// {@template jetleaf_statement_cache_key_sql_field}
  /// The SQL text of the cached statement.
  ///
  /// Part of the key so two statements with the same parameters but different
  /// text never share an entry.
  /// {@endtemplate}
  final String _sql;

  /// {@template jetleaf_statement_cache_key_parameters_field}
  /// The bound parameters, in placeholder order.
  ///
  /// Compared structurally by [EqualsAndHashCode], so `[1]` and `[2]` are
  /// different keys even for identical SQL.
  /// {@endtemplate}
  final List<Object?> _parameters;

  /// {@template jetleaf_statement_cache_key_constructor}
  /// Creates a key from a statement and its bound parameters.
  ///
  /// ### Parameters
  /// - [sql]: the SQL text.
  /// - [parameters]: the bind values, kept by reference.
  /// {@endtemplate}
  const _StatementCacheKey(this._sql, this._parameters);

  @override
  List<Object?> equalizedProperties() => [_sql, _parameters];
}

/// {@template jetleaf_document_cache_key}
/// Cache key for a document operation, collection and argument tuple.
///
/// It distinguishes entries that share a collection but differ in operation or
/// arguments, so a cached `find` cannot be served for a `count`. Equality is
/// structural over all three parts.
/// {@endtemplate}
final class _DocumentCacheKey with EqualsAndHashCode {
  /// {@template jetleaf_document_cache_key_operation_field}
  /// The document operation, such as `find` or `count`.
  ///
  /// Separates operations that take the same arguments but return different
  /// shapes.
  /// {@endtemplate}
  final String _operation;

  /// {@template jetleaf_document_cache_key_collection_field}
  /// The collection the operation targets.
  ///
  /// Part of the key, so the same query against two collections is cached
  /// separately.
  /// {@endtemplate}
  final String _collection;

  /// {@template jetleaf_document_cache_key_arguments_field}
  /// The operation arguments as one list: filter, sort, limit and skip.
  ///
  /// Compared structurally, so argument order inside the tuple matters.
  /// {@endtemplate}
  final List<Object?> _arguments;

  /// {@template jetleaf_document_cache_key_constructor}
  /// Creates a key from an operation, a collection and its arguments.
  ///
  /// ### Parameters
  /// - [operation]: the document operation name.
  /// - [collection]: the target collection.
  /// - [arguments]: the argument tuple, kept by reference.
  /// {@endtemplate}
  const _DocumentCacheKey(this._operation, this._collection, this._arguments);

  @override
  List<Object?> equalizedProperties() => [_operation, _collection, _arguments];
}
