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

import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_core/lang.dart';

import '../../dialect/base/sql_dialect.dart';
import '../../driver/client/database_client.dart';
import './migration_history_repository.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_sql_migration_history_repository}
/// SQL-backed [MigrationHistoryRepository].
///
/// It stores the schema history in a single relational table. The table is
/// created with the original four columns (`version`, `description`,
/// `checksum`, `applied_at`) and then extended best-effort with `type`,
/// `installed_by`, `execution_time`, and `success`. Older tables keep working:
/// columns are detected at startup and reads tolerate their absence, while
/// writes emit only the columns that exist.
///
/// Every statement is rendered through the configured [SqlDialect], so
/// identifier quoting and placeholder style follow the target engine, and
/// executed through the [DatabaseClient].
///
/// ### Contract and invariants
/// - `version` is the primary key of the table.
/// - The first four columns keep their historical order so older tooling can
///   read them positionally.
/// - A failed row is stored with `success = false`.
///
/// ### Notes
/// Column detection happens in [ensureInitialized]. Until it runs, only the
/// four base columns are assumed, so writes skip the extended ones.
///
/// ### See Also
/// - [MigrationHistoryRepository]
/// - [SqlDialect]
/// - [AppliedMigration]
/// {@endtemplate}
final class SqlMigrationHistoryRepository implements MigrationHistoryRepository {
  /// {@template jetleaf_sql_migration_history_repository_class}
  /// Reflective [Class] handle for [SqlMigrationHistoryRepository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the package that owns it, so registry lookups and `Class<T>()`
  /// comparisons work without mirrors.
  ///
  /// ### See Also
  /// - [MigrationHistoryRepository]
  /// {@endtemplate}
  static final Class<SqlMigrationHistoryRepository> CLASS = Class<SqlMigrationHistoryRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_sql_migration_history_repository_extended_columns}
  /// The optional columns added to history tables beyond the original four.
  ///
  /// They are appended after `version`, `description`, `checksum` and
  /// `applied_at` so older tooling keeps reading the first positions as those
  /// fields. [ensureInitialized] tries to add each one with
  /// `ALTER TABLE ... ADD COLUMN` and ignores the error when it already exists,
  /// then records which ones are really present in [_columns]. [_insert] uses
  /// the same order for its bind values.
  /// {@endtemplate}
  static const List<String> EXTENDED_COLUMNS = ['type', 'installed_by', 'execution_time', 'success'];

  /// {@template jetleaf_sql_migration_history_repository_client}
  /// The client that executes every history statement.
  ///
  /// It is supplied to the constructor and never replaced. All DDL and DML,
  /// including table creation, column inspection and row queries, goes through
  /// its [DatabaseClient.execute] and [DatabaseClient.query] methods.
  /// {@endtemplate}
  final DatabaseClient _client;

  /// {@template jetleaf_sql_migration_history_repository_dialect}
  /// The dialect used to escape identifiers and choose the placeholder style.
  ///
  /// It decides how [getTableName] quotes the table and schema, and whether
  /// [_placeholder] renders `?` or `$n`. It must match the database behind
  /// [_client].
  /// {@endtemplate}
  final SqlDialect _dialect;

  /// {@template jetleaf_sql_migration_history_repository_table_name}
  /// The unescaped history table name.
  ///
  /// It is stored exactly as configured and only escaped when [getTableName]
  /// renders it. The default is `jetleaf_schema_migrations`.
  /// {@endtemplate}
  final String _tableName;

  /// {@template jetleaf_sql_migration_history_repository_schema}
  /// The optional schema that qualifies the history table.
  ///
  /// When it is `null` or empty, [getTableName] returns the bare table name.
  /// Otherwise the schema is escaped and prepended with a dot. It is not
  /// created by this repository.
  /// {@endtemplate}
  final String? _schema;

  /// {@template jetleaf_sql_migration_history_repository_logger}
  /// Logger for best-effort schema inspection failures.
  ///
  /// Adding an extended column or reading the table's columns can fail on
  /// engines with limited DDL or permissions. Those failures are traced here
  /// instead of aborting initialization, so the repository keeps the base
  /// column set.
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog('migrationHistory');

  /// {@template jetleaf_sql_migration_history_repository_columns}
  /// The columns known to exist in the history table.
  ///
  /// Starts as the original four and is widened in [ensureInitialized] after
  /// the table is created and inspected. Names are lowercase. [_insert] emits
  /// only columns in this set, which is how a legacy table keeps working
  /// without the extended fields.
  /// {@endtemplate}
  Set<String> _columns = {'version', 'description', 'checksum', 'applied_at'};

  /// {@template jetleaf_sql_migration_history_repository_constructor}
  /// Creates a SQL history repository.
  ///
  /// The constructor only stores its arguments; it does not touch the
  /// database. Call [ensureInitialized] before the first read or write so the
  /// table exists and [_columns] reflects its real shape.
  ///
  /// ### Parameters
  /// - [client]: the client that executes history statements.
  /// - [dialect]: the SQL dialect used to escape identifiers and render
  ///   placeholders. It must match [client]'s database.
  /// - [tableName]: the history table name; defaults to
  ///   `jetleaf_schema_migrations`.
  /// - [schema]: an optional schema that qualifies the table. It must already
  ///   exist.
  ///
  /// ### Example
  /// ```dart
  /// final repository = SqlMigrationHistoryRepository(
  ///   client: client,
  ///   dialect: PostgresDialect(),
  /// );
  /// await repository.ensureInitialized();
  /// ```
  /// {@endtemplate}
  SqlMigrationHistoryRepository({
    required DatabaseClient client,
    required SqlDialect dialect,
    String tableName = 'jetleaf_schema_migrations',
    String? schema,
  })  : _client = client,
        _dialect = dialect,
        _tableName = tableName,
        _schema = schema;

  /// {@template jetleaf_sql_migration_history_repository_get_table_name}
  /// Returns the escaped, optionally schema-qualified history table name.
  ///
  /// It is the single place where the configured names become SQL. Every
  /// statement in this class interpolates this value, so quoting stays
  /// consistent and a schema, when present, applies everywhere.
  ///
  /// ### Returns
  /// The escaped table name, prefixed with the escaped schema and a dot when a
  /// non-empty schema was configured. An empty schema string is treated like
  /// `null`.
  ///
  /// ### Example
  /// ```dart
  /// // schema: 'public', table: 'history'
  /// // → "public"."history"
  /// ```
  /// {@endtemplate}
  String getTableName() {
    final table = _dialect.escapeIdentifier(_tableName);
    final schema = _schema;
    return schema == null || schema.isEmpty ? table : '${_dialect.escapeIdentifier(schema)}.$table';
  }

  @override
  Future<void> ensureInitialized() async {
    final table = getTableName();
    await _client.execute('''
CREATE TABLE IF NOT EXISTS $table (
  version VARCHAR(255) PRIMARY KEY,
  description VARCHAR(1024),
  checksum VARCHAR(64) NOT NULL,
  applied_at TEXT NOT NULL
)''');

    for (final column in EXTENDED_COLUMNS) {
      final definition = switch (column) {
        'type' => 'VARCHAR(32)',
        'installed_by' => 'VARCHAR(255)',
        'execution_time' => 'INTEGER',
        'success' => 'BOOLEAN',
        _ => 'VARCHAR(255)',
      };
      try {
        await _client.execute('ALTER TABLE $table ADD COLUMN $column $definition');
      } on Object catch (error) {
        _logger.trace('History column "$column" already present or unavailable: $error');
      }
    }

    try {
      final result = await _client.query('SELECT * FROM $table');
      final first = result.getFirst();
      if (first != null) {
        final existing = first.keys.map((key) => key.toLowerCase()).toSet();
        _columns = {
          'version',
          'description',
          'checksum',
          'applied_at',
          for (final column in EXTENDED_COLUMNS)
            if (existing.contains(column)) column,
        };
      } else {
        _columns = {'version', 'description', 'checksum', 'applied_at', ...EXTENDED_COLUMNS};
      }
    } on Object catch (error) {
      _logger.trace('Could not inspect history columns, keeping the base set: $error');
    }
  }

  @override
  Future<bool> exists() async {
    try {
      await _client.query('SELECT version FROM ${getTableName()} LIMIT 1');
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<List<AppliedMigration>> findAll() async {
    final result = await _client.query('SELECT * FROM ${getTableName()}');
    final rows = result.getRows().map(_fromRow).toList();

    rows.sort((left, right) {
      final leftTime = left.getInstalledOn();
      final rightTime = right.getInstalledOn();
      if (leftTime == null || rightTime == null) return 0;
      return leftTime.compareTo(rightTime);
    });

    return rows;
  }

  /// {@template jetleaf_sql_migration_history_repository_from_row}
  /// Rebuilds an [AppliedMigration] from a history row.
  ///
  /// Drivers do not agree on how booleans and numbers come back, so the row is
  /// read defensively. `success` accepts every shape:
  ///
  /// | Value | Success |
  /// | --- | --- |
  /// | `null` | `true` |
  /// | boolean | as-is |
  /// | number | `true` when non-zero |
  /// | other | `false` only for `'false'` (case-insensitive) or `'0'` |
  ///
  /// Missing `type`, `installed_by`, `execution_time` and `applied_at` fall
  /// back to a [MigrationType.versioned] type, an empty principal, `0` and
  /// `null`. `applied_at` is preferred over `installed_on`, and an
  /// unparseable timestamp becomes `null` instead of throwing.
  ///
  /// ### Parameters
  /// - [row]: one row returned by the history query.
  ///
  /// ### Returns
  /// The history row represented by [row], with defaults applied.
  ///
  /// ### Throws
  /// A `MigrationException` when a non-null `type` is not a known
  /// [MigrationType]; [MigrationType.parse] rejects unknown values.
  ///
  /// ### See Also
  /// - [_insert]
  /// {@endtemplate}
  AppliedMigration _fromRow(Map<String, Object?> row) {
    final successValue = row['success'];
    final success = switch (successValue) {
      null => true,
      bool value => value,
      num value => value != 0,
      _ => successValue.toString().toLowerCase() != 'false' && successValue.toString() != '0',
    };

    final typeValue = row['type']?.toString();
    final installedAt = row['applied_at'] ?? row['installed_on'];

    return AppliedMigration(
      version: row['version']?.toString() ?? '',
      description: row['description']?.toString(),
      type: typeValue != null ? MigrationType.parse(typeValue) : MigrationType.versioned,
      checksum: row['checksum']?.toString() ?? '',
      installedBy: row['installed_by']?.toString() ?? '',
      installedOn: installedAt != null ? DateTime.tryParse(installedAt.toString()) : null,
      executionTime: int.tryParse(row['execution_time']?.toString() ?? '') ?? 0,
      success: success,
    );
  }

  @override
  Future<void> recordApplied(AppliedMigration migration) => _insert(migration);

  @override
  Future<void> recordFailed(AppliedMigration migration) => _insert(migration, forceFailed: true);

  /// {@template jetleaf_sql_migration_history_repository_insert}
  /// Inserts one history row, writing only the columns the table has.
  ///
  /// It builds every candidate value, then filters the ordered column list
  /// against [_columns]. On a legacy table with only the original four
  /// columns, the extended values are silently dropped; on a modern table all
  /// eight are written. Columns are emitted in the historical order
  /// (`version`, `description`, `checksum`, `applied_at`, then the extended
  /// ones) so older readers keep interpreting the first four bind values
  /// correctly.
  ///
  /// A missing installation time is stored as the current UTC time, and
  /// `applied_at` is always an ISO-8601 string. Placeholders come from
  /// [_placeholder], so the statement works with both supported parameter
  /// styles.
  ///
  /// ### Parameters
  /// - [migration]: the row to store.
  /// - [forceFailed]: when `true`, writes `success` as `false` regardless of
  ///   the row's flag. [recordFailed] passes it.
  ///
  /// ### Throws
  /// Whatever the client throws. A duplicate `version` violates the primary
  /// key and surfaces as a driver error.
  /// {@endtemplate}
  Future<void> _insert(AppliedMigration migration, {bool forceFailed = false}) async {
    final values = <String, Object?>{
      'version': migration.getVersion(),
      'description': migration.getDescription(),
      'checksum': migration.getChecksum(),
      'applied_at': (migration.getInstalledOn() ?? DateTime.now().toUtc()).toIso8601String(),
      'type': migration.getType().name,
      'installed_by': migration.getInstalledBy(),
      'execution_time': migration.getExecutionTime(),
      'success': forceFailed ? false : migration.isSuccess(),
    };

    // Preserve the historical column order so older tooling keeps reading the
    // first four parameters as version/description/checksum/applied_at.
    final ordered = ['version', 'description', 'checksum', 'applied_at', ...EXTENDED_COLUMNS];
    final columns = ordered.where(_columns.contains).toList(growable: false);
    final placeholders = [
      for (var i = 0; i < columns.length; i++) _placeholder(i),
    ].join(', ');

    await _client.execute(
      'INSERT INTO ${getTableName()} (${columns.join(', ')}) VALUES ($placeholders)',
      parameters: [for (final column in columns) values[column]],
    );
  }

  /// {@template jetleaf_sql_migration_history_repository_placeholder}
  /// Renders the bind placeholder for the [position]-th parameter.
  ///
  /// The dialect decides the syntax: question-mark dialects use `?`, while
  /// dollar-numbered dialects use a 1-based `$n`. The caller passes a
  /// zero-based position, so position `0` becomes `$1`.
  ///
  /// ### Parameters
  /// - [position]: zero-based parameter position.
  ///
  /// ### Returns
  /// `?` for [SqlParameterStyle.questionMark] dialects, or a 1-based `$n` for
  /// [SqlParameterStyle.dollarNumbered] ones.
  /// {@endtemplate}
  String _placeholder(int position) =>
      _dialect.getParameterStyle() == SqlParameterStyle.dollarNumbered ? '\$${position + 1}' : '?';

  @override
  Future<void> remove(String version) async {
    await _client.execute(
      'DELETE FROM ${getTableName()} WHERE version = ${_placeholder(0)}',
      parameters: [version],
    );
  }

  @override
  Future<void> updateChecksum(String version, String checksum) async {
    await _client.execute(
      'UPDATE ${getTableName()} SET checksum = ${_placeholder(0)} WHERE version = ${_placeholder(1)}',
      parameters: [checksum, version],
    );
  }

  @override
  Future<void> drop() async {
    await _client.execute('DROP TABLE IF EXISTS ${getTableName()}');
  }
}
