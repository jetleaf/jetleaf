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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../driver/query_result.dart';
import 'migration_models.dart';
import 'migration_version.dart';

/// {@template jetleaf_migration_operations}
/// Execution context passed to [Migration.up] and [Migration.down] for running
/// schema DDL, data evolution statements, and document-store operations.
///
/// The context is supplied by the migration engine, so migrations stay
/// driver-agnostic: relational migrations use [execute] and [query], document
/// migrations use the document methods.
/// {@endtemplate}
abstract interface class MigrationOperations {
  /// Reflective [Class] handle for [MigrationOperations].
  static final Class<MigrationOperations> CLASS = Class<MigrationOperations>(null, PackageNames.DATA);

  /// Executes a raw SQL or DDL statement against the target database.
  Future<void> execute(String sql, {List<Object?> parameters = const []});

  /// Executes a read statement and returns its result set.
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []});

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
}

/// {@template jetleaf_migration}
/// Abstract base class for a versioned, checksum-verified schema migration.
///
/// Subclass it (or use [SqlMigration]) to supply your own migrations. Every
/// migration is discovered by the engine and can be overridden with a custom
/// implementation of the engine SPI.
///
/// ### Usage Example
/// ```dart
/// final class AddUserEmailIndex extends Migration {
///   const AddUserEmailIndex();
///
///   @override
///   MigrationVersion getVersion() =>
///       MigrationVersion.parse('V3__add_unique_index');
///
///   @override
///   Future<void> up(MigrationOperations operations) async {
///     await operations.execute(
///       'CREATE UNIQUE INDEX idx_users_email ON users (email)',
///     );
///   }
/// }
/// ```
///
/// ### See Also
/// - [SqlMigration]
/// - [MigrationVersion]
/// - [MigrationOperations]
/// - `MigrationRunner`
/// {@endtemplate}
abstract class Migration with EqualsAndHashCode {
  /// Reflective [Class] handle for [Migration].
  static final Class<Migration> CLASS = Class<Migration>(null, PackageNames.DATA);

  /// {@macro jetleaf_migration}
  const Migration();

  /// Returns the [MigrationVersion] of this migration.
  MigrationVersion getVersion();

  /// Applies this migration using [operations].
  Future<void> up(MigrationOperations operations);

  /// Reverses this migration using [operations].
  ///
  /// The default implementation reports that the migration is not reversible;
  /// override it (or use an `U`-prefixed SQL migration) to support undo.
  Future<void> down(MigrationOperations operations) async {
    throw MigrationException(
      'Migration ${getId()} is not reversible — override down() or supply an undo migration',
    );
  }

  /// Returns the kind of migration.
  MigrationType getType() => MigrationType.versioned;

  /// Returns the stable identity used in the history table.
  ///
  /// Versioned migrations are keyed by their dotted version. Repeatable
  /// migrations are keyed by their description, since they carry no version.
  String getId() {
    if (getType() == MigrationType.repeatable) {
      return getVersion().getDescription() ?? runtimeType.toString();
    }
    return getVersion().getValue();
  }

  /// Returns the human-readable description, defaulting to the runtime type.
  String getDescription() => getVersion().getDescription() ?? runtimeType.toString();

  /// Returns the ordered payload hashed to detect post-application drift.
  ///
  /// Override this to include the content of a custom migration, or override
  /// `getChecksum` through a custom `MigrationChecksum` strategy.
  List<String> checksumPayload() => [getType().name, getId(), runtimeType.toString()];

  /// Returns `true` if this migration may run more than once.
  bool isRepeatable() => getType() == MigrationType.repeatable;

  @override
  List<Object?> equalizedProperties() => [getVersion(), runtimeType];
}

/// {@template jetleaf_sql_migration}
/// Concrete [Migration] implementation backed by an ordered list of SQL
/// statements.
/// {@endtemplate}
final class SqlMigration extends Migration {
  /// Reflective [Class] handle for [SqlMigration].
  static final Class<SqlMigration> CLASS = Class<SqlMigration>(null, PackageNames.DATA);

  final MigrationVersion _version;
  final List<String> _statements;
  final List<String> _undoStatements;
  final MigrationType _type;

  /// {@macro jetleaf_sql_migration}
  const SqlMigration(
    this._version,
    this._statements, {
    List<String> undoStatements = const [],
    MigrationType type = MigrationType.versioned,
  })  : _undoStatements = undoStatements,
        _type = type;

  @override
  MigrationVersion getVersion() => _version;

  /// Returns the ordered list of SQL statements executed by this migration.
  List<String> getStatements() => _statements;

  /// Returns the ordered list of SQL statements executed when reversing this
  /// migration.
  List<String> getUndoStatements() => _undoStatements;

  @override
  MigrationType getType() => _type;

  @override
  Future<void> up(MigrationOperations operations) async {
    for (final statement in _statements) {
      await operations.execute(statement);
    }
  }

  @override
  Future<void> down(MigrationOperations operations) async {
    if (_undoStatements.isEmpty) {
      return super.down(operations);
    }
    for (final statement in _undoStatements.reversed) {
      await operations.execute(statement);
    }
  }

  @override
  List<String> checksumPayload() => [
        _type.name,
        getId(),
        ..._statements,
      ];

  @override
  List<Object?> equalizedProperties() => [_version, _statements, _undoStatements, _type];
}
