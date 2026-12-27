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
import '../execution/row_cursor.dart';
import '../execution/statement_options.dart';
import './query_result.dart';

/// {@template jetleaf_sql_capable_client}
/// Capability contract for clients that execute SQL statements.
///
/// A [DatabaseClient] implements this interface when its backing store speaks
/// SQL (or a SQL-like dialect): it can run queries that return rows, run
/// mutations that return a count, and report generated keys. Clients backed
/// only by a document store leave [supportsSql] at `false` and are not expected
/// to honour these methods.
///
/// The interface is deliberately narrow. Connection lifecycle, transactions
/// and pooling live in the sibling capability contracts, so a driver can
/// advertise exactly the features it supports.
///
/// ### Contract and invariants
/// - [supportsSql] is a pure capability probe and performs no I/O.
/// - [query] is for statements that produce a result set (including
///   `INSERT ... RETURNING`); [execute] is for statements whose only useful
///   outcome is the affected-row count.
/// - [getLastInsertId] and [lastInsertId] may return `null` when the driver or
///   the statement does not expose a generated key.
///
/// ### See Also
/// - [DatabaseClient]
/// - [QueryResult]
/// - [TransactionCapableClient]
/// {@endtemplate}
abstract interface class SqlCapableClient {
  /// {@template jetleaf_sql_capable_client_supports_sql}
  /// Reports whether this client can execute SQL statements.
  ///
  /// Callers use it to choose between the SQL and document code paths of the
  /// same client, for example in [DatabaseClient.isValid], which only issues a
  /// validation query when SQL is supported. Implementations return a constant
  /// `true` or `false` and perform no I/O.
  ///
  /// ### Returns
  /// `true` when [query] and [execute] are meaningful for this client.
  /// {@endtemplate}
  bool supportsSql();

  /// {@template jetleaf_sql_capable_client_query}
  /// Executes a SQL statement that produces a result set and materializes it
  /// as a [QueryResult].
  ///
  /// Use it for `SELECT` and for data-modifying statements with a `RETURNING`
  /// clause. Values are passed positionally through [parameters] and bound by
  /// the driver; never interpolate values into [sql].
  ///
  /// ### Parameters
  /// - [sql]: the statement text, using the driver's placeholder syntax.
  /// - [parameters]: positional bind values, in the same order as the
  ///   placeholders. Defaults to an empty list for parameterless statements.
  ///
  /// ### Returns
  /// A [QueryResult] holding the returned rows; a statement that returns
  /// nothing yields an empty result.
  ///
  /// ### Throws
  /// The driver's SQL exception type when the statement is invalid or the
  /// connection fails.
  /// {@endtemplate}
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []});

  /// {@template jetleaf_sql_capable_client_execute}
  /// Executes a mutation or DDL statement and returns how many rows it
  /// changed.
  ///
  /// Use it for `INSERT`, `UPDATE`, `DELETE` and schema statements where the
  /// result set is irrelevant. Like [query], it binds [parameters]
  /// positionally instead of splicing them into [sql].
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  /// - [parameters]: positional bind values. Defaults to an empty list.
  ///
  /// ### Returns
  /// The affected-row count reported by the driver; `0` when no row matched.
  ///
  /// ### Throws
  /// The driver's SQL exception type on an invalid statement or a lost
  /// connection.
  /// {@endtemplate}
  Future<int> execute(String sql, {List<Object?> parameters = const []});

  /// {@template jetleaf_sql_capable_client_get_last_insert_id}
  /// Returns the auto-generated integer key produced by the most recent insert
  /// on this connection.
  ///
  /// Generated keys are connection-scoped, so the value is only meaningful
  /// when the same client ran the insert immediately before. Drivers that
  /// cannot report a key return `null`.
  ///
  /// ### Returns
  /// The generated key, or `null` when unavailable.
  /// {@endtemplate}
  Future<int?> getLastInsertId();

  /// {@template jetleaf_sql_capable_client_last_insert_id}
  /// Alias of [getLastInsertId].
  ///
  /// Kept so callers can use the shorter name; the default implementation in
  /// [DatabaseClient] forwards to [getLastInsertId], so both names always
  /// return the same value.
  ///
  /// ### Returns
  /// The generated key, or `null` when unavailable.
  ///
  /// ### See Also
  /// - [getLastInsertId]
  /// {@endtemplate}
  Future<int?> lastInsertId();
}

