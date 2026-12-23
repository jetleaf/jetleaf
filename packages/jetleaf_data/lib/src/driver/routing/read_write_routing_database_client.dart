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

import '../../annotation/transactional.dart';
import '../client/database_client.dart';
import '../client/query_result.dart';
import '../execution/row_cursor.dart';
import '../execution/statement_options.dart';
import '../execution/tailable_query_client.dart';
import './statement_classifier.dart';

/// {@template jetleaf_replica_selection}
/// Strategy for choosing one read replica from several.
///
/// ### Values
/// - [roundRobin]: rotate through replicas so load is spread evenly.
/// - [first]: always use the first replica, useful when only one replica
///   exists or when determinism matters in tests.
///
/// ### See Also
/// - [ReadWriteRoutingDatabaseClient]
/// {@endtemplate}
enum ReplicaSelection {
  /// {@template jetleaf_replica_selection_round_robin}
  /// Rotate through the replica list.
  ///
  /// [nextIndex] maps the call sequence modulo the replica count, spreading
  /// reads evenly across all replicas.
  /// {@endtemplate}
  roundRobin,

  /// {@template jetleaf_replica_selection_first}
  /// Always pick the first replica.
  ///
  /// [nextIndex] always returns `0`; useful with a single replica or when a
  /// test needs deterministic routing.
  /// {@endtemplate}
  first;

  /// {@template jetleaf_replica_selection_next_index}
  /// Returns the replica index for [sequence] out of [replicaCount].
  ///
  /// [sequence] is a monotonically increasing counter owned by the caller;
  /// for [roundRobin] the index is `sequence % replicaCount`, for [first] it is
  /// always `0`.
  ///
  /// ### Parameters
  /// - [sequence]: the call sequence number.
  /// - [replicaCount]: number of available replicas.
  ///
  /// ### Returns
  /// A valid index in `[0, replicaCount)`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [replicaCount] is not positive.
  /// {@endtemplate}
  int nextIndex(int sequence, int replicaCount) {
    if (replicaCount <= 0) {
      throw IllegalArgumentException('replicaCount must be positive, got $replicaCount');
    }

    switch (this) {
      case ReplicaSelection.first:
        return 0;
      case ReplicaSelection.roundRobin:
        return sequence % replicaCount;
    }
  }
}

/// {@template jetleaf_read_write_routing_database_client}
/// [DatabaseClient] decorator that sends reads to replicas and writes to the
/// primary.
///
/// Each statement is classified by a [StatementClassifier] and dispatched
/// accordingly:
/// - [query] and [execute] use the classifier on their SQL text.
/// - [findDocuments] and [countDocuments] go to a replica.
/// - [insertDocument], [updateDocuments] and [deleteDocuments] go to the
///   primary.
/// - Everything with connection state ([beginTransaction], savepoints,
///   [getLastInsertId]) goes to the primary, since a replica is read-only and
///   generated keys are connection-scoped.
///
/// ### Replica selection
/// When more than one replica is configured, [ReplicaSelection] picks one:
/// round-robin spreads load, first is deterministic. With no replicas, reads
/// fall back to the primary.
///
/// ### Consistency
/// Replicas may lag, so a read issued right after an auto-committed write can
/// return stale data. Inside an explicit transaction every statement is
/// routed to the primary, so the connection reads its own uncommitted writes
/// and shares the transaction's snapshot. Outside a transaction, callers that
/// need read-your-writes should send the read through [getWriteClient].
///
/// ### Example
/// ```dart
/// final client = ReadWriteRoutingDatabaseClient(
///   writeClient: primary,
///   readClients: [replicaA, replicaB],
/// );
/// await client.query('SELECT * FROM users'); // replica, round-robin
/// await client.execute('DELETE FROM users'); // primary
/// ```
///
/// ### See Also
/// - [DatabaseClient]
/// - [StatementClassifier]
/// - [ReplicaSelection]
/// {@endtemplate}
final class ReadWriteRoutingDatabaseClient extends DatabaseClient implements TailableQueryClient {
  /// {@template jetleaf_read_write_routing_database_client_class}
  /// Reflective [Class] handle for [ReadWriteRoutingDatabaseClient].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the decorator to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<ReadWriteRoutingDatabaseClient> CLASS = Class<ReadWriteRoutingDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_read_write_routing_database_client_write_client}
  /// The primary client that receives every write and all stateful calls.
  ///
  /// Supplied to the constructor, returned by [getWriteClient], and also used
  /// for reads when no replica is configured.
  /// {@endtemplate}
  final DatabaseClient _writeClient;

  /// {@template jetleaf_read_write_routing_database_client_read_clients}
  /// The read replicas, in selection order.
  ///
  /// The constructor copies the given list into an unmodifiable list; it may
  /// be empty, in which case [_readClient] falls back to [_writeClient].
  /// Returned by [getReadClients].
  /// {@endtemplate}
  final List<DatabaseClient> _readClients;

