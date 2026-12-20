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

import '../../driver/database_client.dart';
import '../../driver/query_result.dart';
import '../core/migration.dart';
import '../helpers/placeholder_replacer.dart';

/// {@template jetleaf_client_migration_operations}
/// [MigrationOperations] backed by a [DatabaseClient].
///
/// SQL statements are passed through an optional [PlaceholderReplacer] before
/// execution. Document operations delegate directly to the client.
/// {@endtemplate}
final class ClientMigrationOperations implements MigrationOperations {
  /// Reflective [Class] handle for [ClientMigrationOperations].
  static final Class<ClientMigrationOperations> CLASS = Class<ClientMigrationOperations>(null, PackageNames.DATA);
  final DatabaseClient _client;
  final PlaceholderReplacer? _placeholders;

  /// {@macro jetleaf_client_migration_operations}
  const ClientMigrationOperations(this._client, [this._placeholders]);

  String _resolve(String sql) => _placeholders?.replace(sql) ?? sql;

  @override
  Future<void> execute(String sql, {List<Object?> parameters = const []}) async {
    await _client.execute(_resolve(sql), parameters: parameters);
  }

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) =>
      _client.query(_resolve(sql), parameters: parameters);

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) =>
      _client.insertDocument(collection, document);

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) =>
      _client.updateDocuments(collection, filter, update);

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) =>
      _client.deleteDocuments(collection, filter);

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) =>
      _client.findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);
}