/// {@template jetleaf_document_capable_client}
/// Capability contract for clients backed by a document store.
///
/// Document stores address data by collection and match records with a filter
/// document rather than by SQL. A [DatabaseClient] implements this interface
/// when its backing store can perform those operations; SQL-only clients keep
/// [supportsDocuments] at `false`, and the default [DatabaseClient]
/// implementations throw [UnsupportedOperationException].
///
/// Documents are plain maps from field name to value, and filters use the same
/// shape: an entry in the filter must match the corresponding field.
///
/// ### Contract and invariants
/// - [supportsDocuments] is a pure probe and performs no I/O.
/// - Returned documents are values owned by the caller, not live store
///   handles.
/// - Mutation counts are the number of matching documents touched.
///
/// ### See Also
/// - [DatabaseClient]
/// - [SqlCapableClient]
/// {@endtemplate}
abstract interface class DocumentCapableClient {
  /// {@template jetleaf_document_capable_client_supports_documents}
  /// Reports whether this client can perform document-store operations.
  ///
  /// It is the guard for the rest of the interface: when it returns `false`,
  /// the methods throw [UnsupportedOperationException] rather than silently
  /// degrading.
  ///
  /// ### Returns
  /// `true` when [insertDocument], [updateDocuments], [deleteDocuments],
  /// [findDocuments] and [countDocuments] are implemented.
  /// {@endtemplate}
  bool supportsDocuments();

  /// {@template jetleaf_document_capable_client_insert_document}
  /// Inserts [document] into [collection] and returns the stored document.
  ///
  /// The store may add fields such as a generated identifier, so the returned
  /// map can differ from the input; callers should treat it as the
  /// authoritative persisted form.
  ///
  /// ### Parameters
  /// - [collection]: the logical collection or table name.
  /// - [document]: field/value pairs to persist.
  ///
  /// ### Returns
  /// The document as stored, including any generated fields.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsDocuments] is `false`, or
  /// the driver's storage exception on a rejected write.
  /// {@endtemplate}
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document);

  /// {@template jetleaf_document_capable_client_update_documents}
  /// Updates every document in [collection] that matches [filter] using
  /// [update].
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [filter]: match criteria; an empty map matches all documents.
  /// - [update]: the fields to apply, expressed with the store's update
  ///   operators.
  ///
  /// ### Returns
  /// The number of documents modified; `0` when nothing matched.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsDocuments] is `false`.
  /// {@endtemplate}
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update);

  /// {@template jetleaf_document_capable_client_delete_documents}
  /// Deletes every document in [collection] that matches [filter].
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [filter]: match criteria; an empty map deletes all documents.
  ///
  /// ### Returns
  /// The number of documents deleted; `0` when nothing matched.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsDocuments] is `false`.
  /// {@endtemplate}
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter);

  /// {@template jetleaf_document_capable_client_find_documents}
  /// Finds documents in [collection] matching [filter].
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [filter]: match criteria; an empty map matches all documents.
  /// - [sort]: optional ordering document, keyed by field name.
  /// - [limit]: optional maximum number of documents to return.
  /// - [skip]: optional number of matching documents to discard first.
  ///
  /// ### Returns
  /// The matching documents, each a field/value map. The list is empty when
  /// nothing matches.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsDocuments] is `false`.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  });

  /// {@template jetleaf_document_capable_client_count_documents}
  /// Counts documents in [collection] matching [filter].
  ///
  /// Unlike [findDocuments] it materializes nothing, so it is the preferred
  /// way to check for existence or to drive pagination totals.
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [filter]: match criteria; an empty map counts all documents.
  ///
  /// ### Returns
  /// The number of matching documents.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsDocuments] is `false`.
  /// {@endtemplate}
  Future<int> countDocuments(String collection, Map<String, Object?> filter);
}

