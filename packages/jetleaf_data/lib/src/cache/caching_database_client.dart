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
import './repository_cache.dart';
import './transactional_cache_support.dart';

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
/// invalidate the entries they can affect ([evictOnWrite]) so a stale read
/// cannot survive a mutation:
/// - a SQL write invalidates every cached statement that references a table
///   named in the write;
/// - a document write invalidates every cached operation on that collection;
/// - a statement whose tables cannot be determined invalidates everything.
///
/// ### Transactions
/// When a Jetleaf transaction is active, reads and invalidations are buffered
/// per [TransactionContext] by [TransactionalCacheSupport]. Inside the
/// transaction you see your own writes, but nothing is published to the shared
/// cache before commit; a rollback discards the buffer and leaves the shared
/// cache as it was. The client also tracks transactions it begins itself
/// through [beginTransaction], [commitTransaction] and [rollbackTransaction].
///
/// ### Scope and caveats
/// - [query] is assumed to be a read. The [SqlCapableClient] contract also
///   allows `INSERT ... RETURNING`, so a caller that uses [query] for writes
///   should pass a [cacheable] predicate that rejects them.
/// - Cached values are returned by reference. Mutating a returned
///   [QueryResult] row list or document map also mutates the cached copy.
/// - Keys are structurally compared, and the parameter, filter and sort
///   collections are frozen when the key is built. Custom objects used as
///   parameters must themselves be immutable.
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
final class CachingDatabaseClient extends DatabaseClient implements TailableQueryClient {
  /// {@template jetleaf_caching_database_client_class}
  /// Reflective [Class] handle for [CachingDatabaseClient].
  /// {@endtemplate}
  static final Class<CachingDatabaseClient> CLASS = Class<CachingDatabaseClient>(null, PackageNames.DATA);

  /// Pattern extracting table names from a SQL statement.
  ///
  /// Matches the identifier after `FROM`, `JOIN`, `INTO` and `UPDATE`, which
  /// covers reads and the common write forms. Quoted and schema-qualified
  /// names are normalized by [_normalizeTable].
  static final RegExp _tableReference = RegExp(
    r'\b(?:from|join|into|update)\s+([`"\[\]\w$.]+)',
    caseSensitive: false,
  );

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
  /// invalidations remove the affected entries after a write.
  /// {@endtemplate}
  final RepositoryCache _cache;

  /// {@template jetleaf_caching_database_client_evict_on_write_field}
  /// Whether a write invalidates cached reads.
  ///
  /// When `true` (the default), [execute], [insertDocument],
  /// [updateDocuments] and [deleteDocuments] invalidate the affected entries
  /// after the delegate succeeds, so a cached read cannot survive a mutation.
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

  /// {@template jetleaf_caching_database_client_transaction_support_field}
  /// Buffers reads and invalidations while a transaction is active.
  ///
  /// Disabled by `transactionAware: false`, in which case every operation
  /// applies immediately.
  /// {@endtemplate}
  final TransactionalCacheSupport _transactionSupport;

  /// Read-through loads currently in flight, keyed by cache key.
  ///
  /// Two concurrent reads of the same key share one delegate call; the entry
  /// is removed when the load finishes, whether it succeeded or failed.
  final Map<Object, Future<Object?>> _inflight = <Object, Future<Object?>>{};

  /// Running count of lookups served from a cache.
  int _hits = 0;

  /// Running count of lookups that had to reach the delegate.
  int _misses = 0;

  /// Running count of published entries.
  int _puts = 0;

  /// Running count of invalidated entries.
  int _evictions = 0;

