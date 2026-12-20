import 'package:jetleaf_core/lang.dart';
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

import '../../dialect/sql_dialect.dart';
import '../../driver/database_client.dart';
import 'migration_lock_manager.dart';

/// {@template jetleaf_table_migration_lock_manager}
/// [MigrationLockManager] backed by a single-row lock table.
///
/// A stale lock (older than [lockTimeout]) is reclaimed automatically, so a
/// crashed instance cannot block migrations forever.
/// {@endtemplate}
final class TableMigrationLockManager implements MigrationLockManager {
  /// Reflective [Class] handle for [TableMigrationLockManager].
  static final Class<TableMigrationLockManager> CLASS = Class<TableMigrationLockManager>(null, PackageNames.DATA);
  static const String DEFAULT_TABLE = 'jetleaf_migration_lock';
  static const String DEFAULT_LOCK_NAME = 'MIGRATION';

  final DatabaseClient _client;
  final SqlDialect _dialect;
  final String _tableName;
  final String _lockName;
  final String _lockedBy;
  final Duration _lockTimeout;
  final String? _schema;

  bool _locked = false;

  /// {@macro jetleaf_table_migration_lock_manager}
  TableMigrationLockManager({
    required DatabaseClient client,
    required SqlDialect dialect,
    String tableName = DEFAULT_TABLE,
    String lockName = DEFAULT_LOCK_NAME,
    String lockedBy = 'jetleaf',
    Duration lockTimeout = const Duration(minutes: 30),
    String? schema,
  })  : _client = client,
        _dialect = dialect,
        _tableName = tableName,
        _lockName = lockName,
        _lockedBy = lockedBy,
        _lockTimeout = lockTimeout,
        _schema = schema;

  String get _table {
    final table = _dialect.escapeIdentifier(_tableName);
    final schema = _schema;
    return schema == null || schema.isEmpty ? table : '${_dialect.escapeIdentifier(schema)}.$table';
  }

  String _placeholder(int position) =>
      _dialect.getParameterStyle() == SqlParameterStyle.dollarNumbered ? '\$${position + 1}' : '?';

  Future<void> _ensureTable() async {
    await _client.execute('''
CREATE TABLE IF NOT EXISTS $_table (
  lock_name VARCHAR(255) PRIMARY KEY,
  locked_at TEXT NOT NULL,
  locked_by VARCHAR(255)
)''');
  }

  @override
  Future<bool> acquireLock() async {
    if (_locked) return true;

    await _ensureTable();

    final now = DateTime.now().toUtc();
    try {
      await _client.execute(
        'INSERT INTO $_table (lock_name, locked_at, locked_by) VALUES (${_placeholder(0)}, ${_placeholder(1)}, ${_placeholder(2)})',
        parameters: [_lockName, now.toIso8601String(), _lockedBy],
      );
      _locked = true;
      return true;
    } on Object {
      final result = await _client.query(
        'SELECT locked_at FROM $_table WHERE lock_name = ${_placeholder(0)}',
        parameters: [_lockName],
      );
      final row = result.getFirst();
      final lockedAt = row != null ? DateTime.tryParse(row['locked_at']?.toString() ?? '') : null;

      if (lockedAt != null && now.difference(lockedAt) > _lockTimeout) {
        await _client.execute(
          'DELETE FROM $_table WHERE lock_name = ${_placeholder(0)}',
          parameters: [_lockName],
        );
        return acquireLock();
      }

      return false;
    }
  }

  @override
  Future<void> releaseLock() async {
    if (!_locked) return;
    await _client.execute(
      'DELETE FROM $_table WHERE lock_name = ${_placeholder(0)}',
      parameters: [_lockName],
    );
    _locked = false;
  }

  @override
  bool isLocked() => _locked;
}