/// {@template jetleaf_transaction_capable_client}
/// Capability contract for clients that expose transaction control.
///
/// A transaction groups statements so they commit or roll back as one unit.
/// This interface covers the connection-level primitives a transaction manager
/// needs: begin, commit and rollback, read-only hints, isolation levels and
/// savepoints. The feature probes ([hasTransactionSupport],
/// [supportsIsolationLevels], [supportsSavepoints]) let a manager check support
/// before calling the corresponding method instead of relying on exceptions.
///
/// Implementations are not required to be thread-safe; a connection is used by
/// one transaction at a time.
///
/// ### Contract and invariants
/// - [beginTransaction] starts a transaction; [commitTransaction] and
///   [rollbackTransaction] end it.
/// - Savepoint operations require an active transaction and a driver for which
///   [supportsSavepoints] is `true`.
/// - Isolation changes require [supportsIsolationLevels] to be `true` and
///   usually apply before the transaction begins.
///
/// ### See Also
/// - [Isolation]
/// - [DatabaseClient]
/// {@endtemplate}
abstract interface class TransactionCapableClient {
  /// {@template jetleaf_transaction_capable_client_has_transaction_support}
  /// Reports whether this client can actually run a transaction.
  ///
  /// The probe lets a caller decide whether to start a transaction at all
  /// instead of calling [beginTransaction] and handling the failure. A client
  /// that only stubs the transaction methods returns `false`, while a driver
  /// with real begin/commit/rollback, an in-memory test double or a pool lease
  /// over such a client returns `true`.
  ///
  /// It is a pure capability probe and performs no I/O. A `true` answer does
  /// not promise that every optional feature is available: check
  /// [supportsIsolationLevels] and [supportsSavepoints] separately.
  ///
  /// ### Returns
  /// `true` when [beginTransaction] is meaningful for this client.
  ///
  /// ### See Also
  /// - [beginTransaction]
  /// - [rollbackTransaction]
  /// {@endtemplate}
  bool hasTransactionSupport();

  /// {@template jetleaf_transaction_capable_client_begin_transaction}
  /// Begins a database transaction on this connection.
  ///
  /// After a successful call, statements issued through the same client are
  /// part of the transaction until [commitTransaction] or
  /// [rollbackTransaction]. Calling it while a transaction is already active
  /// is driver-dependent.
  ///
  /// ### Throws
  /// The driver's exception when a transaction cannot be started, for example
  /// on a closed connection.
  /// {@endtemplate}
  Future<void> beginTransaction();

  /// {@template jetleaf_transaction_capable_client_commit_transaction}
  /// Commits the active transaction, making its changes durable.
  ///
  /// Commit is the terminal step of a successful unit of work;
  /// [rollbackTransaction] is its failure counterpart. The connection stays
  /// usable afterwards.
  ///
  /// ### Throws
  /// The driver's exception when the commit fails; the transaction state is
  /// then driver-dependent.
  /// {@endtemplate}
  Future<void> commitTransaction();

  /// {@template jetleaf_transaction_capable_client_rollback_transaction}
  /// Rolls back the active transaction, discarding its changes.
  ///
  /// Called on error paths and by pool cleanup when a lease is returned with
  /// an unfinished transaction.
  ///
  /// ### Throws
  /// The driver's exception when the rollback fails. Pooled cleanup reports
  /// the failure through its logger and still returns the lease, so a broken
  /// rollback never strands a connection.
  /// {@endtemplate}
  Future<void> rollbackTransaction();

  /// {@template jetleaf_transaction_capable_client_set_read_only}
  /// Configures whether the current transaction or session is read-only.
  ///
  /// A read-only hint lets the driver or database skip undo logging and reject
  /// writes early. It is a hint: support and enforcement vary by driver, and
  /// some engines only honour it at transaction start.
  ///
  /// ### Parameters
  /// - [readOnly]: `true` to request read-only behaviour, `false` to restore
  ///   read/write.
  /// {@endtemplate}
  Future<void> setReadOnly(bool readOnly);

  /// {@template jetleaf_transaction_capable_client_supports_isolation_levels}
  /// Reports whether isolation levels can be changed on this client.
  ///
  /// Check it before calling [setIsolationLevel]; the base [DatabaseClient]
  /// returns `false` and throws from the setter.
  ///
  /// ### Returns
  /// `true` when [setIsolationLevel] is implemented.
  /// {@endtemplate}
  bool supportsIsolationLevels();