  /// {@template jetleaf_caching_database_client_constructor}
  /// Creates the caching decorator.
  ///
  /// ### Parameters
  /// - [delegate]: the client that performs the real work.
  /// - [cache]: the store for read results. Defaults to a new unbounded
  ///   [DefaultRepositoryCache].
  /// - [evictOnWrite]: whether writes invalidate cached reads. Defaults to
  ///   `true`.
  /// - [cacheable]: optional filter deciding whether a [query] statement may
  ///   be cached by its SQL text and parameters. When omitted every [query]
  ///   result is cached.
  /// - [transactionAware]: whether to buffer reads and invalidations until the
  ///   active transaction commits. Defaults to `true`.
  /// {@endtemplate}
  CachingDatabaseClient({
    required DatabaseClient delegate,
    RepositoryCache? cache,
    bool evictOnWrite = true,
    bool Function(String sql, List<Object?> parameters)? cacheable,
    bool transactionAware = true,
  })  : _delegate = delegate,
        _cache = cache ?? DefaultRepositoryCache(),
        _evictOnWrite = evictOnWrite,
        _cacheable = cacheable,
        _transactionSupport = TransactionalCacheSupport(
          name: 'CachingDatabaseClient',
          enabled: transactionAware,
        );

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
  /// Returns whether writes invalidate cached reads.
  ///
  /// Read it before relying on cached reads after a mutation, or in tests that
  /// assert the invalidation behaviour.
  ///
  /// ### Returns
  /// The `evictOnWrite` value given to the constructor, `true` by default.
  /// {@endtemplate}
  bool shouldEvictOnWrite() => _evictOnWrite;

  /// {@template jetleaf_caching_database_client_is_transaction_aware}
  /// Returns whether reads and invalidations are buffered until commit.
  ///
  /// ### Returns
  /// The `transactionAware` value given to the constructor, `true` by default.
  /// {@endtemplate}
  bool isTransactionAware() => _transactionSupport.isEnabled();

  /// {@template jetleaf_caching_database_client_get_hits}
  /// Returns the number of reads served without reaching the delegate.
  /// {@endtemplate}
  int getHits() => _hits;

  /// {@template jetleaf_caching_database_client_get_misses}
  /// Returns the number of reads that had to reach the delegate.
  /// {@endtemplate}
  int getMisses() => _misses;

  /// {@template jetleaf_caching_database_client_get_puts}
  /// Returns the number of entries published to the cache.
  ///
  /// Entries buffered by a transaction are counted only when the commit
  /// publishes them.
  /// {@endtemplate}
  int getPuts() => _puts;

  /// {@template jetleaf_caching_database_client_get_evictions}
  /// Returns the number of entries invalidated by writes.
  /// {@endtemplate}
  int getEvictions() => _evictions;

  /// {@template jetleaf_caching_database_client_get_hit_rate}
  /// Returns the read hit ratio, `0.0` when no read happened yet.
  /// {@endtemplate}
  double getHitRate() {
    final requests = _hits + _misses;
    return requests == 0 ? 0.0 : _hits / requests;
  }

  /// {@template jetleaf_caching_database_client_reset_statistics}
  /// Resets the read counters without touching cached entries.
  /// {@endtemplate}
  void resetStatistics() {
    _hits = 0;
    _misses = 0;
    _puts = 0;
    _evictions = 0;
  }

  /// Looks [key] up in the transaction buffer first, then in the shared cache.
  _CacheLookup _read(Object key) {
    final state = _transactionSupport.currentState;
    if (state != null) {
      final pending = state.resolve(key);
      if (pending.isHit()) {
        _hits++;
        return _CacheLookup.hit(pending.getValue());
      }
      if (pending.isMiss()) {
        _misses++;
        return const _CacheLookup.miss();
      }
    }

    if (_cache.contains(key)) {
      _hits++;
      return _CacheLookup.hit(_cache.get(key));
    }

    _misses++;
    return const _CacheLookup.miss();
  }

  /// Publishes [value] under [key], buffering it when a transaction is active.
  void _publish(Object key, Object? value) {
    final state = _transactionSupport.currentState;
    if (state != null) {
      state.put(key, value, () {
        _cache.put(key, value);
        _puts++;
      });
      return;
    }

    if (_transactionSupport.shouldBypassPublishing()) {
      return;
    }

    _cache.put(key, value);
    _puts++;
  }

  /// Runs [loader] once per in-flight [key] and publishes its result.
  Future<Object?> _load(Object key, Future<Object?> Function() loader) {
    final existing = _inflight[key];
    if (existing != null) {
      return existing;
    }

    late final Future<Object?> future;
    future = () async {
      try {
        final value = await loader();
        _publish(key, value);
        return value;
      } finally {
        if (identical(_inflight[key], future)) {
          _inflight.remove(key);
        }
      }
    }();

    _inflight[key] = future;
    return future;
  }

