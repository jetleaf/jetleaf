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

/// {@template jetleaf_data_migration_core_migration_migration_operations}
/// The execution context passed to [Migration.up] and [Migration.down].
///
/// A migration declares *what* must change in a database, not *how* to reach
/// it: the client, the dialect and the transaction handling belong to the
/// engine that runs the migration. [MigrationOperations] is the narrow seam
/// between the two. The engine builds a concrete implementation over the active
/// client and hands it to the migration, so the same migration code works
/// against any driver the engine is configured with.
///
/// Two families of methods are exposed:
/// - relational work through [execute] for DDL and DML, and [query] for reads;
/// - document-store work through [insertDocument], [updateDocuments],
///   [deleteDocuments] and [findDocuments].
///
/// A migration uses the family that matches its target store. Nothing enforces
/// the choice statically, so a SQL migration that calls [findDocuments] fails
/// only when the underlying client cannot serve it.
///
/// ### Contract and invariants
/// - Statements run through the same client, in call order.
/// - Implementations add no transaction of their own: transactionality is
///   decided by [Migration.isTransactional] and the engine.
/// - Errors from the client propagate unchanged, and the engine records the
///   migration as failed.
///
/// ### See Also
/// - [Migration]
/// - [QueryResult]
/// {@endtemplate}
abstract interface class MigrationOperations {
  /// {@template jetleaf_data_migration_core_migration_migration_operations_class}
  /// Reflective [Class] handle for [MigrationOperations].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// Use it to resolve an operations implementation from a pod registry, or to
  /// pass the type around as a key without importing the interface.
  ///
  /// ### See Also
  /// - [MigrationOperations]
  /// {@endtemplate}
  static final Class<MigrationOperations> CLASS = Class<MigrationOperations>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_migration_operations_execute}
  /// Executes a raw SQL or DDL statement against the target database.
  ///
  /// Use it for every statement that changes the schema or the data: `CREATE
  /// TABLE`, `ALTER TABLE`, `CREATE INDEX`, `INSERT`, and so on.
  ///
  /// ### Parameters
  /// - [sql]: the statement text, with placeholders when the dialect supports
  ///   them.
  /// - [parameters]: bind values for the placeholders, in order; defaults to an
  ///   empty list for a statement without parameters.
  ///
  /// ### Returns
  /// A future that completes once the statement has finished.
  ///
  /// ### Throws
  /// The data-access exception raised by the client, for example on a syntax
  /// error or a constraint violation.
  /// {@endtemplate}
  Future<void> execute(String sql, {List<Object?> parameters = const []});

  /// {@template jetleaf_data_migration_core_migration_migration_operations_query}
  /// Executes a read statement and returns its result set.
  ///
  /// Use it when a migration must inspect existing data before deciding what
  /// to change, for example to backfill a column only when old rows exist.
  ///
  /// ### Parameters
  /// - [sql]: the read statement.
  /// - [parameters]: bind values for its placeholders; defaults to an empty
  ///   list.
  ///
  /// ### Returns
  /// A [QueryResult] with the rows, the affected count and the total.
  ///
  /// ### Throws
  /// The data-access exception raised by the client for an invalid statement.
  /// {@endtemplate}
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []});

  /// {@template jetleaf_data_migration_core_migration_migration_operations_insert_document}
  /// Inserts [document] into [collection] and returns the stored document.
  ///
  /// A document store may add fields during the insert (an id, a revision,
  /// timestamps). The returned map is the document as persisted, so read
  /// generated values from it rather than from the input map.
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [document]: the fields to store.
  ///
  /// ### Returns
  /// The stored document, including any generated fields.
  ///
  /// ### Throws
  /// The data-access exception raised by the client, for example on a
  /// duplicate key.
  /// {@endtemplate}
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document);

  /// {@template jetleaf_data_migration_core_migration_migration_operations_update_documents}
  /// Updates documents in [collection] matching [filter] with [update].
  ///
  /// [update] is a document-store update document (for example one using
  /// `$set`), interpreted by the store rather than by this interface.
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [filter]: selects the documents; `{}` matches everything.
  /// - [update]: the update document to apply to each match.
  ///
  /// ### Returns
  /// The number of updated documents, which is `0` when nothing matched.
  /// {@endtemplate}
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update);

  /// {@template jetleaf_data_migration_core_migration_migration_operations_delete_documents}
  /// Deletes documents in [collection] matching [filter].
  ///
  /// ### Parameters
  /// - [collection]: the target collection.
  /// - [filter]: selects the documents; `{}` matches everything, so pass a
  ///   real filter to avoid deleting the whole collection.
  ///
  /// ### Returns
  /// The number of deleted documents, which is `0` when nothing matched.
  /// {@endtemplate}
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter);

  /// {@template jetleaf_data_migration_core_migration_migration_operations_find_documents}
  /// Finds documents in [collection] matching [filter].
  ///
  /// ### Parameters
  /// - [collection]: the collection name.
  /// - [filter]: the query document; `{}` matches everything.
  /// - [sort]: optional sort document, applied before [limit] and [skip].
  /// - [limit]: optional maximum number of documents.
  /// - [skip]: optional number of documents to skip.
  ///
  /// ### Returns
  /// The matching documents as maps, shaped by the store.
  ///
  /// ### Notes
  /// When [sort], [limit] and [skip] are all `null`, the store's natural order
  /// is returned and no windowing is applied.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  });
}

