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
/// ### Limitations
/// - Each operation gets its own connection, and the transaction methods are
///   no-ops. A transaction cannot span several calls made through this client;
///   lease one connection yourself when you need that.
/// - It reports support for both SQL and document operations and forwards each
///   call to the leased connection, so the leased connection decides what
///   actually works.
///
/// ### See Also
/// - [ConnectionPool] and [PooledConnection].
/// - [RepositoryFactorySupport.getEffectiveClient], which creates it.
/// {@endtemplate}
@internal
final class PoolLeasingDatabaseClient extends DatabaseClient {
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
  Future<QueryResult> query(String sql, {
    List<Object?> parameters = const [],
  }) => _withLease((lease) => lease.query(sql, parameters: parameters));

  @override
  Future<int> execute(
    String sql, {
    List<Object?> parameters = const [],
  }) => _withLease((lease) => lease.execute(sql, parameters: parameters));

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