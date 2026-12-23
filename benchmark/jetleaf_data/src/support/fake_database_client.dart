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

import 'dart:async';

import 'package:jetleaf_data/driver.dart';

/// {@template bench_recorded_statement}
/// One statement observed by [FakeDatabaseClient].
///
/// The repository benchmarks assert nothing, but keeping the log lets a
/// benchmark double-check that the operation really reached the driver instead
/// of short-circuiting.
/// {@endtemplate}
final class RecordedStatement {
  /// The SQL text or document-operation label.
  final String sql;

  /// The bound parameters.
  final List<Object?> parameters;

  /// {@template bench_recorded_statement_constructor}
  /// Records [sql] with [parameters].
  /// {@endtemplate}
  const RecordedStatement(this.sql, this.parameters);

  @override
  String toString() => 'RecordedStatement($sql, $parameters)';
}

/// {@template bench_statement_handler}
/// Answers a statement, or returns `null` to let the next handler try.
/// {@endtemplate}
typedef StatementHandler =
    QueryResult? Function(String sql, List<Object?> parameters);

/// {@template bench_fake_database_client}
/// In-memory [DatabaseClient] that serves canned rows and records every call.
///
/// It is a trimmed copy of the test double used by the package test suite,
/// kept here so the benchmark project does not depend on test files. Because it
/// performs no I/O, a benchmark measures the repository, dialect and mapping
/// code rather than a database server.
///
/// ### Contract and invariants
/// - [recorded] keeps every statement in call order.
/// - Handlers are consulted in registration order; the first non-null result
///   wins.
/// - Document collections are simple lists mutated by the document methods.
///
/// ### See Also
/// - [DatabaseClient]
/// {@endtemplate}
class FakeDatabaseClient extends DatabaseClient {
  /// {@template bench_fake_recorded}
  /// Every statement executed, in order.
  /// {@endtemplate}
  final List<RecordedStatement> recorded = [];

  /// {@template bench_fake_record_statements}
  /// Whether executed statements are appended to [recorded].
  ///
  /// Benchmarks that run the same statement many times turn this off so the
  /// log does not grow without bound and distort the measurement.
  /// {@endtemplate}
  bool recordStatements = true;

  /// {@template bench_fake_handlers}
  /// Handlers consulted in registration order.
  /// {@endtemplate}
  final List<StatementHandler> handlers = [];

  /// {@template bench_fake_default_rows}
  /// Rows served for any query not handled by [handlers].
  /// {@endtemplate}
  final List<Map<String, Object?>> defaultRows;

  /// {@template bench_fake_default_affected_rows}
  /// Rows affected by mutation statements unless a handler overrides.
  /// {@endtemplate}
  int defaultAffectedRows;

  /// {@template bench_fake_next_last_insert_id}
  /// Value returned by [lastInsertId].
  /// {@endtemplate}
  int? nextLastInsertId;

  /// {@template bench_fake_transaction_begin_count}
  /// Transactions begun on this client.
  /// {@endtemplate}
  int transactionBeginCount = 0;

  /// {@template bench_fake_transaction_commit_count}
  /// Commits issued on this client.
  /// {@endtemplate}
  int transactionCommitCount = 0;

  /// {@template bench_fake_transaction_rollback_count}
  /// Rollbacks issued on this client.
  /// {@endtemplate}
  int transactionRollbackCount = 0;

  /// {@template bench_fake_read_only_flag}
  /// Last read-only flag observed on the delegate.
  /// {@endtemplate}
  bool? readOnlyFlag;

  /// {@template bench_fake_read_only_history}
  /// Every read-only value the delegate received, in order.
  /// {@endtemplate}
  final List<bool> readOnlyHistory = [];

  /// {@template bench_fake_close_count}
  /// Number of times [close] was called.
  /// {@endtemplate}
  int closeCount = 0;

  /// {@template bench_fake_collections}
  /// In-memory document collections for document-dialect benchmarks.
  /// {@endtemplate}
  final Map<String, List<Map<String, Object?>>> collections = {};