/// {@template jetleaf_data_migration_core_migration_migration}
/// Abstract base class for a versioned, checksum-verified schema migration.
///
/// A migration is one unit of schema change: it knows its [MigrationVersion],
/// applies itself through [up] and optionally reverses itself through [down].
/// The engine discovers migrations, orders them by version and records the
/// outcome in the history table. Subclass it, or use [SqlMigration] for pure-SQL
/// migrations.
///
/// The base class also defines the metadata the engine relies on: [getId] as
/// the history key, [getDescription] for reporting, [checksumPayload] for drift
/// detection, [isRepeatable] for re-runnable scripts and [isTransactional] for
/// transaction handling.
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
/// - [MigrationType]
/// {@endtemplate}
abstract class Migration with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_core_migration_migration_class}
  /// Reflective [Class] handle for [Migration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// The engine uses it to look up every registered [Migration] pod when it
  /// assembles the list of migrations to evaluate.
  ///
  /// ### See Also
  /// - [Migration]
  /// {@endtemplate}
  static final Class<Migration> CLASS = Class<Migration>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_migration_constructor}
  /// Creates a migration with no state.
  ///
  /// The base class stores nothing. Subclasses add their own configuration
  /// fields, usually `final`, and keep a `const` constructor so the engine can
  /// instantiate them cheaply. Constructing a migration does not register it;
  /// discovery is the engine's job.
  ///
  /// ### See Also
  /// - [Migration]
  /// {@endtemplate}
  const Migration();

  /// {@template jetleaf_data_migration_core_migration_migration_get_version}
  /// Returns the [MigrationVersion] of this migration.
  ///
  /// The version is both the identity and the ordering key: the resolver sorts
  /// by it and the history table keys rows by [getId], which is derived from it.
  /// Repeatable migrations carry a description instead of a numeric version, so
  /// their version may compare equal to others; [getId] is the value to use as
  /// a unique key.
  ///
  /// ### Returns
  /// The version supplied by the subclass; never `null`.
  ///
  /// ### Contract and invariants
  /// Implementations return the same value on every call for the lifetime of
  /// the object. A changing version would corrupt ordering and history.
  /// {@endtemplate}
  MigrationVersion getVersion();

  /// {@template jetleaf_data_migration_core_migration_migration_up}
  /// Applies this migration using [operations].
  ///
  /// This is the forward half of a migration. Run every statement through
  /// [operations] rather than a captured client, so the migration works with
  /// any driver the engine is configured with and the engine can wrap the whole
  /// migration in a transaction when [isTransactional] is true.
  ///
  /// ### Parameters
  /// - [operations]: the execution context for statements, queries and
  ///   document operations.
  ///
  /// ### Returns
  /// A future that completes when the migration has finished.
  ///
  /// ### Throws
  /// Anything thrown by the underlying operation; the engine records the
  /// migration as failed and does not mark it applied.
  /// {@endtemplate}
  Future<void> up(MigrationOperations operations);

  /// {@template jetleaf_data_migration_core_migration_migration_down}
  /// Reverses this migration using [operations].
  ///
  /// The default implementation is non-reversible: it throws rather than doing
  /// nothing silently, so an undo run fails loudly instead of leaving the schema
  /// in an unexpected state. Override it, or supply an undo migration
  /// (`U`-prefixed), to support undo.
  ///
  /// ### Parameters
  /// - [operations]: the execution context to undo with.
  ///
  /// ### Throws
  /// [MigrationException] unless it is overridden.
  /// {@endtemplate}
  Future<void> down(MigrationOperations operations) async {
    throw MigrationException('Migration ${getId()} is not reversible — override down() or supply an undo migration');
  }

  /// {@template jetleaf_data_migration_core_migration_migration_get_type}
  /// Returns the kind of migration.
  ///
  /// The type decides how [getId] builds the history key and whether
  /// [isRepeatable] is true. The base implementation is versioned;
  /// [SqlMigration] can return any [MigrationType] supplied to its constructor.
  ///
  /// ### Returns
  /// [MigrationType.versioned] by default.
  /// {@endtemplate}
  MigrationType getType() => MigrationType.versioned;

  /// {@template jetleaf_data_migration_core_migration_migration_get_id}
  /// Returns the stable identity used in the history table.
  ///
  /// The id keys the history row, so it must be unique per migration and
  /// stable across runs. It is derived from [getVersion] and [getType]:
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
  ///
  /// ### Returns
  /// The history key for this migration.
  /// {@endtemplate}
  String getId() {
    final version = getVersion().getValue();
    return switch (getType()) {
      MigrationType.repeatable => getVersion().getDescription() ?? runtimeType.toString(),
      MigrationType.undo => 'U$version',
      MigrationType.baseline => 'B$version',
      MigrationType.versioned => version,
    };
  }

  /// {@template jetleaf_data_migration_core_migration_migration_get_description}
  /// Returns the human-readable description.
  ///
  /// It uses the version's description when the source provided one (for
  /// example `V3__add_unique_index` yields `add unique index`) and the runtime
  /// type name otherwise.
  ///
  /// ### Returns
  /// The description; never `null`.
  /// {@endtemplate}
  String getDescription() => getVersion().getDescription() ?? runtimeType.toString();

  /// {@template jetleaf_data_migration_core_migration_migration_checksum_payload}
  /// Returns the ordered payload hashed to detect post-application drift.
  ///
  /// The checksum strategy hashes these strings and stores the result in the
  /// history row. On a later run the payload is recomputed and compared: a
  /// difference means the migration changed after it was applied, which
  /// validation reports as changed.
  ///
  /// The default is the id plus the runtime type. It detects renames and type
  /// changes but not edits inside [up]. Override it to include the migration's
  /// content (as [SqlMigration] does with its statements), or replace the
  /// checksum strategy.
  ///
  /// ### Returns
  /// The strings to hash, in a stable order.
  /// {@endtemplate}
  List<String> checksumPayload() => [getId(), runtimeType.toString()];

  /// {@template jetleaf_data_migration_core_migration_migration_is_repeatable}
  /// Returns `true` if this migration may run more than once.
  ///
  /// True only for [MigrationType.repeatable]. A repeatable migration runs again
  /// when its checksum changes, which is how seed and view scripts stay
  /// current.
  ///
  /// ### Returns
  /// `getType() == MigrationType.repeatable`.
  /// {@endtemplate}
  bool isRepeatable() => getType() == MigrationType.repeatable;

  /// {@template jetleaf_data_migration_core_migration_migration_is_transactional}
  /// Returns `true` if this migration should run inside a transaction.
  ///
  /// The engine consults it per migration. Override with `false` for statements
  /// that cannot run transactionally, for example a concurrent index build.
  /// Setting `jetleaf.data.migration.mixed` to `true` forces a transaction
  /// anyway, provided the run, the client and the dialect support it.
  ///
  /// ### Returns
  /// `true` by default.
  /// {@endtemplate}
  bool isTransactional() => true;

  @override
  List<Object?> equalizedProperties() => [getVersion(), runtimeType];
}

