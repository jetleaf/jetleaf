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

import '../../driver/client/query_result.dart';
import '../core/migration.dart';

/// {@template jetleaf_data_migration_operations_recording_migration_operations}
/// [MigrationOperations] that records statements instead of executing them.
///
/// It exists for a dry run (`jetleaf.data.migration.dry-run` set to `true` on
/// `MigrationProperties`): the engine runs each pending migration's `up`
/// against this recorder so the statements can be inspected or written to
/// `dryRunOutput`, without touching a database. Because every method completes
/// successfully, a migration runs to its end even though nothing executes.
///
/// Each call appends the statement, or a short marker for a document
/// operation, to an internal log and, when a [Log] was supplied, writes it with
/// an `[dry-run]` prefix. Read operations return empty results: [query] returns
/// [QueryResult.empty], `findDocuments` returns an empty list, `insertDocument`
/// returns the document it was given and the document mutations return `0`.
///
/// ### Contract and invariants
/// - Nothing reaches a database: the recorder holds no client and opens no
///   connection.
/// - Statements are kept in call order, and every call appends exactly one
///   entry.
/// - [getStatements] returns a snapshot; statements recorded after the call
///   are not visible in an earlier snapshot.
///
/// ### Notes
/// - Document operations are recorded as markers such as
///   `insertDocument <collection>`, not as full statements, because they
///   carry no SQL text.
/// - Undo and baseline migrations are skipped by the engine before a migration
///   is invoked, so they never appear in the log.
///
/// ### See Also
/// - [MigrationOperations] for the contract it implements.
/// - [ClientMigrationOperations] for the executor that talks to a database.
/// {@endtemplate}
final class RecordingMigrationOperations implements MigrationOperations {
  /// {@template jetleaf_data_migration_operations_recording_migration_operations_class_handle}
  /// Reflective [Class] handle for [RecordingMigrationOperations].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the
  /// represented type and its owning package without `dart:mirrors`. The handle
  /// is registered in the materialized runtime registry, so `Class<T>()`
  /// equality and lookups work without mirrors.
  ///
  /// It is a `static final`, initialized once when the library loads, and is
  /// tagged with [PackageNames.DATA] because the class ships in `jetleaf_data`.
  ///
  /// ### See Also
  /// - [Class]
  /// - [MigrationOperations.CLASS]
  /// {@endtemplate}
  static final Class<RecordingMigrationOperations> CLASS = Class<RecordingMigrationOperations>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_operations_recording_migration_operations_logger}
  /// Optional logger that receives each recorded statement.
  ///
  /// It is an optional constructor argument and defaults to `null`. When
  /// `null`, recording still happens and nothing is written. When present,
  /// each call emits one `info` line prefixed with `[dry-run]`; document
  /// operations also include the filter, update or document payload in that
  /// line, and SQL calls log the statement text only.
  /// {@endtemplate}
  final Log? _logger;

  /// {@template jetleaf_data_migration_operations_recording_migration_operations_statements}
  /// The statements recorded so far, in call order.
  ///
  /// It starts empty and grows with every SQL or document call. Entries are
  /// raw SQL for SQL calls and short markers for document calls. It is mutable
  /// internally and exposed only as an unmodifiable snapshot through
  /// [getStatements], so callers cannot alter the recorder's log.
  /// {@endtemplate}
  final List<String> _statements = [];

  /// {@template jetleaf_data_migration_operations_recording_migration_operations_constructor}
  /// Creates a recorder, optionally logging each statement.
  ///
  /// The recorder starts with no statements and never touches a database; it
  /// only holds the optional [logger].
  ///
  /// ### Parameters
  /// - [logger]: receives one `[dry-run]` line per statement; omit it for
  ///   silent recording.
  ///
  /// ### Example
  /// ```dart
  /// final recorder = RecordingMigrationOperations();
  /// await migration.up(recorder);
  /// final statements = recorder.getStatements();
  /// ```
  ///
  /// ### See Also
  /// - [getStatements]
  /// {@endtemplate}
  RecordingMigrationOperations([this._logger]);

  /// {@template jetleaf_data_migration_operations_recording_migration_operations_get_statements}
  /// Returns every recorded SQL statement.
  ///
  /// It is called after a migration ran to inspect what would have executed,
  /// or by the engine to write the dry-run output file. Document operations
  /// are recorded as short markers (`insertDocument <collection>` and so on)
  /// rather than full statements, since they carry no SQL text.
  ///
  /// ### Returns
  /// An unmodifiable snapshot of the recorded statements, in call order. It is
  /// a copy: recording more statements does not change a list obtained
  /// earlier, and the returned list cannot be modified.
  ///
  /// ### Example
  /// ```dart
  /// for (final statement in recorder.getStatements()) {
  ///   print(statement);
  /// }
  /// ```
  /// {@endtemplate}
  List<String> getStatements() => List.unmodifiable(_statements);

  @override
  Future<void> execute(String sql, {List<Object?> parameters = const []}) async {
    _statements.add(sql);
    _logger?.info('[dry-run] $sql');
  }

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    _statements.add(sql);
    _logger?.info('[dry-run] $sql');
    return QueryResult.empty;
  }

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) async {
    _statements.add('insertDocument $collection');
    _logger?.info('[dry-run] insertDocument $collection $document');
    return document;
  }

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) async {
    _statements.add('updateDocuments $collection');
    _logger?.info('[dry-run] updateDocuments $collection $filter $update');
    return 0;
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) async {
    _statements.add('deleteDocuments $collection');
    _logger?.info('[dry-run] deleteDocuments $collection $filter');
    return 0;
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    _statements.add('findDocuments $collection');
    _logger?.info('[dry-run] findDocuments $collection $filter');
    return const [];
  }
}