  /// {@template bench_fake_constructor}
  /// Creates a fake serving [defaultRows] and [defaultAffectedRows].
  ///
  /// ### Parameters
  /// - [defaultRows]: rows returned by unhandled queries; copied.
  /// - [defaultAffectedRows]: affected count for unhandled mutations.
  /// - [nextLastInsertId]: value returned by [lastInsertId].
  /// {@endtemplate}
  FakeDatabaseClient({
    List<Map<String, Object?>>? defaultRows,
    this.defaultAffectedRows = 1,
    this.nextLastInsertId,
  }) : defaultRows = List<Map<String, Object?>>.of(defaultRows ?? const []);

  /// {@template bench_fake_when}
  /// Registers [handler].
  /// {@endtemplate}
  void when(StatementHandler handler) => handlers.add(handler);

  /// {@template bench_fake_when_sql_contains}
  /// Serves [rows] when the statement contains [fragment], case-insensitively.
  /// {@endtemplate}
  void whenSqlContains(String fragment, List<Map<String, Object?>> rows) =>
      handlers.add((sql, params) {
        if (!sql.toLowerCase().contains(fragment.toLowerCase())) {
          return null;
        }
        return QueryResult.fromRows(rows);
      });

  @override
  bool supportsSql() => true;

  @override
  bool supportsDocuments() => true;

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    if (recordStatements) {
      recorded.add(RecordedStatement(sql, List.unmodifiable(parameters)));
    }
    for (final handler in handlers) {
      final result = handler(sql, parameters);
      if (result != null) {
        return result;
      }
    }
    return QueryResult.fromRows(defaultRows);
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    if (recordStatements) {
      recorded.add(RecordedStatement(sql, List.unmodifiable(parameters)));
    }
    for (final handler in handlers) {
      final result = handler(sql, parameters);
      if (result != null) {
        return result.getAffectedRows();
      }
    }
    return defaultAffectedRows;
  }

  @override
  Future<void> beginTransaction() async => transactionBeginCount++;

  @override
  Future<void> commitTransaction() async => transactionCommitCount++;

  @override
  Future<void> rollbackTransaction() async => transactionRollbackCount++;

  @override
  Future<void> setReadOnly(bool readOnly) async {
    readOnlyFlag = readOnly;
    readOnlyHistory.add(readOnly);
  }

  @override
  Future<int?> lastInsertId() async => nextLastInsertId;

  @override
  Future<void> close() async {
    closeCount++;
  }

  @override
  Future<Map<String, Object?>> insertDocument(
    String collection,
    Map<String, Object?> document,
  ) async {
    if (recordStatements) {
      recorded.add(RecordedStatement('insertOne $collection', [document]));
    }
    final store = collections.putIfAbsent(collection, () => []);
    final inserted = Map<String, Object?>.from(document);
    inserted.putIfAbsent('_id', () => 'fake-${store.length + 1}');
    store.add(inserted);
    return inserted;
  }

  @override
  Future<int> updateDocuments(
    String collection,
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) async {
    if (recordStatements) {
      recorded.add(
        RecordedStatement('updateMany $collection', [filter, update]),
      );
    }
    final set = update['\$set'] as Map<String, Object?>?;
    if (set == null) {
      return 0;
    }

    var affected = 0;
    for (final document
        in collections[collection] ?? <Map<String, Object?>>[]) {
      if (!matchesDocument(document, filter)) {
        continue;
      }
      document.addAll(set);
      affected++;
    }

    return affected;
  }

  @override
  Future<int> deleteDocuments(
    String collection,
    Map<String, Object?> filter,
  ) async {
    if (recordStatements) {
      recorded.add(RecordedStatement('deleteMany $collection', [filter]));
    }
    final store = collections[collection];
    if (store == null) {
      return 0;
    }
    final before = store.length;
    store.removeWhere((document) => matchesDocument(document, filter));
    return before - store.length;
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    if (recordStatements) {
      recorded.add(RecordedStatement('find $collection', [filter]));
    }
    var rows = (collections[collection] ?? const [])
        .where((document) => matchesDocument(document, filter))
        .toList();

    if (sort != null) {
      rows.sort((left, right) {
        for (final entry in sort.entries) {
          final direction = (entry.value as num?)?.toInt() ?? 1;
          final comparison = compareValues(left[entry.key], right[entry.key]);
          if (comparison != 0) {
            return direction >= 0 ? comparison : -comparison;
          }
        }
        return 0;
      });
    }

    if (skip != null) {
      rows = rows.skip(skip).toList();
    }
    if (limit != null) {
      rows = rows.take(limit).toList();
    }

    return rows.map(Map<String, Object?>.from).toList(growable: false);
  }

  @override
  Future<int> countDocuments(
    String collection,
    Map<String, Object?> filter,
  ) async {
    if (recordStatements) {
      recorded.add(RecordedStatement('countDocuments $collection', [filter]));
    }
    return (collections[collection] ?? const [])
        .where((document) => matchesDocument(document, filter))
        .length;
  }

  /// {@template bench_fake_matches_document}
  /// Evaluates a small subset of MongoDB filter syntax for in-memory documents.
  ///
  /// Supports `$and`, `$or`, `$regex`/`$options`, equality and the comparison
  /// operators. Anything else falls back to equality.
  /// {@endtemplate}
  static bool matchesDocument(
    Map<String, Object?> document,
    Map<String, Object?> filter,
  ) {
    for (final entry in filter.entries) {
      final key = entry.key;
      if (key == '\$and') {
        return (entry.value as List).every(
          (clause) => matchesDocument(document, clause as Map<String, Object?>),
        );
      }
      if (key == '\$or') {
        return (entry.value as List).any(
          (clause) => matchesDocument(document, clause as Map<String, Object?>),
        );
      }

      final condition = entry.value;
      final actual = document[key];

      if (condition is Map<String, Object?>) {
        final regex = condition['\$regex'];
        if (regex != null) {
          if (actual is! String) {
            return false;
          }
          final options = condition['\$options']?.toString() ?? '';
          if (!RegExp(
            regex.toString(),
            caseSensitive: !options.contains('i'),
          ).hasMatch(actual)) {
            return false;
          }
          continue;
        }

        for (final op in condition.entries) {
          if (op.key == '\$options' || op.key == '\$regex') {
            continue;
          }
          if (!matchesOperator(actual, op.key, op.value)) {
            return false;
          }
        }
        continue;
      }

      if (actual != condition) {
        return false;
      }
    }

    return true;
  }

  /// {@template bench_fake_matches_operator}
  /// Applies one comparison operator.
  /// {@endtemplate}
  static bool matchesOperator(
    Object? actual,
    String operator,
    Object? expected,
  ) {
    switch (operator) {
      case '\$eq':
        return actual == expected;
      case '\$ne':
        return actual != expected;
      case '\$gt':
        return compareValues(actual, expected) > 0;
      case '\$gte':
        return compareValues(actual, expected) >= 0;
      case '\$lt':
        return compareValues(actual, expected) < 0;
      case '\$lte':
        return compareValues(actual, expected) <= 0;
      case '\$in':
        return (expected as List).contains(actual);
      case '\$nin':
        return !(expected as List).contains(actual);
      default:
        return actual == expected;
    }
  }

  /// {@template bench_fake_compare_values}
  /// Orders two values for sorting and range comparisons.
  /// {@endtemplate}
  static int compareValues(Object? left, Object? right) {
    if (left == null && right == null) {
      return 0;
    }
    if (left == null) {
      return -1;
    }
    if (right == null) {
      return 1;
    }
    if (left is num && right is num) {
      return left.compareTo(right);
    }
    if (left is DateTime && right is DateTime) {
      return left.compareTo(right);
    }
    return left.toString().compareTo(right.toString());
  }
}