  /// Invalidates cached entries accepted by [matches].
  ///
  /// Inside a transaction the invalidation is buffered so a rollback keeps the
  /// shared entries; otherwise it runs immediately.
  void _invalidateWhere(bool Function(Object key) matches) {
    if (!_evictOnWrite) {
      return;
    }

    final state = _transactionSupport.currentState;
    if (state != null) {
      state.evict(matches, () => _evictMatching(matches));
      return;
    }

    _evictMatching(matches);
  }

  /// Removes every shared entry accepted by [matches] and counts it.
  void _evictMatching(bool Function(Object key) matches) {
    var removed = 0;
    for (final key in _cache.getKeys()) {
      if (matches(key)) {
        _cache.evict(key);
        removed++;
      }
    }
    _evictions += removed;
  }

  /// Extracts the lower-case table names referenced by [sql].
  ///
  /// Schema qualifiers are dropped and quotes removed, so `"app"."users"` and
  /// `users` compare equal. DDL returns an empty set on purpose: it is treated
  /// as affecting everything.
  Set<String> _tablesFor(String sql) {
    final trimmed = sql.trimLeft().toUpperCase();
    if (trimmed.startsWith('CREATE') ||
        trimmed.startsWith('DROP') ||
        trimmed.startsWith('ALTER') ||
        trimmed.startsWith('TRUNCATE')) {
      return const <String>{};
    }

    return Set<String>.unmodifiable({
      for (final match in _tableReference.allMatches(sql))
        if (match.group(1) != null) _normalizeTable(match.group(1)!),
    });
  }

  /// Normalizes a table reference to a bare lower-case name.
  String _normalizeTable(String raw) {
    var name = raw.replaceAll(RegExp(r'[`"\[\]]'), '');
    final dot = name.lastIndexOf('.');
    if (dot != -1) {
      name = name.substring(dot + 1);
    }
    return name.toLowerCase();
  }

  /// Invalidates cached statements affected by a write to [sql]'s tables.
  void _invalidateForSql(String sql) {
    final tables = _tablesFor(sql);
    if (tables.isEmpty) {
      _invalidateWhere((_) => true);
      return;
    }

    _invalidateWhere(
      (key) => key is _StatementCacheKey && key.isAffectedBy(tables),
    );
  }

  /// Invalidates cached operations on [collection].
  void _invalidateCollection(String collection) {
    _invalidateWhere(
      (key) => key is _DocumentCacheKey && key.getCollection() == collection,
    );
  }

  /// Freezes one value used inside a cache key.
  ///
  /// Lists, maps, sets and other iterables are copied into unmodifiable
  /// collections recursively so a later mutation by the caller cannot change a
  /// key that is already stored in a hash map. Other objects are returned as
  /// they are and must be immutable themselves.
  Object? _freeze(Object? value) {
    if (value is Map) {
      return Map<Object?, Object?>.unmodifiable({
        for (final entry in value.entries) _freeze(entry.key): _freeze(entry.value),
      });
    }
    if (value is Set) {
      return Set<Object?>.unmodifiable(value.map(_freeze));
    }
    if (value is Iterable) {
      return List<Object?>.unmodifiable(value.map(_freeze));
    }
    return value;
  }

  /// Freezes a parameter list for use inside a cache key.
  List<Object?> _freezeAll(Iterable<Object?> values) =>
      List<Object?>.unmodifiable(values.map(_freeze));

  /// Serves a read from the cache, or loads it with [loader] and publishes it.
  ///
  /// The optional [_cacheable] predicate is applied first: a rejected statement
  /// goes straight to [loader]. Otherwise [sql] and [parameters] form the key,
  /// and [_load] coalesces concurrent loads of the same key. Passing the loader
  /// keeps the cached path identical for [query] and [queryWithOptions], which
  /// differ only in how the delegate executes the statement.
  Future<QueryResult> _readThrough(
    String sql,
    List<Object?> parameters,
    Future<QueryResult> Function() loader,
  ) async {
    if (_cacheable != null && !_cacheable(sql, parameters)) {
      return loader();
    }

    final key = _StatementCacheKey(sql, _freezeAll(parameters), _tablesFor(sql));
    final cached = _read(key);
    if (cached.isHit()) {
      return cached.getValue() as QueryResult;
    }

    return await _load(key, loader) as QueryResult;
  }

  @override
  bool supportsSql() => _delegate.supportsSql();

