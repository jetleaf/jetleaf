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

import '../../exception/result_exception.dart';
import '../client/database_client.dart';
import './database_exception_translator.dart';
import '../mapping/row_mapper.dart';

/// {@template jetleaf_database_template}
/// High-level helper for running statements against a [DatabaseClient] with
/// parameter binding, row mapping and exception translation.
///
/// It is the convenience layer that repository executors and application code
/// use instead of the raw client: each operation forwards to the client inside
/// [run] or [runStatement], so a driver error surfaces as a translated
/// data-access exception, and query helpers apply a [RowMapper] to every row.
///
/// ### Contract and invariants
/// - All operations go through the same translation boundary, so callers can
///   catch the Jetleaf Data exception hierarchy uniformly.
/// - Query methods preserve the row order returned by the driver.
/// - The template is stateless apart from the client and translator it holds.
///
/// ### Usage Example
/// ```dart
/// final template = DatabaseTemplate(client);
/// final users = await template.query(
///   'SELECT * FROM users WHERE active = ?',
///   parameters: [true],
///   rowMapper: EntityRowMapper(UserMetadata),
/// );
/// ```
///
/// ### See Also
/// - [DatabaseClient]
/// - [RowMapper]
/// - [DatabaseExceptionTranslator]
/// {@endtemplate}
final class DatabaseTemplate with EqualsAndHashCode {
  /// {@template jetleaf_database_template_class}
  /// Reflective [Class] handle for [DatabaseTemplate].
  ///
  /// It identifies the template type to the Jetleaf runtime for type lookup
  /// and registration. It is bound to the [PackageNames.DATA] package name and
  /// carries no behavior of its own.
  ///
  /// ### See Also
  /// - [DatabaseTemplate]
  /// {@endtemplate}
  static final Class<DatabaseTemplate> CLASS = Class<DatabaseTemplate>(null, PackageNames.DATA);

