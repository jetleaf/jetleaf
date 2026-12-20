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

import '../../dialect/base/sql_dialect.dart';
import '../../driver/client/database_client.dart';
import './migration_lock_manager.dart';

/// {@template jetleaf_table_migration_lock_manager}
/// [MigrationLockManager] backed by a single-row lock table.
///
/// The lock is a row keyed by [DEFAULT_LOCK_NAME] (or the configured lock
/// name): acquiring inserts it, releasing deletes it. Because the row is shared
/// through the database, every instance that points at the same table and lock
/// name competes for the same lock, across processes and hosts. Acquisition
/// never waits: it either inserts the row or reports `false`, and the engine
/// retries.
///
/// A stale lock, older than the configured timeout, is reclaimed
/// automatically, so a crashed instance cannot block migrations forever.
/// Reclamation is age-based and does not verify that the previous owner is
/// gone.
///
/// The migration initializer creates one for every SQL dialect, passing the
/// database client and the configured schema, so the lock table lives next to
/// the schema-history table.
///
/// ### Contract and invariants
/// - The lock table is created lazily on the first [acquireLock] call.
/// - [releaseLock] only deletes the row when this instance holds the lock.
/// - Reclaiming a stale lock deletes the row and retries the acquisition.
///
/// ### See Also
/// - [MigrationLockManager]
/// - [SqlDialect]
/// - [DatabaseClient]
/// - [SqlParameterStyle]
/// {@endtemplate}
final class TableMigrationLockManager implements MigrationLockManager {
  /// {@template jetleaf_table_migration_lock_manager_class}
  /// Reflective [Class] handle for [TableMigrationLockManager].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs the runtime
  /// type with the package name [PackageNames.DATA] so the pod registry can
  /// compare and look up types with `Class<T>()` instead of `dart:mirrors`.
  /// {@endtemplate}
  static final Class<TableMigrationLockManager> CLASS = Class<TableMigrationLockManager>(null, PackageNames.DATA);
  /// {@template jetleaf_table_migration_lock_manager_default_table}
  /// The default name of the lock table, `'jetleaf_migration_lock'`.
  ///
  /// Used when the constructor receives no `tableName`. Instances must share
  /// it to contend for the same lock. It is independent of the schema-history
  /// table, so cleaning the history does not drop the lock.
  /// {@endtemplate}
  static const String DEFAULT_TABLE = 'jetleaf_migration_lock';
  /// {@template jetleaf_table_migration_lock_manager_default_lock_name}
  /// The default primary-key value of the lock row, `'MIGRATION'`.
  ///
  /// Used when the constructor receives no `lockName`. Several independent
  /// lock rows can live in the same table, distinguished by this value;
  /// instances that use different lock names do not exclude each other.
  /// {@endtemplate}
  static const String DEFAULT_LOCK_NAME = 'MIGRATION';

  /// {@template jetleaf_table_migration_lock_manager_client}
  /// The client that runs the lock statements.
  ///
  /// It must target the database that holds the lock table, and every instance
  /// competing for the lock must reach the same one. The DDL that creates the
  /// table and the insert, select and delete statements all go through it.
  /// {@endtemplate}
  final DatabaseClient _client;
  /// {@template jetleaf_table_migration_lock_manager_dialect}
  /// The dialect used to quote identifiers and choose the placeholder style.
  ///
  /// [_table] calls its `escapeIdentifier`, and [_placeholder] reads its
  /// [SqlParameterStyle] through `getParameterStyle`, so the same statements
  /// work on engines with different quoting and parameter conventions.
  /// {@endtemplate}
  final SqlDialect _dialect;
  /// {@template jetleaf_table_migration_lock_manager_table_name}
  /// The unqualified name of the lock table.
  ///
  /// It is escaped by [_table] on every use and defaults to [DEFAULT_TABLE].
  /// It is not validated, so a name that needs quoting (mixed case, reserved
  /// words) is still safe as long as the dialect escapes it correctly.
  /// {@endtemplate}
  final String _tableName;
  /// {@template jetleaf_table_migration_lock_manager_lock_name}
  /// The primary key of the lock row.
  ///
  /// Instances that share a table must also share this name to compete for the
  /// same lock. It defaults to [DEFAULT_LOCK_NAME], is written to the
  /// `lock_name` column, and is the value every select and delete filters on.
  /// {@endtemplate}
  final String _lockName;
  /// {@template jetleaf_table_migration_lock_manager_locked_by}
  /// The principal recorded in the `locked_by` column.
  ///
  /// It identifies the owner of the row for diagnostics; acquisition and
  /// reclamation never check it, so a stale row can be reclaimed regardless of
  /// which principal wrote it. Defaults to `'jetleaf'`.
  /// {@endtemplate}
  final String _lockedBy;
  /// {@template jetleaf_table_migration_lock_manager_lock_timeout}
  /// How old a lock row may be before another instance may reclaim it.
  ///
  /// The age is measured between the caller's clock (`DateTime.now()` at
  /// acquisition time) and the `locked_at` timestamp written by [acquireLock],
  /// so clock skew between instances affects when a lock is considered stale.
  /// Defaults to 30 minutes. It only matters when a row already exists and the
  /// insert failed.
  /// {@endtemplate}
  final Duration _lockTimeout;
  /// {@template jetleaf_table_migration_lock_manager_schema}
  /// The schema that qualifies the lock table, if any.
  ///
  /// When `null` or empty, the table is referenced without a schema and the
  /// database's default schema applies. [_table] escapes and prepends it
  /// otherwise.
  /// {@endtemplate}
  final String? _schema;

