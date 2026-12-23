part of "repository_factory_support.dart";

/// {@template jetleaf_pool_leasing_client}
/// A [DatabaseClient] facade that leases one connection per operation from a
/// [ConnectionPool].
///
/// It is used when repositories are configured with a pool rather than a fixed
/// client. Every call acquires a [PooledConnection], runs the operation and
/// closes (returns) the lease in a `finally`, so a failure never keeps a
/// connection checked out.
///
/// ### Contract and invariants
/// - Every operation runs on exactly one leased connection.
/// - The lease is always returned, whether the operation succeeds or throws.
/// - The facade owns no connection itself; the pool does.
/// - Errors from the leased connection propagate unchanged.
///
/// ### Streaming
/// [openCursor] and [openDocumentCursor] lease one connection and keep it until
/// the returned cursor is closed, cancelled or exhausted, so a stream never
/// loses the connection underneath it. Inside a transaction they reuse the
/// transaction's lease instead of taking another one.
///
/// [tailDocuments] is forwarded to a leased connection that implements
/// [TailableQueryClient] and holds the lease until the stream is cancelled or
/// completes; a lease without that capability is reported with
/// [UnsupportedOperationException].
///
/// ### Limitations
/// - Outside a transaction each operation gets its own connection. A
///   transaction pins one lease across its calls, but a caller that needs
///   several independent operations to share a connection still has to lease it
///   from the pool directly.
/// - It reports support for both SQL and document operations and forwards each
///   call to the leased connection, so the leased connection decides what
///   actually works. The streaming probes can only inspect a lease that is
///   already active; with none they answer optimistically.
/// - The cursor wrapper owns the lease, so closing the cursor is required to
///   return it when rows are pulled one at a time; [PooledConnection] is not
///   returned by garbage collection.
///
/// ### See Also
/// - [ConnectionPool] and [PooledConnection].
/// - [RepositoryFactorySupport.getEffectiveClient], which creates it.
/// {@endtemplate}
final class PoolLeasingDatabaseClient extends DatabaseClient implements TailableQueryClient {
  /// {@template jetleaf_pool_leasing_client_pool}
  /// The pool connections are leased from.
  ///
  /// A [ConnectionPool] owns the physical connections: it creates them lazily,
  /// bounds how many exist, queues waiters and hands out leases. This facade
  /// only borrows one lease per operation and returns it; the pool is shared by
  /// every facade instance and is never closed by this class.
  /// {@endtemplate}
  final ConnectionFactory _pool;

  /// {@template jetleaf_pool_leasing_client_transaction_lease}
  /// The lease held for the duration of an explicit transaction, or `null`.
  ///
  /// While set, every operation reuses this connection and its `close` is
  /// deferred to commit/rollback, so the transaction sees one physical
  /// connection. [beginTransaction] acquires it, and [commitTransaction],
  /// [rollbackTransaction] and [resetTransactionState] release it in a
  /// `finally`.
  /// {@endtemplate}
  PooledConnection? _transactionLease;

  /// {@template jetleaf_pool_leasing_client_constructor}
  /// Creates a leasing client over [pool].
  ///
  /// ### Parameters
  /// - [pool]: the pool to lease from. It must already be configured.
  /// {@endtemplate}
  PoolLeasingDatabaseClient(this._pool);

  /// {@template jetleaf_pool_leasing_client_with_lease}
  /// Runs [body] with one leased connection from [_pool].
  ///
  /// ### Parameters
  /// - [body]: the operation to run. It receives the leased connection and
  ///   must not keep it beyond the returned future.
  ///
  /// ### Returns
  /// Whatever [body] returns.
  ///
  /// ### Behavior
  /// Acquires a connection, awaits [body], and closes the lease in a
  /// `finally`, returning it to the pool even when [body] throws. The result
  /// or error is propagated unchanged.
  /// {@endtemplate}
  Future<T> _withLease<T>(Future<T> Function(PooledConnection lease) body) async {
    final active = _transactionLease;
    if (active != null) {
      return body(active);
    }

    final lease = await _pool.getConnection();
    try {
      return await body(lease);
    } finally {
      await lease.close();
    }
  }

  @override
  bool supportsDocuments() => true;

  @override
  bool supportsSql() => true;

  @override
  bool hasTransactionSupport() => _transactionLease?.hasTransactionSupport() ?? true;

  @override
  bool supportsStreaming() => _transactionLease?.supportsStreaming() ?? true;

  @override
  bool supportsDocumentStreaming() => _transactionLease?.supportsDocumentStreaming() ?? true;

  @override
  Future<QueryResult> query(String sql, {
    List<Object?> parameters = const [],
  }) => _withLease((lease) => lease.query(sql, parameters: parameters));

  @override
  Future<int> execute(
    String sql, {
    List<Object?> parameters = const [],
  }) => _withLease((lease) => lease.execute(sql, parameters: parameters));