/// {@template jetleaf_data_migration_core_migration_sql_migration}
/// A concrete [Migration] backed by an ordered list of SQL statements.
///
/// Use it for migrations that are pure SQL: [up] executes each forward
/// statement in order, and an optional undo list reverses them. For anything
/// that needs Dart logic, subclass [Migration] and use [MigrationOperations]
/// directly.
///
/// The checksum payload is the id plus the forward statements, so editing the
/// SQL is detected as drift.
///
/// ### Example
/// ```dart
/// final migration = SqlMigration(
///   MigrationVersion.parse('V2__add_users_table'),
///   ['CREATE TABLE users (id TEXT PRIMARY KEY)'],
///   undoStatements: ['DROP TABLE users'],
/// );
/// ```
///
/// ### See Also
/// - [Migration]
/// - [MigrationType]
/// {@endtemplate}
final class SqlMigration extends Migration {
  /// {@template jetleaf_data_migration_core_migration_sql_migration_class}
  /// Reflective [Class] handle for [SqlMigration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [SqlMigration]
  /// {@endtemplate}
  static final Class<SqlMigration> CLASS = Class<SqlMigration>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_sql_migration_version}
  /// The migration's version and identity.
  ///
  /// Stored once and returned by [getVersion]. It is final, so an instance
  /// cannot change its identity after construction.
  ///
  /// ### See Also
  /// - [getVersion]
  /// {@endtemplate}
  final MigrationVersion _version;

  /// {@template jetleaf_data_migration_core_migration_sql_migration_statements}
  /// Forward SQL statements, executed in list order.
  ///
  /// The list is stored as given, not copied, so a caller that keeps a
  /// reference can still mutate it. It is also the content hashed by
  /// [checksumPayload].
  ///
  /// ### See Also
  /// - [getStatements]
  /// {@endtemplate}
  final List<String> _statements;

  /// {@template jetleaf_data_migration_core_migration_sql_migration_undo_statements}
  /// Undo SQL statements, executed in reverse order by [down].
  ///
  /// Empty by default, which makes [down] fall back to the non-reversible
  /// default of [Migration].
  ///
  /// ### See Also
  /// - [getUndoStatements]
  /// {@endtemplate}
  final List<String> _undoStatements;

  /// {@template jetleaf_data_migration_core_migration_sql_migration_type}
  /// The migration kind; it affects the id and whether it is repeatable.
  ///
  /// Returned by [getType]. Defaults to [MigrationType.versioned] and can be
  /// set through the constructor.
  ///
  /// ### See Also
  /// - [MigrationType]
  /// {@endtemplate}
  final MigrationType _type;

  /// {@template jetleaf_data_migration_core_migration_sql_migration_constructor}
  /// Creates a SQL migration.
  ///
  /// ### Parameters
  /// - [_version]: the version and identity.
  /// - [_statements]: forward statements, in order.
  /// - [undoStatements]: statements for [down], defaults to none.
  /// - [type]: defaults to [MigrationType.versioned].
  ///
  /// The statement lists are stored as given; pass unmodifiable lists if they
  /// must not change after construction.
  ///
  /// ### Example
  /// ```dart
  /// const migration = SqlMigration(
  ///   MigrationVersion([1], 'init'),
  ///   ['CREATE TABLE users (id TEXT PRIMARY KEY)'],
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [SqlMigration]
  /// {@endtemplate}
  const SqlMigration(
    this._version,
    this._statements, {
    List<String> undoStatements = const [],
    MigrationType type = MigrationType.versioned,
  })  : _undoStatements = undoStatements,
        _type = type;

  @override
  MigrationVersion getVersion() => _version;

  /// {@template jetleaf_data_migration_core_migration_sql_migration_get_statements}
  /// Returns the ordered list of SQL statements executed by this migration.
  ///
  /// They are run in list order by [up], and the same list is part of the
  /// checksum payload. The returned list is the one supplied to the
  /// constructor, not a copy.
  ///
  /// ### Returns
  /// The forward statements, in execution order.
  /// {@endtemplate}
  List<String> getStatements() => _statements;

  /// {@template jetleaf_data_migration_core_migration_sql_migration_get_undo_statements}
  /// Returns the ordered list of SQL statements executed when reversing this
  /// migration.
  ///
  /// They are stored in forward order; [down] executes them reversed. An empty
  /// list makes [down] fall back to the non-reversible default. The returned
  /// list is the one supplied to the constructor, not a copy.
  ///
  /// ### Returns
  /// The undo statements, in the order they were supplied.
  /// {@endtemplate}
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