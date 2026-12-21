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

import '../client/database_client.dart';

/// {@template jetleaf_batch_statement}
/// One statement queued in a [BatchExecutor].
///
/// It pairs the statement text with its positional bind values. Instances are
/// immutable and copy the parameter list, so later changes to the caller's
/// list do not affect the queued statement.
///
/// ### See Also
/// - [BatchExecutor]
/// - [DefaultBatchExecutor]
/// {@endtemplate}
final class BatchStatement with EqualsAndHashCode {
  /// {@template jetleaf_batch_statement_class}
  /// Reflective [Class] handle for [BatchStatement].
  ///
  /// [Class] is JetLeaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the statement to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<BatchStatement> CLASS = Class<BatchStatement>(null, PackageNames.DATA);

  /// {@template jetleaf_batch_statement_sql}
  /// The statement text as queued.
  ///
  /// Uses the driver's placeholder syntax and is returned unchanged by
  /// [getSql]. Set once by the constructor.
  /// {@endtemplate}
  final String _sql;

  /// {@template jetleaf_batch_statement_parameters}
  /// Positional bind values for [_sql], in placeholder order.
  ///
  /// The constructor copies the caller's list into an unmodifiable list, so
  /// the queued statement never observes later mutations. Returned by
  /// [getParameters].
  /// {@endtemplate}
  final List<Object?> _parameters;

  /// {@template jetleaf_batch_statement_constructor}
  /// Creates a statement from [sql] and its positional [parameters].
  ///
  /// ### Parameters
  /// - [sql]: the statement text, using the driver's placeholder syntax.
  /// - [parameters]: positional bind values, copied into an unmodifiable
  ///   list. Defaults to an empty list.
  /// {@endtemplate}
  BatchStatement(this._sql, [List<Object?> parameters = const []]) : _parameters = List.unmodifiable(parameters);

  /// {@template jetleaf_batch_statement_get_sql}
  /// Returns the statement text.
  ///
  /// ### Returns
  /// The text supplied at construction, unchanged.
  /// {@endtemplate}
  String getSql() => _sql;

  /// {@template jetleaf_batch_statement_get_parameters}
  /// Returns the positional bind values as an unmodifiable list.
  ///
  /// ### Returns
  /// The unmodifiable list created by the constructor; it is the same instance
  /// on every call and cannot be changed by the caller.
  /// {@endtemplate}
  List<Object?> getParameters() => _parameters;

  @override
  List<Object?> equalizedProperties() => [_sql, _parameters];
}

/// {@template jetleaf_batch_executor}
/// Contract for running an ordered list of statements as one batch.
///
/// Statements are queued with [add] and run in insertion order by [execute].
/// The executor keeps the per-statement update counts so callers can tell
/// which statement changed how many rows, and aggregates them through
/// [getAffectedRows].
///
/// ### Contract and invariants
/// - [execute] runs every queued statement exactly once, in order.
/// - A statement failure stops the batch; counts for statements that already
///   ran remain available.
/// - [getStatementResults] and [getAffectedRows] describe the last completed
///   execution and are reset when a new statement is added.
///
/// ### See Also
/// - [DefaultBatchExecutor]
/// - [BatchStatement]
/// {@endtemplate}
abstract interface class BatchExecutor {
  /// {@template jetleaf_batch_executor_class}
  /// Reflective [Class] handle for [BatchExecutor].
  ///
  /// [Class] is JetLeaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the batch contract to the container
  /// and reflection utilities.
  /// {@endtemplate}
  static final Class<BatchExecutor> CLASS = Class<BatchExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_batch_executor_add}
  /// Queues one statement for the next [execute].
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  /// - [parameters]: positional bind values. Defaults to an empty list.
  /// {@endtemplate}
  void add(String sql, {List<Object?> parameters = const []});

  /// {@template jetleaf_batch_executor_execute}
  /// Runs every queued statement in order and returns their update counts.
  ///
  /// The returned list is aligned with [getStatements]: entry `i` is the
  /// affected-row count of statement `i`. It is also stored for
  /// [getStatementResults] and summed by [getAffectedRows].
  ///
  /// ### Returns
  /// The per-statement affected-row counts.
  ///
  /// ### Throws
  /// The driver's exception when a statement fails; statements after the
  /// failing one are not run.
  /// {@endtemplate}
  Future<List<int>> execute();

  /// {@template jetleaf_batch_executor_get_affected_rows}
  /// Returns the total number of rows changed by the last [execute].
  ///
  /// ### Returns
  /// The sum of [getStatementResults], or `0` before any execution.
  /// {@endtemplate}
  int getAffectedRows();

  /// {@template jetleaf_batch_executor_get_statement_results}
  /// Returns the per-statement update counts of the last [execute].
  ///
  /// ### Returns
  /// An unmodifiable list aligned with [getStatements], empty before any
  /// execution.
  /// {@endtemplate}
  List<int> getStatementResults();

  /// {@template jetleaf_batch_executor_get_statements}
  /// Returns the statements queued for execution, in order.
  ///
  /// ### Returns
  /// An unmodifiable snapshot-like view of the queue.
  /// {@endtemplate}
  List<BatchStatement> getStatements();

  /// {@template jetleaf_batch_executor_clear}
  /// Removes all queued statements and resets the recorded results.
  ///
  /// After it, [getStatements] and [getStatementResults] are empty and
  /// [getAffectedRows] is `0`.
  /// {@endtemplate}
  void clear();
}

