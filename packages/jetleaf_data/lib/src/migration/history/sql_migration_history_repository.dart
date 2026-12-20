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

import '../../dialect/sql_dialect.dart';
import '../../driver/database_client.dart';
import 'migration_history_repository.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_sql_migration_history_repository}
/// SQL-backed [MigrationHistoryRepository].
///
/// The history table is created with the original four columns
/// (`version`, `description`, `checksum`, `applied_at`) and then extended
/// best-effort with `type`, `installed_by`, `execution_time`, and `success`.
/// Older tables keep working: columns are detected at startup and reads
/// tolerate their absence.
/// {@endtemplate}
final class SqlMigrationHistoryRepository implements MigrationHistoryRepository {
  /// Reflective [Class] handle for [SqlMigrationHistoryRepository].
  static final Class<SqlMigrationHistoryRepository> CLASS = Class<SqlMigrationHistoryRepository>(null, PackageNames.DATA);
  /// Extended columns added to legacy history tables.
  static const List<String> EXTENDED_COLUMNS = ['type', 'installed_by', 'execution_time', 'success'];

  final DatabaseClient _client;
  final SqlDialect _dialect;
  final String _tableName;
  final String? _schema;
  final Log _logger = LogFactory.getLog('migrationHistory');

  Set<String> _columns = {'version', 'description', 'checksum', 'applied_at'};

  /// {@macro jetleaf_sql_migration_history_repository}
  SqlMigrationHistoryRepository({
    required DatabaseClient client,
    required SqlDialect dialect,
    String tableName = 'jetleaf_schema_migrations',
    String? schema,
  })  : _client = client,
        _dialect = dialect,
        _tableName = tableName,
        _schema = schema;

  /// Returns the escaped (and optionally schema-qualified) history table name.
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