  /// {@template jetleaf_read_write_routing_database_client_classifier}
  /// Decides whether a SQL statement is a read or a write.
  ///
  /// Used by [_clientFor] and exposed through [decide] and [getClassifier].
  /// Defaults to [DefaultStatementClassifier].
  /// {@endtemplate}
  final StatementClassifier _classifier;

  /// {@template jetleaf_read_write_routing_database_client_replica_selection}
  /// Strategy used to pick a replica when more than one is configured.
  ///
  /// Consumed by [_readClient] and exposed through [getReplicaSelection].
  /// Defaults to [ReplicaSelection.roundRobin].
  /// {@endtemplate}
  final ReplicaSelection _replicaSelection;

  /// {@template jetleaf_read_write_routing_database_client_read_sequence}
  /// Monotonic counter of read dispatches.
  ///
  /// Incremented on every call to [_readClient] and fed to
  /// [ReplicaSelection.nextIndex], so a round-robin selection advances one
  /// replica per read. It is mutable state of this decorator only.
  /// {@endtemplate}
  int _readSequence = 0;

  /// {@template jetleaf_read_write_routing_database_client_in_transaction}
  /// Whether a transaction is active on the primary connection.
  ///
  /// Set by [beginTransaction] and cleared by [commitTransaction] and
  /// [rollbackTransaction]. While it is `true`, every read is routed to the
  /// primary so the connection observes its own uncommitted writes and shares
  /// the transaction's snapshot.
  /// {@endtemplate}
  bool _inTransaction = false;

  /// {@template jetleaf_read_write_routing_database_client_constructor}
  /// Creates the routing decorator.
  ///
  /// ### Parameters
  /// - [writeClient]: the primary, used for every mutation.
  /// - [readClients]: read replicas. Defaults to an empty list, meaning reads
  ///   go to [writeClient].
  /// - [classifier]: decides read vs write for SQL. Defaults to
  ///   [DefaultStatementClassifier].
  /// - [replicaSelection]: how a replica is chosen. Defaults to
  ///   [ReplicaSelection.roundRobin].
  /// {@endtemplate}
  ReadWriteRoutingDatabaseClient({
    required DatabaseClient writeClient,
    List<DatabaseClient> readClients = const [],
    StatementClassifier classifier = const DefaultStatementClassifier(),
    ReplicaSelection replicaSelection = ReplicaSelection.roundRobin,
  })  : _writeClient = writeClient,
        _readClients = List<DatabaseClient>.unmodifiable(readClients),
        _classifier = classifier,
        _replicaSelection = replicaSelection;

  /// {@template jetleaf_read_write_routing_database_client_get_write_client}
  /// Returns the primary client.
  ///
  /// ### Returns
  /// The client supplied as `writeClient` at construction; it also serves reads
  /// when no replica is configured.
  /// {@endtemplate}
  DatabaseClient getWriteClient() => _writeClient;

  /// {@template jetleaf_read_write_routing_database_client_get_read_clients}
  /// Returns the configured replicas.
  ///
  /// ### Returns
  /// The unmodifiable list supplied at construction; empty when reads go to
  /// the primary.
  /// {@endtemplate}
  List<DatabaseClient> getReadClients() => _readClients;

  /// {@template jetleaf_read_write_routing_database_client_get_classifier}
  /// Returns the SQL classifier.
  ///
  /// ### Returns
  /// The [StatementClassifier] supplied at construction;
  /// [DefaultStatementClassifier] unless one was injected.
  /// {@endtemplate}
  StatementClassifier getClassifier() => _classifier;

  /// {@template jetleaf_read_write_routing_database_client_get_replica_selection}
  /// Returns the replica selection strategy.
  ///
  /// ### Returns
  /// The [ReplicaSelection] supplied at construction;
  /// [ReplicaSelection.roundRobin] unless one was injected.
  /// {@endtemplate}
  ReplicaSelection getReplicaSelection() => _replicaSelection;

  /// {@template jetleaf_read_write_routing_database_client_decide}
  /// Classifies [sql] and returns the routing decision.
  ///
  /// ### Parameters
  /// - [sql]: the statement text to classify.
  ///
  /// ### Returns
  /// The [RoutingDecision] produced by [getClassifier], without dispatching
  /// anything. Use it to inspect or log routing before running a statement.
  /// {@endtemplate}
  RoutingDecision decide(String sql) => _classifier.classify(sql);

  /// {@template jetleaf_read_write_routing_database_client_read_client}
  /// Picks the client that serves the next read.
  ///
  /// Returns [_writeClient] when a transaction is active or when no replica is
  /// configured, preserving transactional visibility. Otherwise asks
  /// [_replicaSelection] for an index using [_readSequence] and advances the
  /// sequence, so consecutive reads rotate under
  /// [ReplicaSelection.roundRobin].
  ///
  /// ### Returns
  /// A replica, or the primary when there are none or a transaction is open.
  /// {@endtemplate}
  DatabaseClient _readClient() {
    if (_inTransaction || _readClients.isEmpty) {
      return _writeClient;
    }

    final index = _replicaSelection.nextIndex(_readSequence++, _readClients.length);
    return _readClients[index];
  }