/// {@template jetleaf_default_batch_executor}
/// Default [BatchExecutor] that runs statements through a [SqlCapableClient].
///
/// It keeps the queue in memory and calls [SqlCapableClient.execute] for each
/// statement, collecting the update counts. The client is not owned by the
/// executor: closing it is the caller's responsibility.
///
/// ### Usage Example
/// ```dart
/// final batch = DefaultBatchExecutor(client)
///   ..add('INSERT INTO users (name) VALUES (?)', parameters: ['Ada'])
///   ..add('INSERT INTO users (name) VALUES (?)', parameters: ['Grace']);
/// final counts = await batch.execute();
/// print(batch.getAffectedRows());
/// ```
///
/// ### See Also
/// - [BatchExecutor]
/// - [BatchStatement]
/// {@endtemplate}
final class DefaultBatchExecutor implements BatchExecutor {
  /// {@template jetleaf_default_batch_executor_class}
  /// Reflective [Class] handle for [DefaultBatchExecutor].
  ///
  /// [Class] is JetLeaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the executor to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<DefaultBatchExecutor> CLASS = Class<DefaultBatchExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_default_batch_executor_client}
  /// The client each queued statement is run through.
  ///
  /// Supplied to the constructor and borrowed, not owned: the executor never
  /// closes it.
  /// {@endtemplate}
  final SqlCapableClient _client;

  /// {@template jetleaf_default_batch_executor_statements}
  /// The statement queue, in insertion order.
  ///
  /// Appended by [add], drained by [execute] and emptied by [clear]. Exposed
  /// as a read-only view through [getStatements].
  /// {@endtemplate}
  final List<BatchStatement> _statements = [];

  /// {@template jetleaf_default_batch_executor_results}
  /// Per-statement update counts of the last [execute].
  ///
  /// An unmodifiable list aligned with [_statements], or `const []` before any
  /// execution and after [add] or [clear]. Exposed by [getStatementResults].
  /// {@endtemplate}
  List<int> _results = const [];

  /// {@template jetleaf_default_batch_executor_affected_rows}
  /// Running sum of the update counts of the last [execute].
  ///
  /// Accumulated as each statement finishes, so it reflects the statements
  /// that ran even when a later one fails. Exposed by [getAffectedRows] and
  /// reset by [add] and [clear].
  /// {@endtemplate}
  int _affectedRows = 0;

  /// {@template jetleaf_default_batch_executor_constructor}
  /// Creates an executor bound to [client].
  ///
  /// ### Parameters
  /// - [client]: the SQL-capable client used to run each queued statement.
  /// {@endtemplate}
  DefaultBatchExecutor(this._client);

  @override
  void add(String sql, {List<Object?> parameters = const []}) {
    _statements.add(BatchStatement(sql, parameters));
    _results = const [];
    _affectedRows = 0;
  }

  @override
  Future<List<int>> execute() async {
    final results = <int>[];
    _results = const [];
    _affectedRows = 0;

    try {
      for (final statement in _statements) {
        final count = await _client.execute(statement.getSql(), parameters: statement.getParameters());
        results.add(count);
        _results = List.unmodifiable(results);
        _affectedRows += count;
      }
    } finally {
      _results = List.unmodifiable(results);
    }

    return _results;
  }

  @override
  int getAffectedRows() => _affectedRows;

  @override
  List<int> getStatementResults() => _results;

  @override
  List<BatchStatement> getStatements() => List.unmodifiable(_statements);

  @override
  void clear() {
    _statements.clear();
    _results = const [];
    _affectedRows = 0;
  }
}