  @override
  bool supportsDocuments() => _delegate.supportsDocuments();

  @override
  bool supportsStreaming() => _delegate.supportsStreaming();

  @override
  bool supportsDocumentStreaming() => _delegate.supportsDocumentStreaming();

  @override
  bool hasTransactionSupport() => _delegate.hasTransactionSupport();

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) =>
    _readThrough(sql, parameters, () => _delegate.query(sql, parameters: parameters));

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    final affected = await _delegate.execute(sql, parameters: parameters);
    _invalidateForSql(sql);
    return affected;
  }

  @override
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) {
    // A row cap changes the result, so a capped statement must not share the
    // entry of an uncapped one; bypass the cache for it.
    if (options.hasMaxRows()) {
      return _delegate.queryWithOptions(sql, parameters: parameters, options: options);
    }
    return _readThrough(
      sql,
      parameters,
      () => _delegate.queryWithOptions(sql, parameters: parameters, options: options),
    );
  }

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) {
    // A cursor is consumed once and may pin an open result set, so it is never
    // served from the read cache; the delegate owns its lifetime.
    return _delegate.openCursor(
      sql,
      parameters: parameters,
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
  }) {
    // Same reasoning as openCursor: the documents are streamed once, so the
    // caching layer only forwards and leaves invalidation to the delegate.
    return _delegate.openDocumentCursor(
      collection,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
    );
  }

  @override
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) async {
    final affected = await _delegate.executeWithOptions(sql, parameters: parameters, options: options);
    _invalidateForSql(sql);
    return affected;
  }

  @override
  Future<int?> getLastInsertId() => _delegate.getLastInsertId();

  @override
  Future<int?> lastInsertId() => _delegate.lastInsertId();

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) async {
    final inserted = await _delegate.insertDocument(collection, document);
    _invalidateCollection(collection);
    return inserted;
  }

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) async {
    final affected = await _delegate.updateDocuments(collection, filter, update);
    _invalidateCollection(collection);
    return affected;
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) async {
    final affected = await _delegate.deleteDocuments(collection, filter);
    _invalidateCollection(collection);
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
    final key = _DocumentCacheKey('find', collection, _freezeAll([filter, sort, limit, skip]));
    final cached = _read(key);
    if (cached.isHit()) {
      return cached.getValue() as List<Map<String, Object?>>;
    }

    return await _load(
      key,
      () => _delegate.findDocuments(collection, filter, sort: sort, limit: limit, skip: skip),
    ) as List<Map<String, Object?>>;
  }

  @override
  Future<List<Map<String, Object?>>> findDocumentsWithOptions(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
    StatementOptions options = StatementOptions.defaults,
  }) {
    if (options.hasHints()) {
      // A hint can change the plan, the time budget or the result, so a cached
      // entry keyed without it would be wrong. Forward instead of caching.
      return _delegate.findDocumentsWithOptions(
        collection,
        filter,
        sort: sort,
        limit: limit,
        skip: skip,
        options: options,
      );
    }
    return findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);
  }

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) {
    final delegate = _delegate;
    if (delegate is! TailableQueryClient) {
      throw UnsupportedOperationException(
        '${delegate.runtimeType} does not support tailable cursors.',
      );
    }
    return (delegate as TailableQueryClient).tailDocuments(
      collection,
      filter,
      awaitData: awaitData,
      maxAwaitTimeMS: maxAwaitTimeMS,
    );
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) async {
    final key = _DocumentCacheKey('count', collection, _freezeAll([filter]));
    final cached = _read(key);
    if (cached.isHit()) {
      return cached.getValue() as int;
    }

    return await _load(key, () => _delegate.countDocuments(collection, filter)) as int;
  }

  @override
  Future<bool> isValid([String validationQuery = 'SELECT 1']) => _delegate.isValid(validationQuery);

  @override
  Future<void> beginTransaction() async {
    await _delegate.beginTransaction();
    _transactionSupport.beginLocal();
  }

  @override
  Future<void> commitTransaction() async {
    await _delegate.commitTransaction();
    _transactionSupport.commitLocal();
  }

  @override
  Future<void> rollbackTransaction() async {
    await _delegate.rollbackTransaction();
    _transactionSupport.rollbackLocal();
  }

  @override
  Future<void> setReadOnly(bool readOnly) => _delegate.setReadOnly(readOnly);

  @override
  bool supportsIsolationLevels() => _delegate.supportsIsolationLevels();

  @override
  Future<void> setIsolationLevel(Isolation isolation) => _delegate.setIsolationLevel(isolation);

  @override
  bool supportsSavepoints() => _delegate.supportsSavepoints();

  @override
  Future<void> createSavepoint(String name) async {
    await _delegate.createSavepoint(name);
    _transactionSupport.markSavepoint(name);
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    await _delegate.rollbackToSavepoint(name);
    _transactionSupport.rollbackToSavepoint(name);
  }

  @override
  Future<void> releaseSavepoint(String name) async {
    await _delegate.releaseSavepoint(name);
    _transactionSupport.releaseSavepoint(name);
  }

  @override
  Future<void> resetTransactionState() => _delegate.resetTransactionState();

  @override
  Future<void> close() async {
    _transactionSupport.rollbackLocal();
    await _delegate.close();
  }
}