  /// {@template jetleaf_transaction_capable_client_set_isolation_level}
  /// Applies an isolation level to the current transaction.
  ///
  /// [Isolation] trades consistency against concurrency: stronger levels
  /// prevent more anomalies (dirty, non-repeatable and phantom reads) at the
  /// cost of more blocking. Many drivers only accept the setting before the
  /// transaction starts.
  ///
  /// ### Parameters
  /// - [isolation]: the requested level, or [Isolation.defaultIsolation] to
  ///   leave the driver default in place.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsIsolationLevels] is `false`.
  /// {@endtemplate}
  Future<void> setIsolationLevel(Isolation isolation);

  /// {@template jetleaf_transaction_capable_client_supports_savepoints}
  /// Reports whether this client supports SQL savepoints.
  ///
  /// Savepoints are named markers inside a transaction that allow partial
  /// rollback; nested transaction support is built on top of them.
  ///
  /// ### Returns
  /// `true` when [createSavepoint], [rollbackToSavepoint] and
  /// [releaseSavepoint] are implemented.
  /// {@endtemplate}
  bool supportsSavepoints();

  /// {@template jetleaf_transaction_capable_client_create_savepoint}
  /// Creates a savepoint named [name] inside the active transaction.
  ///
  /// [name] is chosen by the caller, usually a generated identifier, and
  /// addresses the marker from [rollbackToSavepoint] and [releaseSavepoint].
  ///
  /// ### Parameters
  /// - [name]: identifier for the marker; must be unique in the transaction.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsSavepoints] is `false`.
  /// {@endtemplate}
  Future<void> createSavepoint(String name);

  /// {@template jetleaf_transaction_capable_client_rollback_to_savepoint}
  /// Rolls back to the savepoint named [name], discarding changes made after
  /// it.
  ///
  /// The transaction stays active and the savepoint remains usable, so a
  /// caller can retry the work. Earlier changes are untouched.
  ///
  /// ### Parameters
  /// - [name]: the savepoint to return to.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsSavepoints] is `false`.
  /// {@endtemplate}
  Future<void> rollbackToSavepoint(String name);

  /// {@template jetleaf_transaction_capable_client_release_savepoint}
  /// Releases the savepoint named [name], removing the marker without undoing
  /// work.
  ///
  /// Call it once the guarded work succeeds to free the driver resources tied
  /// to the savepoint. Releasing an already released savepoint is
  /// driver-dependent.
  ///
  /// ### Parameters
  /// - [name]: the savepoint to release.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsSavepoints] is `false`.
  /// {@endtemplate}
  Future<void> releaseSavepoint(String name);
}

/// {@template jetleaf_closeable_client}
/// Capability contract for clients holding resources that must be released.
///
/// A client that owns sockets, file handles or pooled leases implements this
/// interface so callers can shut it down deterministically instead of waiting
/// for garbage collection. [DatabaseClient] combines it into its lifecycle.
///
/// ### Contract and invariants
/// - [close] is idempotent: closing an already closed client is a no-op.
/// - A closed client rejects further operations.
///
/// ### See Also
/// - [DatabaseClient]
/// {@endtemplate}
abstract interface class CloseableClient {
  /// {@template jetleaf_closeable_client_close}
  /// Closes this client and releases its underlying physical resources.
  ///
  /// After it completes the client is unusable. Implementations should make
  /// the call idempotent and should not throw when the resource is already
  /// released. For a `PooledConnection` the underlying connection is returned
  /// to its pool rather than destroyed.
  ///
  /// ### Returns
  /// A future that completes when the resources are released.
  /// {@endtemplate}
  Future<void> close();
}