  /// {@template jetleaf_table_migration_lock_manager_locked}
  /// Whether this instance currently believes it holds the lock.
  ///
  /// Set by [acquireLock] and cleared by [releaseLock]; it is never re-read
  /// from the table. It keeps [acquireLock] from repeating the DDL and the
  /// insert, and keeps [releaseLock] from deleting a row when nothing was
  /// acquired. It starts as `false` and is not shared with other instances.
  /// {@endtemplate}
  bool _locked = false;

  /// {@template jetleaf_table_migration_lock_manager_constructor}
  /// Creates a table-backed lock manager.
  ///
  /// Nothing touches the database here: the lock table is created on the first
  /// [acquireLock]. The arguments are stored as given and not validated.
  ///
  /// ### Parameters
  /// - [client]: the database client used for the lock statements.
  /// - [dialect]: the SQL dialect used to quote identifiers and choose the
  ///   placeholder style.
  /// - [tableName]: the lock table; defaults to [DEFAULT_TABLE].
  /// - [lockName]: the primary key of the lock row; defaults to
  ///   [DEFAULT_LOCK_NAME].
  /// - [lockedBy]: the owner recorded in the row; defaults to `'jetleaf'`.
  /// - [lockTimeout]: how old a row may be before it is reclaimed; defaults to
  ///   30 minutes.
  /// - [schema]: an optional schema that qualifies the table.
  ///
  /// ### Example
  /// ```dart
  /// final lock = TableMigrationLockManager(
  ///   client: client,
  ///   dialect: dialect,
  ///   schema: 'app',
  /// );
  /// ```
  /// {@endtemplate}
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

  /// {@template jetleaf_table_migration_lock_manager_table}
  /// The escaped, optionally schema-qualified table reference.
  ///
  /// ### Returns
  /// The escaped table name, prefixed with the escaped schema when [_schema]
  /// is set and non-empty. Every statement in this class interpolates it, so
  /// quoting is applied once here instead of at each call site.
  ///
  /// ### Notes
  /// An empty schema string is treated like `null`: no prefix is added.
  /// {@endtemplate}
  String get _table {
    final table = _dialect.escapeIdentifier(_tableName);
    final schema = _schema;
    return schema == null || schema.isEmpty ? table : '${_dialect.escapeIdentifier(schema)}.$table';
  }

  /// {@template jetleaf_table_migration_lock_manager_placeholder}
  /// Returns the placeholder for the parameter at [position].
  ///
  /// ### Parameters
  /// - [position]: the zero-based parameter index.
  ///
  /// ### Returns
  /// `$<position + 1>` for dialects that use
  /// [SqlParameterStyle.dollarNumbered], and `?` otherwise. Positional styles
  /// ignore [position] because parameters are bound in order.
  ///
  /// ### Notes
  /// Every statement builds its placeholders through this helper, so a
  /// dialect only has to report its style correctly.
  /// {@endtemplate}
  String _placeholder(int position) =>
      _dialect.getParameterStyle() == SqlParameterStyle.dollarNumbered ? '\$${position + 1}' : '?';

  /// {@template jetleaf_table_migration_lock_manager_ensure_table}
  /// Creates the lock table if it does not exist.
  ///
  /// ### Behavior
  /// Runs `CREATE TABLE IF NOT EXISTS` against [_client] with three columns:
  /// `lock_name` (primary key), `locked_at` and `locked_by`. It is called at
  /// the start of every [acquireLock] call that is not already locked, so the
  /// first acquisition pays the DDL cost and later ones are a no-op on engines
  /// that support the `IF NOT EXISTS` clause.
  ///
  /// ### Notes
  /// The table has no schema prefix beyond [_table]. A DDL failure (missing
  /// permissions, unknown schema) propagates out of [acquireLock] instead of
  /// being reported as `false`.
  /// {@endtemplate}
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