/// {@template jetleaf_cache_lookup}
/// Outcome of looking a key up in the caching client.
///
/// Either the key was served from a cache (a hit, possibly with a `null`
/// value) or it was not available and the caller must load it.
///
/// ### See Also
/// - [CachingDatabaseClient]
/// {@endtemplate}
final class _CacheLookup {
  /// Whether the lookup found an entry.
  final bool _hit;

  /// The cached value for a hit.
  final Object? _value;

  const _CacheLookup._(this._hit, this._value);

  /// Creates a hit carrying [value].
  const _CacheLookup.hit(Object? value) : this._(true, value);

  /// Creates a miss.
  const _CacheLookup.miss() : this._(false, null);

  /// Returns whether an entry was found.
  bool isHit() => _hit;

  /// Returns the cached value, or `null` on a miss.
  Object? getValue() => _value;
}

/// {@template jetleaf_statement_cache_key}
/// Cache key for a SQL statement, its bound parameters and its tables.
///
/// Equality is structural over the SQL text, every parameter in order and the
/// referenced table set, so `id = ?` with `[1]` and `id = ?` with `[2]` are
/// different keys. The table set lets a write invalidate exactly the cached
/// statements it can affect.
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
  /// The frozen bound parameters, in placeholder order.
  ///
  /// Compared structurally by [EqualsAndHashCode], so `[1]` and `[2]` are
  /// different keys even for identical SQL.
  /// {@endtemplate}
  final List<Object?> _parameters;

  /// {@template jetleaf_statement_cache_key_tables_field}
  /// Lower-case table names referenced by the statement.
  ///
  /// Empty when the statement references no table or could not be parsed; an
  /// empty set is treated as affected by every write.
  /// {@endtemplate}
  final Set<String> _tables;

  /// {@template jetleaf_statement_cache_key_constructor}
  /// Creates a key from a statement, its bound parameters and tables.
  ///
  /// ### Parameters
  /// - [sql]: the SQL text.
  /// - [parameters]: the frozen bind values.
  /// - [tables]: the referenced table names.
  /// {@endtemplate}
  const _StatementCacheKey(this._sql, this._parameters, this._tables);

  /// {@template jetleaf_statement_cache_key_is_affected_by}
  /// Returns whether a write to [written] tables can change this statement's
  /// result.
  ///
  /// A statement with no known tables is conservatively considered affected.
  /// {@endtemplate}
  bool isAffectedBy(Set<String> written) =>
      _tables.isEmpty || _tables.any(written.contains);

  @override
  List<Object?> equalizedProperties() => [_sql, _parameters, _tables];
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
  /// separately, and a write can invalidate one collection without touching
  /// another.
  /// {@endtemplate}
  final String _collection;

  /// {@template jetleaf_document_cache_key_arguments_field}
  /// The operation arguments as one frozen list: filter, sort, limit and skip.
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
  /// - [arguments]: the frozen argument tuple.
  /// {@endtemplate}
  const _DocumentCacheKey(this._operation, this._collection, this._arguments);

  /// {@template jetleaf_document_cache_key_get_collection}
  /// Returns the target collection.
  /// {@endtemplate}
  String getCollection() => _collection;

  @override
  List<Object?> equalizedProperties() => [_operation, _collection, _arguments];
}