  /// {@template jetleaf_database_template_client}
  /// The client every operation is delegated to.
  ///
  /// It is supplied once at construction and exposed through [getClient].
  /// [run] and [runStatement] hand it to their callback, while the query and
  /// update helpers call its `query` and `execute` methods directly.
  ///
  /// ### See Also
  /// - [DatabaseClient]
  /// {@endtemplate}
  final DatabaseClient _client;
  /// {@template jetleaf_database_template_translator}
  /// The translator that converts driver errors into the Jetleaf Data
  /// exception model.
  ///
  /// It defaults to [DefaultDatabaseExceptionTranslator] and is exposed
  /// through [getTranslator]. [run] and [runStatement] call it in their catch
  /// blocks.
  ///
  /// ### See Also
  /// - [DatabaseExceptionTranslator]
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_database_template_constructor}
  /// Creates a template over the given client.
  ///
  /// ### Parameters
  /// - [client]: the low-level client used for every statement.
  /// - [translator]: the error translator. When omitted, a shared
  ///   [DefaultDatabaseExceptionTranslator] is used.
  ///
  /// ### Example
  /// ```dart
  /// final template = DatabaseTemplate(client);
  /// final rows = await template.queryForList('SELECT * FROM users');
  /// ```
  ///
  /// ### See Also
  /// - [run]
  /// - [query]
  /// {@endtemplate}
  DatabaseTemplate(
    this._client, {
    DatabaseExceptionTranslator? translator,
  }) : _translator = translator ?? const DefaultDatabaseExceptionTranslator();

  /// {@template jetleaf_database_template_get_client}
  /// Returns the client this template delegates to.
  ///
  /// Use it when an operation needs a client capability the template does not
  /// wrap, such as transactions or savepoints.
  ///
  /// ### Returns
  /// The client passed to the constructor; never null.
  /// {@endtemplate}
  DatabaseClient getClient() => _client;

  /// {@template jetleaf_database_template_get_translator}
  /// Returns the exception translator this template applies.
  ///
  /// It is the translator supplied to the constructor, or the default one.
  ///
  /// ### Returns
  /// The translator used by [run] and [runStatement]; never null.
  /// {@endtemplate}
  DatabaseExceptionTranslator getTranslator() => _translator;

  /// {@template jetleaf_database_template_run}
  /// Runs [action] against the client and translates any driver error.
  ///
  /// [action] receives the underlying client and may perform any sequence of
  /// client calls. When it throws, the error is passed to
  /// [DatabaseExceptionTranslator.translate] without a statement context and
  /// the translated exception is rethrown.
  ///
  /// ### Parameters
  /// - [action]: the work to perform with the client.
  ///
  /// ### Returns
  /// Whatever [action] returns, of type [T].
  ///
  /// ### Throws
  /// The translated data-access exception when [action] fails.
  ///
  /// ### See Also
  /// - [runStatement]
  /// {@endtemplate}
  Future<T> run<T>(Future<T> Function(DatabaseClient client) action) async {
    try {
      return await action(_client);
    } on Object catch (error) {
      throw _translator.translate(error);
    }
  }

  /// {@template jetleaf_database_template_run_statement}
  /// Runs [action] inside [sql]'s error context, translating any driver error.
  ///
  /// It behaves like [run] but passes [sql] to the translator, so the resulting
  /// exception message can name the failing statement. Every statement-based
  /// helper on this class funnels through it.
  ///
  /// ### Parameters
  /// - [sql]: the statement [action] is executing.
  /// - [action]: the work to perform with the client.
  ///
  /// ### Returns
  /// Whatever [action] returns, of type [T].
  ///
  /// ### Throws
  /// The translated data-access exception when [action] fails.
  ///
  /// ### See Also
  /// - [run]
  /// {@endtemplate}
  Future<T> runStatement<T>(String sql, Future<T> Function(DatabaseClient client) action) async {
    try {
      return await action(_client);
    } on Object catch (error) {
      throw _translator.translate(error, sql: sql);
    }
  }

  /// {@template jetleaf_database_template_query}
  /// Executes [sql] and maps every returned row with [rowMapper].
  ///
  /// The statement runs through [runStatement], so driver errors are
  /// translated. Rows are mapped in the order the driver returns them, and an
  /// empty result yields an empty list rather than `null`.
  ///
  /// ### Parameters
  /// - [sql]: the query to execute.
  /// - [parameters]: values bound to the statement placeholders; empty by
  ///   default.
  /// - [rowMapper]: the mapper applied to each row; required.
  ///
  /// ### Returns
  /// The mapped rows, in driver order.
  ///
  /// ### Example
  /// ```dart
  /// final users = await template.query(
  ///   'SELECT * FROM users',
  ///   rowMapper: EntityRowMapper(UserMetadata),
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [queryForList]
  /// - [queryForObject]
  /// {@endtemplate}
  Future<List<T>> query<T>(
    String sql, {
    List<Object?> parameters = const [],
    required RowMapper<T> rowMapper,
  }) async {
    final result = await runStatement(sql, (client) => client.query(sql, parameters: parameters));
    return [for (final row in result.getRows()) rowMapper.mapRow(row)];
  }

  /// {@template jetleaf_database_template_query_for_object}
  /// Executes [sql] and returns at most one mapped row.
  ///
  /// It delegates to [query] and then enforces single-result cardinality:
  /// zero rows returns `null` unless [required] is `true`, and more than one row
  /// is always an error. Use it for lookups that are expected to be unique.
  ///
  /// ### Parameters
  /// - [sql]: the query to execute.
  /// - [parameters]: values bound to the statement placeholders; empty by
  ///   default.
  /// - [rowMapper]: the mapper applied to the matching row; required.
  /// - [required]: when `true`, a missing row is an error instead of `null`;
  ///   defaults to `false`.
  ///
  /// ### Returns
  /// The single mapped row, or `null` when none matched and [required] is
  /// `false`.
  ///
  /// ### Throws
  /// - [EmptyResultDataAccessException] when no row matches and [required] is
  ///   `true`.
  /// - [IncorrectResultSizeDataAccessException] when more than one row matches.
  ///
  /// ### See Also
  /// - [query]
  /// {@endtemplate}
  Future<T?> queryForObject<T>(
    String sql, {
    List<Object?> parameters = const [],
    required RowMapper<T> rowMapper,
    bool required = false,
  }) async {
    final rows = await query(sql, parameters: parameters, rowMapper: rowMapper);
    if (rows.isEmpty) {
      if (required) throw EmptyResultDataAccessException('Expected one row but got none for "$sql"');
      return null;
    }
    if (rows.length > 1) {
      throw IncorrectResultSizeDataAccessException(
        'Expected one row but got ${rows.length} for "$sql"',
        1,
        rows.length,
      );
    }
    return rows.single;
  }

  /// {@template jetleaf_database_template_query_for_list}
  /// Executes [sql] and returns the raw rows.
  ///
  /// Unlike [query] it applies no mapper, so each element is the driver's own
  /// column-name to value map. Use it for ad-hoc inspection or when the caller
  /// wants to build objects itself. An empty result yields an empty list.
  ///
  /// ### Parameters
  /// - [sql]: the query to execute.
  /// - [parameters]: values bound to the statement placeholders; empty by
  ///   default.
  ///
  /// ### Returns
  /// The rows as maps keyed by column name, in driver order.
  ///
  /// ### See Also
  /// - [query]
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> queryForList(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    final result = await runStatement(sql, (client) => client.query(sql, parameters: parameters));
    return result.getRows();
  }

  /// {@template jetleaf_database_template_update}
  /// Executes a mutation and returns the affected row count.
  ///
  /// It runs [sql] through [runStatement] and forwards to the client's
  /// `execute`, so `INSERT`, `UPDATE`, `DELETE` and DDL statements share the
  /// same translation boundary. The count is whatever the driver reports.
  ///
  /// ### Parameters
  /// - [sql]: the mutation or DDL statement.
  /// - [parameters]: values bound to the statement placeholders; empty by
  ///   default.
  ///
  /// ### Returns
  /// The number of affected rows reported by the driver.
  ///
  /// ### See Also
  /// - [execute]
  /// {@endtemplate}
  Future<int> update(String sql, {List<Object?> parameters = const []}) =>
      runStatement(sql, (client) => client.execute(sql, parameters: parameters));

  /// {@template jetleaf_database_template_execute}
  /// Executes a statement and discards the affected row count.
  ///
  /// It is [update] with a `void` result, for callers that only care whether
  /// the statement succeeded. Errors are still translated by [runStatement].
  ///
  /// ### Parameters
  /// - [sql]: the statement to execute.
  /// - [parameters]: values bound to the statement placeholders; empty by
  ///   default.
  ///
  /// ### See Also
  /// - [update]
  /// {@endtemplate}
  Future<void> execute(String sql, {List<Object?> parameters = const []}) async {
    await update(sql, parameters: parameters);
  }

  @override
  List<Object?> equalizedProperties() => [_client, _translator];
}
