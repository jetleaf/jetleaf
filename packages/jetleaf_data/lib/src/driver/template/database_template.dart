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
/// parameter binding, row mapping, and exception translation.
///
/// The analogue of Spring's `JdbcTemplate`, without the JDBC coupling.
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
/// {@endtemplate}
final class DatabaseTemplate with EqualsAndHashCode {
  /// Reflective [Class] handle for [DatabaseTemplate].
  static final Class<DatabaseTemplate> CLASS = Class<DatabaseTemplate>(null, PackageNames.DATA);

  final DatabaseClient _client;
  final DatabaseExceptionTranslator _translator;

  /// {@macro jetleaf_database_template}
  DatabaseTemplate(
    this._client, {
    DatabaseExceptionTranslator? translator,
  }) : _translator = translator ?? const DefaultDatabaseExceptionTranslator();

  /// Returns the underlying client.
  DatabaseClient getClient() => _client;

  /// Returns the exception translator.
  DatabaseExceptionTranslator getTranslator() => _translator;

  /// Runs [action], translating any driver error.
  Future<T> run<T>(Future<T> Function(DatabaseClient client) action) async {
    try {
      return await action(_client);
    } on Object catch (error) {
      throw _translator.translate(error);
    }
  }

  /// Runs [action] inside [sql]'s error context, translating any driver error.
  Future<T> runStatement<T>(String sql, Future<T> Function(DatabaseClient client) action) async {
    try {
      return await action(_client);
    } on Object catch (error) {
      throw _translator.translate(error, sql: sql);
    }
  }

  /// Executes [sql] and maps each row with [rowMapper].
  Future<List<T>> query<T>(
    String sql, {
    List<Object?> parameters = const [],
    required RowMapper<T> rowMapper,
  }) async {
    final result = await runStatement(sql, (client) => client.query(sql, parameters: parameters));
    return [for (final row in result.getRows()) rowMapper.mapRow(row)];
  }

  /// Executes [sql] and returns at most one mapped row.
  ///
  /// Throws [IncorrectResultSizeDataAccessException] when more than one row is
  /// returned, and [EmptyResultDataAccessException] when [required] is `true`
  /// and no row matches.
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

  /// Executes [sql] and returns the raw rows.
  Future<List<Map<String, Object?>>> queryForList(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    final result = await runStatement(sql, (client) => client.query(sql, parameters: parameters));
    return result.getRows();
  }

  /// Executes a mutation and returns the affected row count.
  Future<int> update(String sql, {List<Object?> parameters = const []}) =>
      runStatement(sql, (client) => client.execute(sql, parameters: parameters));

  /// Executes a statement and discards the affected row count.
  Future<void> execute(String sql, {List<Object?> parameters = const []}) async {
    await update(sql, parameters: parameters);
  }

  @override
  List<Object?> equalizedProperties() => [_client, _translator];
}