  @override
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) => _withLease(
    (lease) => lease.queryWithOptions(sql, parameters: parameters, options: options),
  );

  @override
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) => _withLease(
    (lease) => lease.executeWithOptions(sql, parameters: parameters, options: options),
  );

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    final active = _transactionLease;
    if (active != null) {
      return active.openCursor(
        sql,
        parameters: parameters,
        requireStreaming: requireStreaming,
      );
    }

    final lease = await _pool.getConnection();
    try {
      final cursor = await lease.openCursor(
        sql,
        parameters: parameters,
        requireStreaming: requireStreaming,
      );
      return _LeasedCursor(cursor, lease);
    } on Object {
      await lease.close();
      rethrow;
    }
  }

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    final active = _transactionLease;
    if (active != null) {
      return active.openDocumentCursor(
        collection,
        filter,
        sort: sort,
        limit: limit,
        skip: skip,
      );
    }

    final lease = await _pool.getConnection();
    try {
      final cursor = await lease.openDocumentCursor(
        collection,
        filter,
        sort: sort,
        limit: limit,
        skip: skip,
      );
      return _LeasedCursor(cursor, lease);
    } on Object {
      await lease.close();
      rethrow;
    }
  }

  @override
  Future<List<Map<String, Object?>>> findDocumentsWithOptions(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
    StatementOptions options = StatementOptions.defaults,
  }) => _withLease(
    (lease) => lease.findDocumentsWithOptions(
      collection,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
      options: options,
    ),
  );

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) async* {
    final active = _transactionLease;
    if (active != null) {
      yield* active.tailDocuments(
        collection,
        filter,
        awaitData: awaitData,
        maxAwaitTimeMS: maxAwaitTimeMS,
      );
      return;
    }

    final lease = await _pool.getConnection();
    try {
      yield* lease.tailDocuments(
        collection,
        filter,
        awaitData: awaitData,
        maxAwaitTimeMS: maxAwaitTimeMS,
      );
    } finally {
      await lease.close();
    }
  }

  @override
  Future<void> beginTransaction() async {
    if (_transactionLease != null) {
      throw IllegalStateException('A transaction is already active on this client');
    }
    final lease = await _pool.getConnection();
    try {
      await lease.beginTransaction();
      _transactionLease = lease;
    } on Object {
      await lease.close();
      rethrow;
    }
  }

  @override
  Future<void> commitTransaction() async {
    final lease = _transactionLease;
    if (lease == null) return;
    try {
      await lease.commitTransaction();
    } finally {
      _transactionLease = null;
      await lease.close();
    }
  }

  @override
  Future<void> rollbackTransaction() async {
    final lease = _transactionLease;
    if (lease == null) return;
    try {
      await lease.rollbackTransaction();
    } finally {
      _transactionLease = null;
      await lease.close();
    }
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    await _transactionLease?.setReadOnly(readOnly);
  }

  @override
  Future<void> resetTransactionState() async {
    final lease = _transactionLease;
    if (lease == null) return;
    try {
      await lease.resetTransactionState();
    } finally {
      _transactionLease = null;
      await lease.close();
    }
  }

  @override
  Future<Map<String, Object?>> insertDocument(
    String collection,
    Map<String, Object?> document,
  ) => _withLease((lease) => lease.insertDocument(collection, document));

  @override
  Future<int> updateDocuments(
    String collection,
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) => _withLease((lease) => lease.updateDocuments(collection, filter, update));

  @override
  Future<int> deleteDocuments(
    String collection,
    Map<String, Object?> filter,
  ) => _withLease((lease) => lease.deleteDocuments(collection, filter));

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) => _withLease((lease) => lease.findDocuments(
    collection,
    filter,
    sort: sort,
    limit: limit,
    skip: skip,
  ));

  @override
  Future<int> countDocuments(
    String collection,
    Map<String, Object?> filter,
  ) => _withLease((lease) => lease.countDocuments(collection, filter));

  @override
  Future<int?> lastInsertId() => _withLease((lease) => lease.lastInsertId());
}

/// {@template jetleaf_leased_cursor}
/// A [QueryCursor] that owns a [PooledConnection] lease for its lifetime.
///
/// [PoolLeasingDatabaseClient] opens a cursor on a freshly leased connection
/// and wraps it in this class, so the connection stays checked out while rows
/// are still being pulled and is returned to the pool exactly when the cursor
/// finishes. Without the wrapper the facade would return the lease as soon as
/// [PoolLeasingDatabaseClient.openCursor] completed, while the cursor still
/// needed the connection.
///
/// ### Contract and invariants
/// - [close] is idempotent and always closes the lease, even when closing the
///   wrapped cursor throws.
/// - [rows] closes both the cursor and the lease when the stream completes,
///   errors or is cancelled, matching the [RowCursor] stream contract.
/// - [nextRow] closes them once the wrapped cursor is exhausted, so a caller
///   that drains the cursor without closing it does not strand the lease.
/// - A cursor opened inside a transaction is not wrapped: it reuses the
///   transaction's lease, which the transaction returns itself.
///
/// ### See Also
/// - [PoolLeasingDatabaseClient]
/// - [QueryCursor]
/// {@endtemplate}
final class _LeasedCursor implements QueryCursor {
  /// The cursor opened on the leased connection.
  final QueryCursor _cursor;

  /// The lease that must be returned when the cursor is done.
  final PooledConnection _lease;

  /// Whether [close] already ran, so a second call is a no-op.
  bool _closed = false;

  /// Creates a cursor bound to [lease].
  _LeasedCursor(this._cursor, this._lease);

  @override
  Future<Map<String, Object?>?> nextRow() async {
    final row = await _cursor.nextRow();
    if (row == null) {
      await close();
    }
    return row;
  }

  @override
  Stream<Map<String, Object?>> rows() async* {
    try {
      yield* _cursor.rows();
    } finally {
      await close();
    }
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    try {
      await _cursor.close();
    } finally {
      await _lease.close();
    }
  }
}