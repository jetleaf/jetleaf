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

import '../../driver/client/query_result.dart';
import '../../exception/migration_exception.dart';
import './migration_models.dart';
import './migration_version.dart';

/// {@template jetleaf_migration_operations}
/// The execution context passed to [Migration.up] and [Migration.down].
///
/// It lets a migration run schema DDL, data statements and document-store
/// operations without depending on a driver. The migration engine supplies the
/// instance, so migrations stay driver-agnostic: relational migrations use
/// [execute] and [query], document migrations use the document methods.
/// {@endtemplate}
abstract interface class MigrationOperations {
  /// Reflective [Class] handle for [MigrationOperations].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationOperations> CLASS = Class<MigrationOperations>(null, PackageNames.DATA);

  /// Executes a raw SQL or DDL statement against the target database.
  ///
  /// ### Parameters
  /// - [sql]: the statement.
  /// - [parameters]: optional bind values for its placeholders.
  ///
  /// Failures surface as data-access exceptions from the client.
  Future<void> execute(String sql, {List<Object?> parameters = const []});

  /// Executes a read statement and returns its result set.
  ///
  /// ### Parameters
  /// - [sql]: the statement.
  /// - [parameters]: optional bind values.
  ///
  /// ### Returns
  /// A [QueryResult] with the rows, affected count and total.
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []});

  /// Inserts [document] into [collection] and returns the stored document.
  ///
  /// The returned map includes any fields the store generated (for example an
  /// id).
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document);

  /// Updates documents in [collection] matching [filter] with [update].
  ///
  /// ### Returns
  /// The number of updated documents.
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update);

  /// Deletes documents in [collection] matching [filter].
  ///
  /// ### Returns
  /// The number of deleted documents.
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter);

  /// Finds documents in [collection] matching [filter].
  ///
  /// ### Parameters
  /// - [collection]: the collection name.
  /// - [filter]: the query document; `{}` matches everything.
  /// - [sort]: optional sort document.
  /// - [limit]: optional maximum number of documents.
  /// - [skip]: optional number to skip.
  ///
  /// ### Returns
  /// The matching documents as maps.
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
/// ### Contract and invariants
/// - [getVersion] is required and must be stable: it is the identity and the
///   ordering key.
/// - [up] is required; [down] is optional and non-reversible by default.
/// - [getId] derives the history key from the version and the type.
/// - The checksum payload should change when the migration's content changes,
///   or drift goes undetected.
///
/// ### See Also
/// - [SqlMigration]
/// - [MigrationVersion]
/// - [MigrationOperations]
/// - `MigrationRunner`
/// {@endtemplate}
abstract class Migration with EqualsAndHashCode {
  /// Reflective [Class] handle for [Migration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<Migration> CLASS = Class<Migration>(null, PackageNames.DATA);

  /// Creates a migration with no state.
  ///
  /// Subclasses usually add configuration fields and keep a const constructor.
  /// {@macro jetleaf_migration}
  const Migration();

  /// Returns the [MigrationVersion] of this migration.
  ///
  /// It is both the identity and the ordering key. Repeatable migrations carry
  /// a description instead of a numeric version.
  MigrationVersion getVersion();

  /// Applies this migration using [operations].
  ///
  /// Run statements through [operations] so the migration works with any
  /// driver the engine is configured with.
  Future<void> up(MigrationOperations operations);

  /// Reverses this migration using [operations].
  ///
  /// The default implementation reports that the migration is not reversible;
  /// override it (or use an `U`-prefixed SQL migration) to support undo.
  ///
  /// ### Throws
  /// [MigrationException] unless it is overridden.
  Future<void> down(MigrationOperations operations) async {
    throw MigrationException('Migration ${getId()} is not reversible — override down() or supply an undo migration');
  }

  /// Returns the kind of migration.
  ///
  /// Defaults to [MigrationType.versioned]; [SqlMigration] can return another
  /// type.
  MigrationType getType() => MigrationType.versioned;

