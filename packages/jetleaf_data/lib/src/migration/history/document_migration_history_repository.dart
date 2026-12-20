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
import 'migration_history_repository.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_document_migration_history_repository}
/// Document-store [MigrationHistoryRepository] backed by a collection.
/// {@endtemplate}
final class DocumentMigrationHistoryRepository implements MigrationHistoryRepository {
  /// Reflective [Class] handle for [DocumentMigrationHistoryRepository].
  static final Class<DocumentMigrationHistoryRepository> CLASS = Class<DocumentMigrationHistoryRepository>(null, PackageNames.DATA);
  final DatabaseClient _client;
  final String _collectionName;

  /// {@macro jetleaf_document_migration_history_repository}
  DocumentMigrationHistoryRepository({
    required DatabaseClient client,
    String collectionName = 'jetleaf_schema_migrations',
  })  : _client = client,
        _collectionName = collectionName;

  /// Returns the history collection name.
  String getCollectionName() => _collectionName;

  @override
  Future<void> ensureInitialized() async {
    // Collections are created implicitly on first insert.
  }

  @override
  Future<bool> exists() async {
    try {
      await _client.findDocuments(_collectionName, const {}, limit: 1);
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<List<AppliedMigration>> findAll() async {
    final documents = await _client.findDocuments(_collectionName, const {});
    final rows = documents.map(_fromDocument).toList();

    rows.sort((left, right) {
      final leftTime = left.getInstalledOn();
      final rightTime = right.getInstalledOn();
      if (leftTime == null || rightTime == null) return 0;
      return leftTime.compareTo(rightTime);
    });

    return rows;
  }

  AppliedMigration _fromDocument(Map<String, Object?> document) {
    final typeValue = document['type']?.toString();
    final installedAt = document['applied_at'] ?? document['installed_on'];
    final successValue = document['success'];

    return AppliedMigration(
      version: document['version']?.toString() ?? '',
      description: document['description']?.toString(),
      type: typeValue != null ? MigrationType.parse(typeValue) : MigrationType.versioned,
      checksum: document['checksum']?.toString() ?? '',
      installedBy: document['installed_by']?.toString() ?? '',
      installedOn: installedAt != null ? DateTime.tryParse(installedAt.toString()) : null,
      executionTime: int.tryParse(document['execution_time']?.toString() ?? '') ?? 0,
      success: successValue is bool ? successValue : successValue?.toString() != 'false',
    );
  }

  Map<String, Object?> _toDocument(AppliedMigration migration, {bool forceFailed = false}) => {
        'version': migration.getVersion(),
        'description': migration.getDescription(),
        'type': migration.getType().name,
        'checksum': migration.getChecksum(),
        'installed_by': migration.getInstalledBy(),
        'applied_at': (migration.getInstalledOn() ?? DateTime.now().toUtc()).toIso8601String(),
        'execution_time': migration.getExecutionTime(),
        'success': forceFailed ? false : migration.isSuccess(),
      };

  @override
  Future<void> recordApplied(AppliedMigration migration) async {
    await _client.insertDocument(_collectionName, _toDocument(migration));
  }

  @override
  Future<void> recordFailed(AppliedMigration migration) async {
    await _client.insertDocument(_collectionName, _toDocument(migration, forceFailed: true));
  }

  @override
  Future<void> remove(String version) async {
    await _client.deleteDocuments(_collectionName, {'version': version});
  }

  @override
  Future<void> updateChecksum(String version, String checksum) async {
    await _client.updateDocuments(
      _collectionName,
      {'version': version},
      {
        '\$set': {'checksum': checksum},
      },
    );
  }

  @override
  Future<void> drop() async {
    await _client.deleteDocuments(_collectionName, const {});
  }
}