  /// {@template jetleaf_read_write_routing_database_client_probe_read_client}
  /// Returns the client that would serve a read, without consuming a turn.
  ///
  /// Capability probes must not disturb routing, so unlike [_readClient] this
  /// does not advance [_readSequence]: it returns [_writeClient] inside a
  /// transaction or without replicas, and the first replica otherwise. The
  /// probes then describe the same client a read would usually reach while
  /// staying side-effect free.
  /// {@endtemplate}
  DatabaseClient _probeReadClient() {
    if (_inTransaction || _readClients.isEmpty) {
      return _writeClient;
    }

    return _readClients.first;
  }

  /// {@template jetleaf_read_write_routing_database_client_client_for}
  /// Returns the client that should run [sql].
  ///
  /// Classifies [sql] with [_classifier]: a read decision goes through
  /// [_readClient], anything else to [_writeClient]. This is the dispatch used
  /// by [query] and [execute].
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  ///
  /// ### Returns
  /// A replica for reads when one exists, the primary otherwise.
  /// {@endtemplate}
  DatabaseClient _clientFor(String sql) => _classifier.classify(sql).isRead() ? _readClient() : _writeClient;

  @override
  bool supportsSql() => _writeClient.supportsSql() || _readClients.any((client) => client.supportsSql());

  @override
  bool supportsDocuments() => _writeClient.supportsDocuments() || _readClients.any((client) => client.supportsDocuments());

  @override
  bool hasTransactionSupport() => _writeClient.hasTransactionSupport();

  @override
  bool supportsStreaming() => _probeReadClient().supportsStreaming();

  @override
  bool supportsDocumentStreaming() => _probeReadClient().supportsDocumentStreaming();

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) =>
    _clientFor(sql).query(sql, parameters: parameters);

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) =>
    _clientFor(sql).execute(sql, parameters: parameters);

  @override
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) => _clientFor(sql).queryWithOptions(sql, parameters: parameters, options: options);

  @override
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) => _clientFor(sql).executeWithOptions(sql, parameters: parameters, options: options);

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) => _clientFor(sql).openCursor(
    sql,
    parameters: parameters,
    requireStreaming: requireStreaming,
  );

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) => _readClient().openDocumentCursor(
    collection,
    filter,
    sort: sort,
    limit: limit,
    skip: skip,
  );

  @override
  Future<List<Map<String, Object?>>> findDocumentsWithOptions(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
    StatementOptions options = StatementOptions.defaults,
  }) => _readClient().findDocumentsWithOptions(
    collection,
    filter,
    sort: sort,
    limit: limit,
    skip: skip,
    options: options,
  );

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) {
    final client = _readClient();
    if (client is! TailableQueryClient) {
      throw UnsupportedOperationException(
        '${client.runtimeType} does not support tailable cursors.',
      );
    }
    return (client as TailableQueryClient).tailDocuments(
      collection,
      filter,
      awaitData: awaitData,
      maxAwaitTimeMS: maxAwaitTimeMS,
    );
  }

  @override
  Future<int?> getLastInsertId() => _writeClient.getLastInsertId();

  @override
  Future<int?> lastInsertId() => _writeClient.lastInsertId();

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) =>
    _writeClient.insertDocument(collection, document);

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) =>
    _writeClient.updateDocuments(collection, filter, update);

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) =>
    _writeClient.deleteDocuments(collection, filter);

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) => _readClient().findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) =>
    _readClient().countDocuments(collection, filter);

  @override
  Future<bool> isValid([String validationQuery = 'SELECT 1']) => _writeClient.isValid(validationQuery);

  @override
  Future<void> beginTransaction() async {
    await _writeClient.beginTransaction();
    _inTransaction = true;
  }

  @override
  Future<void> commitTransaction() async {
    try {
      await _writeClient.commitTransaction();
    } finally {
      _inTransaction = false;
    }
  }

  @override
  Future<void> rollbackTransaction() async {
    try {
      await _writeClient.rollbackTransaction();
    } finally {
      _inTransaction = false;
    }
  }

  @override
  Future<void> setReadOnly(bool readOnly) => _writeClient.setReadOnly(readOnly);

  @override
  bool supportsIsolationLevels() => _writeClient.supportsIsolationLevels();

  @override
  Future<void> setIsolationLevel(Isolation isolation) => _writeClient.setIsolationLevel(isolation);

  @override
  bool supportsSavepoints() => _writeClient.supportsSavepoints();

  @override
  Future<void> createSavepoint(String name) => _writeClient.createSavepoint(name);

  @override
  Future<void> rollbackToSavepoint(String name) => _writeClient.rollbackToSavepoint(name);

  @override
  Future<void> releaseSavepoint(String name) => _writeClient.releaseSavepoint(name);

  @override
  Future<void> resetTransactionState() async {
    try {
      await _writeClient.resetTransactionState();
    } finally {
      _inTransaction = false;
    }
  }

  @override
  Future<void> close() async {
    final closed = <DatabaseClient>{};
    for (final client in [_writeClient, ..._readClients]) {
      if (closed.add(client)) {
        await client.close();
      }
    }
  }
}