  /// Returns the stable identity used in the history table.
  ///
  /// | Type | Id |
  /// | --- | --- |
  /// | versioned | The dotted version |
  /// | repeatable | The description (or runtime type) |
  /// | undo | `U<version>` |
  /// | baseline | `B<version>` |
  ///
  /// Undo and baseline are namespaced so they never collide with the forward
  /// migration of the same version.
  String getId() {
    final version = getVersion().getValue();
    return switch (getType()) {
      MigrationType.repeatable => getVersion().getDescription() ?? runtimeType.toString(),
      MigrationType.undo => 'U$version',
      MigrationType.baseline => 'B$version',
      MigrationType.versioned => version,
    };
  }

  /// Returns the human-readable description.
  ///
  /// It uses the version's description when the source provided one, and the
  /// runtime type name otherwise.
  String getDescription() => getVersion().getDescription() ?? runtimeType.toString();

  /// Returns the ordered payload hashed to detect post-application drift.
  ///
  /// The default is the id plus the runtime type, which detects renames but
  /// not changes inside `up()`. Override this to include a custom migration's
  /// content (as [SqlMigration] does with its statements), or replace the
  /// `MigrationChecksum` strategy.
  List<String> checksumPayload() => [getId(), runtimeType.toString()];

  /// Returns `true` if this migration may run more than once.
  ///
  /// True only for [MigrationType.repeatable], which runs again when its
  /// checksum changes.
  bool isRepeatable() => getType() == MigrationType.repeatable;

  /// Returns `true` if this migration should run inside a transaction.
  ///
  /// Override with `false` for statements that cannot run transactionally
  /// (for example PostgreSQL `CREATE INDEX CONCURRENTLY`). Set
  /// `jetleaf.data.migration.mixed` to `true` to force a transaction anyway.
  bool isTransactional() => true;

  @override
  List<Object?> equalizedProperties() => [getVersion(), runtimeType];
}

/// {@template jetleaf_sql_migration}
/// A concrete [Migration] backed by an ordered list of SQL statements.
///
/// Use it for migrations that are pure SQL: the engine executes each statement
/// in order, and an optional undo list reverses them. For anything that needs
/// Dart logic, subclass [Migration] and use [MigrationOperations] directly.
///
/// The checksum payload is the id plus the forward statements, so editing the
/// SQL is detected as drift.
/// {@endtemplate}
final class SqlMigration extends Migration {
  /// Reflective [Class] handle for [SqlMigration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<SqlMigration> CLASS = Class<SqlMigration>(null, PackageNames.DATA);

  /// The migration's version and identity.
  final MigrationVersion _version;

  /// Forward SQL statements, executed in list order.
  final List<String> _statements;

  /// Undo SQL statements, executed in reverse order by `down()`.
  final List<String> _undoStatements;

  /// The migration kind; it affects the id and whether it is repeatable.
  final MigrationType _type;

  /// Creates a SQL migration.
  ///
  /// ### Parameters
  /// - [_version]: the version/identity.
  /// - [_statements]: forward statements, in order.
  /// - [undoStatements]: statements for `down()`, defaults to none.
  /// - [type]: defaults to [MigrationType.versioned].
  ///
  /// The statement lists are stored as given; pass unmodifiable lists if they
  /// must not change.
  ///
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
  ///
  /// They are run in list order by `up()`, and the same list is part of the
  /// checksum payload.
  List<String> getStatements() => _statements;

  /// Returns the ordered list of SQL statements executed when reversing this
  /// migration.
  ///
  /// They are stored in forward order; `down()` executes them reversed. An
  /// empty list makes `down()` fall back to the non-reversible default.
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
    getId(),
    ..._statements,
  ];

  @override
  List<Object?> equalizedProperties() => [_version, _statements, _undoStatements, _type];
}