/// {@template jetleaf_database_client}
/// Low-level driver client abstraction bridging Jetleaf Data with concrete
/// relational SQL or NoSQL/document database drivers.
///
/// It composes the capability contracts [SqlCapableClient],
/// [DocumentCapableClient], [TransactionCapableClient] and [CloseableClient]
/// and supplies no-op defaults for optional capabilities, so a driver only
/// overrides what it actually supports.
///
/// ### Capabilities
/// - **Relational SQL**: [query], [execute], [getLastInsertId].
/// - **Document Stores**: [insertDocument], [updateDocuments],
///   [deleteDocuments], [findDocuments], [countDocuments].
/// - **Transactions**: [beginTransaction], [commitTransaction],
///   [rollbackTransaction], [setReadOnly], isolation and savepoints.
/// - **Lifecycle & Health**: [isValid], [close].
///
/// ### Usage Example
/// ```dart
/// final result = await client.query(
///   'SELECT id, email FROM users WHERE active = ?',
///   parameters: [true],
/// );
/// for (final row in result.getRows()) {
///   print(row['email']);
/// }
/// ```
///
/// ### Contract and invariants
/// - Optional capabilities default to safe no-ops: [supportsSql] is `true`,
///   [supportsDocuments] is `false`, transaction control does nothing, and
///   document operations throw [UnsupportedOperationException].
/// - Unsupported features are signalled either by a `supports...` probe
///   returning `false` or by an exception, so callers should check the probe
///   first.
/// - A client is not reusable after [close].
///
/// ### See Also
/// - [QueryResult]
/// - `ConnectionFactory`
/// - `PooledConnection`
/// {@endtemplate}
abstract class DatabaseClient implements SqlCapableClient, DocumentCapableClient, TransactionCapableClient, CloseableClient {
  /// {@template jetleaf_database_client_class}
  /// Reflective [Class] handle for [DatabaseClient].
  ///
  /// [Class] is Jetleaf's runtime type descriptor, carrying the package name
  /// [PackageNames.DATA] so the container and reflection utilities can locate
  /// the declaration. It is static metadata and is not used to execute
  /// statements.
  /// {@endtemplate}
  static final Class<DatabaseClient> CLASS = Class<DatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_database_client_constructor}
  /// Creates a database client.
  ///
  /// The constructor is `const` and stateless: it exists so subclasses and
  /// interface-typed constants can be created without configuration. Concrete
  /// drivers initialize their connections in their own constructors.
  ///
  /// ### Example
  /// ```dart
  /// class InMemoryClient extends DatabaseClient {
  ///   const InMemoryClient();
  ///
  ///   @override
  ///   Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async =>
  ///       QueryResult.empty;
  ///
  ///   @override
  ///   Future<int> execute(String sql, {List<Object?> parameters = const []}) async => 0;
  /// }
  ///
  /// const DatabaseClient client = InMemoryClient();
  /// ```
  /// {@endtemplate}
  const DatabaseClient();

  @override
  bool supportsSql() => true;

  @override
  bool supportsDocuments() => false;

  /// {@template jetleaf_database_client_supports_streaming}
  /// Reports whether this client can stream a result set row by row.
  ///
  /// The default is `false`: [openCursor] then materializes the whole result
  /// with [query] and wraps it in a [MaterializedRowCursor]. Drivers backed by
  /// a native cursor override this to return `true` and override [openCursor]
  /// with a live implementation.
  ///
  /// The probe performs no I/O.
  ///
  /// ### Returns
  /// `true` when [openCursor] can avoid materializing the result.
  ///
  /// ### See Also
  /// - [openCursor]
  /// - [RowCursor]
  /// {@endtemplate}
  bool supportsStreaming() => false;

  /// {@template jetleaf_database_client_open_cursor}
  /// Opens a cursor over the rows produced by [sql].
  ///
  /// The default implementation runs [query] and returns a
  /// [MaterializedRowCursor] over the fetched [QueryResult], so every client
  /// can offer the cursor API without extra work. Streaming drivers override
  /// it to return a cursor backed by an open result set.
  ///
  /// When [requireStreaming] is `true` the call insists on a live cursor: if
  /// [supportsStreaming] is `false` it throws [UnsupportedOperationException]
  /// instead of silently materializing. With the default `false`, the result
  /// is always materialized when streaming is unavailable.
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  /// - [parameters]: positional bind values. Defaults to an empty list.
  /// - [requireStreaming]: whether materialization is acceptable. Defaults to
  ///   `false`.
  ///
  /// ### Returns
  /// A [QueryCursor] over the statement's rows.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [requireStreaming] is `true` and
  /// [supportsStreaming] is `false`; otherwise the driver's exception from
  /// [query].
  ///
  /// ### See Also
  /// - [RowCursor]
  /// - [QueryResult]
  /// {@endtemplate}
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    if (requireStreaming && !supportsStreaming()) {
      throw UnsupportedOperationException('$runtimeType does not support streaming result sets');
    }
    final result = await query(sql, parameters: parameters);
    return MaterializedRowCursor(result);
  }

  /// {@template jetleaf_database_client_supports_document_streaming}
  /// Reports whether this client can stream documents from a document store.
  ///
  /// The default is `false`: [openDocumentCursor] then reads the matching
  /// documents with [findDocuments] and wraps them in a cursor, so callers can
  /// use the same cursor contract but the whole list is materialized first.
  /// A driver with a native document cursor overrides this to return `true`
  /// and overrides [openDocumentCursor] with a live implementation.
  ///
  /// The probe performs no I/O.
  ///
  /// ### Returns
  /// `true` when [openDocumentCursor] can avoid materializing the documents.
  ///
  /// ### See Also
  /// - [openDocumentCursor]
  /// - [findDocuments]
  /// {@endtemplate}
  bool supportsDocumentStreaming() => false;

  /// {@template jetleaf_database_client_open_document_cursor}
  /// Opens a cursor over the documents matching [filter] in [collection].
  ///
  /// This is the document counterpart of [openCursor]: repositories can stream
  /// query results through [QueryCursor] without knowing whether the store is
  /// relational or document-based. The default implementation calls
  /// [findDocuments] with the same [sort], [limit] and [skip] and wraps the
  /// returned list in [QueryCursor.fromRows], so it is correct for every
  /// document client but materializes the matching documents. Override it,
  /// together with [supportsDocumentStreaming], when the driver exposes a live
  /// document cursor.
  ///
  /// ### Parameters
  /// - [collection]: the logical collection or table name.
  /// - [filter]: match criteria; an empty map matches all documents.
  /// - [sort]: optional ordering document.
  /// - [limit]: optional maximum number of documents.
  /// - [skip]: optional number of matching documents to discard first.
  ///
  /// ### Returns
  /// A [QueryCursor] over the matching documents.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsDocuments] is `false`, or
  /// the driver's storage exception when the read fails.
  ///
  /// ### See Also
  /// - [QueryCursor]
  /// - [supportsDocumentStreaming]
  /// {@endtemplate}
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    final documents = await findDocuments(
      collection,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
    );
    return QueryCursor.fromRows(documents);
  }

  /// {@template jetleaf_database_client_find_documents_with_options}
  /// Finds documents with per-statement [StatementOptions].
  ///
  /// It is the document counterpart of [queryWithOptions]. The default
  /// implementation forwards to [findDocuments] when [options] carries no
  /// hints. When hints are present it throws [UnsupportedOperationException]
  /// instead of dropping them: a hint the caller asked for must either be
  /// applied or reported, never ignored. Drivers that can map hints onto
  /// native find options (for example MongoDB `hint`, `comment` and
  /// `maxTimeMS`) override this method together with [supportsDocuments].
  ///
  /// ### Parameters
  /// - [collection]: the logical collection or table name.
  /// - [filter]: match criteria; an empty map matches all documents.
  /// - [sort]: optional ordering document.
  /// - [limit]: optional maximum number of documents.
  /// - [skip]: optional number of matching documents to discard first.
  /// - [options]: execution tuning and hints. Defaults to
  ///   [StatementOptions.defaults].
  ///
  /// ### Returns
  /// The matching documents.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [options] has hints this client
  /// cannot apply; otherwise the driver's storage exception.
  ///
  /// ### See Also
  /// - [findDocuments]
  /// - [StatementOptions]
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> findDocumentsWithOptions(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
    StatementOptions options = StatementOptions.defaults,
  }) {
    if (options.hasHints()) {
      throw UnsupportedOperationException(
        '$runtimeType cannot apply document query hints '
        '(${options.getHints().keys.join(', ')}): override findDocumentsWithOptions.',
      );
    }
    return findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);
  }

  /// {@template jetleaf_database_client_query_with_options}
  /// Runs a query with per-statement [StatementOptions].
  ///
  /// The default implementation ignores the options and delegates to
  /// [query], so existing drivers keep working; drivers that honour fetch
  /// size, timeouts or row caps override it.
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  /// - [parameters]: positional bind values. Defaults to an empty list.
  /// - [options]: execution tuning. Defaults to [StatementOptions.defaults].
  ///
  /// ### Returns
  /// The materialized [QueryResult].
  ///
  /// ### See Also
  /// - [executeWithOptions]
  /// - [StatementOptions]
  /// {@endtemplate}
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) => query(sql, parameters: parameters);

  /// {@template jetleaf_database_client_execute_with_options}
  /// Runs a mutation with per-statement [StatementOptions].
  ///
  /// The default implementation ignores the options and delegates to
  /// [execute], so existing drivers keep working; drivers that honour
  /// timeouts or fetch size override it.
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  /// - [parameters]: positional bind values. Defaults to an empty list.
  /// - [options]: execution tuning. Defaults to [StatementOptions.defaults].
  ///
  /// ### Returns
  /// The affected-row count.
  ///
  /// ### See Also
  /// - [queryWithOptions]
  /// - [StatementOptions]
  /// {@endtemplate}
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) => execute(sql, parameters: parameters);

  /// {@template jetleaf_database_client_is_valid}
  /// Checks whether this client connection is healthy and usable.
  ///
  /// For SQL clients it runs [validationQuery] through [query] and reports
  /// success when the statement completes; any thrown object is treated as a
  /// failure, including connection and SQL errors. Document clients skip the
  /// probe and report `true`, since there is no generic document ping and the
  /// default [supportsSql] is `true` only for SQL clients.
  ///
  /// Drivers may override this with a native ping command.
  ///
  /// ### Parameters
  /// - [validationQuery]: the statement used as a probe. Defaults to
  ///   `SELECT 1`.
  ///
  /// ### Returns
  /// `true` when the probe succeeds (or no probe is needed), `false` when it
  /// throws.
  /// {@endtemplate}
  Future<bool> isValid([String validationQuery = 'SELECT 1']) async {
    try {
      if (supportsSql()) {
        await query(validationQuery);
      }
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<int?> getLastInsertId() async => null;

  @override
  Future<int?> lastInsertId() => getLastInsertId();

  /// {@template jetleaf_database_client_has_transaction_support}
  /// Reports whether this client can actually run a transaction.
  ///
  /// The default is `false`, matching the no-op transaction methods below: a
  /// client that has not overridden [beginTransaction] has nothing to begin, so
  /// callers should not start one. Drivers, in-memory test doubles and
  /// decorators that forward to a transactional client override it.
  ///
  /// The probe performs no I/O.
  ///
  /// ### Returns
  /// `false` unless a subclass implements real transaction control.
  ///
  /// ### See Also
  /// - [beginTransaction]
  /// - [TransactionCapableClient.hasTransactionSupport]
  /// {@endtemplate}
  @override
  bool hasTransactionSupport() => false;

  @override
  Future<void> beginTransaction() async {}

  @override
  Future<void> commitTransaction() async {}

  @override
  Future<void> rollbackTransaction() async {}

  @override
  Future<void> setReadOnly(bool readOnly) async {}

  @override
  bool supportsIsolationLevels() => false;

  @override
  Future<void> setIsolationLevel(Isolation isolation) {
    throw UnsupportedOperationException('$runtimeType does not support transaction isolation levels');
  }

  @override
  bool supportsSavepoints() => false;

  @override
  Future<void> createSavepoint(String name) {
    throw UnsupportedOperationException('$runtimeType does not support savepoints');
  }

  @override
  Future<void> rollbackToSavepoint(String name) {
    throw UnsupportedOperationException('$runtimeType does not support savepoints');
  }

  @override
  Future<void> releaseSavepoint(String name) {
    throw UnsupportedOperationException('$runtimeType does not support savepoints');
  }

  /// {@template jetleaf_database_client_reset_transaction_state}
  /// Resets session state left behind by a transaction before the connection
  /// is returned to a pool.
  ///
  /// The default clears the read-only flag with `setReadOnly(false)`. Drivers
  /// that track isolation levels or other session settings should override it
  /// so a lease does not leak state into the next borrower.
  ///
  /// `PooledConnection` calls it during `close` only when the lease actually
  /// changed session state (a read-only hint or an isolation level). A failure
  /// is logged and the lease is returned anyway, so a driver that rejects an
  /// unsupported hint cannot make `close` fail.
  /// {@endtemplate}
  Future<void> resetTransactionState() async {
    await setReadOnly(false);
  }

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) {
    throw UnsupportedOperationException('$runtimeType does not support document operations');
  }

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) {
    throw UnsupportedOperationException('$runtimeType does not support document operations');
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) {
    throw UnsupportedOperationException('$runtimeType does not support document operations');
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    throw UnsupportedOperationException('$runtimeType does not support document operations');
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) {
    throw UnsupportedOperationException('$runtimeType does not support document operations');
  }

  @override
  Future<void> close() async {}
}