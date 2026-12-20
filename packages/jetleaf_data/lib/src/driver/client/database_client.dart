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

import '../../annotation/transactional.dart';
import './query_result.dart';

/// {@template jetleaf_sql_capable_client}
/// Capability contract for clients that execute SQL statements.
/// {@endtemplate}
abstract interface class SqlCapableClient {
  /// Returns `true` if this client supports executing SQL statements.
  bool supportsSql();

  /// Executes a read or `RETURNING` SQL statement and returns a [QueryResult].
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []});

  /// Executes a mutation or DDL SQL statement and returns the affected row
  /// count.
  Future<int> execute(String sql, {List<Object?> parameters = const []});

  /// Returns the last auto-generated integer primary key, or `null`.
  Future<int?> getLastInsertId();

  /// Alias for [getLastInsertId].
  Future<int?> lastInsertId();
}

/// {@template jetleaf_document_capable_client}
/// Capability contract for clients backed by a document store.
/// {@endtemplate}
abstract interface class DocumentCapableClient {
  /// Returns `true` if this client supports document-store operations.
  bool supportsDocuments();

  /// Inserts [document] into [collection] and returns the stored document.
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document);

  /// Updates documents in [collection] matching [filter] with [update].
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update);

  /// Deletes documents in [collection] matching [filter].
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter);

  /// Finds documents in [collection] matching [filter].
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  });

  /// Counts documents in [collection] matching [filter].
  Future<int> countDocuments(String collection, Map<String, Object?> filter);
}

/// {@template jetleaf_transaction_capable_client}
/// Capability contract for clients that expose transaction control.
/// {@endtemplate}
abstract interface class TransactionCapableClient {
  /// Begins a database transaction on this connection.
  Future<void> beginTransaction();

  /// Commits the active database transaction on this connection.
  Future<void> commitTransaction();

  /// Rolls back the active database transaction on this connection.
  Future<void> rollbackTransaction();

  /// Configures whether the current transaction or session is read-only.
  Future<void> setReadOnly(bool readOnly);

  /// Returns `true` if this client can change the transaction isolation level.
  bool supportsIsolationLevels();

  /// Applies [isolation] to the current transaction.
  Future<void> setIsolationLevel(Isolation isolation);

  /// Returns `true` if this client supports SQL savepoints.
  bool supportsSavepoints();

  /// Creates a savepoint named [name].
  Future<void> createSavepoint(String name);

  /// Rolls back to the savepoint named [name].
  Future<void> rollbackToSavepoint(String name);

  /// Releases the savepoint named [name].
  Future<void> releaseSavepoint(String name);
}

/// {@template jetleaf_closeable_client}
/// Capability contract for clients holding resources that must be released.
/// {@endtemplate}
abstract interface class CloseableClient {
  /// Closes this client and releases underlying physical resources.
  Future<void> close();
}

/// {@template jetleaf_database_client}
/// Low-level driver client abstraction bridging JetLeaf Data with concrete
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
/// ### See Also
/// - [QueryResult]
/// - `ConnectionFactory`
/// - `PooledConnection`
/// {@endtemplate}
abstract class DatabaseClient implements SqlCapableClient, DocumentCapableClient, TransactionCapableClient, CloseableClient {
  /// Reflective [Class] handle for [DatabaseClient].
  static final Class<DatabaseClient> CLASS = Class<DatabaseClient>(null, PackageNames.DATA);

  /// {@macro jetleaf_database_client}
  const DatabaseClient();

  @override
  bool supportsSql() => true;

  @override
  bool supportsDocuments() => false;

  /// Checks whether this client connection is healthy and usable.
  ///
  /// Defaults to running `SELECT 1` for SQL clients and returning `true` for
  /// document clients; drivers may override with native ping commands.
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

  /// Resets session state left behind by a transaction before the connection is
  /// returned to a pool.
  ///
  /// The default clears the read-only flag; drivers that track isolation levels
  /// should override it.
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
