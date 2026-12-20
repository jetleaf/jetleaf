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

import '../../driver/query_result.dart';
import '../core/migration.dart';

/// {@template jetleaf_recording_migration_operations}
/// [MigrationOperations] that records statements instead of executing them.
///
/// Used by `MigrationEngine` when `jetleaf.data.migration.dry-run` is enabled.
/// {@endtemplate}
final class RecordingMigrationOperations implements MigrationOperations {
  /// Reflective [Class] handle for [RecordingMigrationOperations].
  static final Class<RecordingMigrationOperations> CLASS = Class<RecordingMigrationOperations>(null, PackageNames.DATA);
  final Log? _logger;
  final List<String> _statements = [];

  /// {@macro jetleaf_recording_migration_operations}
  RecordingMigrationOperations([this._logger]);

  /// Returns every recorded SQL statement.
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
