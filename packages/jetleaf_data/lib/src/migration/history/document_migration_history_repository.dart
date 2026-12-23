import 'package:jetleaf_core/lang.dart';
// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import '../../driver/client/database_client.dart';
import './migration_history_repository.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_data_migration_history_document_migration_history_repository}
/// History repository that stores migration rows as documents in one
/// collection.
///
/// Each history row is one document keyed by its `version` field, the same key
/// the SQL implementation stores in its primary-key column. The repository maps
/// [AppliedMigration] to and from that document shape, so the record model is
/// shared across backends and callers never see a backend-specific row.
///
/// The migration engine uses it through the [MigrationHistoryRepository]
/// contract: it records applied and failed migrations, reads the full history
/// before resolving pending work, repairs checksums, and drops the history on
/// demand. Because the repository is a replaceable pod, swapping the document
/// backend for the SQL one requires no change in the engine.
///
/// ### Contract and invariants
/// - The collection is addressed by [getCollectionName], unescaped.
/// - A row is identified by `version`, but the collection has no uniqueness
///   constraint here: writing the same version twice inserts a second
///   document.
/// - [ensureInitialized] is a no-op because the collection appears on first
///   insert.
///
/// ### Notes
/// The [DatabaseClient] must support document operations. A relational-only
/// client throws [UnsupportedOperationException] from every document method
/// this repository calls.
///
/// ### See Also
/// - [MigrationHistoryRepository]
/// - [AppliedMigration]
/// - [MigrationType]
/// {@endtemplate}
final class DocumentMigrationHistoryRepository implements MigrationHistoryRepository {
  /// {@template jetleaf_data_migration_history_document_migration_history_repository_class}
  /// Reflective [Class] handle for [DocumentMigrationHistoryRepository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the package that owns it, so registry lookups and `Class<T>()`
  /// comparisons work without mirrors. It is registered once and reused when
  /// the container or a resolver needs to identify this repository type.
  ///
  /// ### See Also
  /// - [MigrationHistoryRepository]
  /// {@endtemplate}
  static final Class<DocumentMigrationHistoryRepository> CLASS = Class<DocumentMigrationHistoryRepository>(null, PackageNames.DATA);
  
  /// {@template jetleaf_data_migration_history_document_migration_history_repository_client}
  /// The document-store client used for every read and write of the history.
  ///
  /// It is supplied to the constructor and never replaced. Each operation
  /// calls one of its document methods, such as
  /// [DatabaseClient.findDocuments] or [DatabaseClient.insertDocument]; a
  /// client without document support throws [UnsupportedOperationException]
  /// from those methods.
  /// {@endtemplate}
  final DatabaseClient _client;

  /// {@template jetleaf_data_migration_history_document_migration_history_repository_collection_name}
  /// The collection that holds the history documents.
  ///
  /// It is the raw, unescaped name given to the constructor and defaults to
  /// `jetleaf_schema_migrations`. Every read, insert, update and delete in this
  /// repository targets it, and [getCollectionName] exposes it unchanged.
  /// {@endtemplate}
  final String _collectionName;

  /// {@template jetleaf_data_migration_history_document_migration_history_repository_constructor}
  /// Creates a document-backed history repository.
  ///
  /// The constructor only stores its arguments; it does not contact the
  /// database. The first actual operation performs the I/O, and the collection
  /// is created implicitly when the first document is inserted.
  ///
  /// ### Parameters
  /// - [client]: the document-store client used for every read and write. It
  ///   must implement the document methods of [DatabaseClient].
  /// - [collectionName]: the collection that holds the history documents. It
  ///   defaults to `jetleaf_schema_migrations`, the same default table name
  ///   used by the SQL implementation.
  ///
  /// ### Example
  /// ```dart
  /// final repository = DocumentMigrationHistoryRepository(client: client);
  /// final custom = DocumentMigrationHistoryRepository(
  ///   client: client,
  ///   collectionName: 'app_schema_history',
  /// );
  /// ```
  /// {@endtemplate}
  DocumentMigrationHistoryRepository({
    required DatabaseClient client,
    String collectionName = 'jetleaf_schema_migrations',
  })  : _client = client,
        _collectionName = collectionName;

  /// {@template jetleaf_data_migration_history_document_migration_history_repository_get_collection_name}
  /// Returns the name of the collection that holds the history documents.
  ///
  /// The name is returned exactly as configured: it is not escaped or
  /// schema-qualified. Use it when you need to inspect or clean the collection
  /// with the same client, for example to count documents or to drop it
  /// manually.
  ///
  /// ### Returns
  /// The unescaped collection name supplied to the constructor.
  /// {@endtemplate}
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

  /// {@template jetleaf_data_migration_history_document_migration_history_repository_from_document}
  /// Rebuilds an [AppliedMigration] from a stored history document.
  ///
  /// The document is read defensively because it may have been written by an
  /// older release or edited by hand. Every value is coerced with `toString`
  /// where possible, and missing or mistyped fields fall back to safe
  /// defaults:
  ///
  /// | Field | Fallback |
  /// | --- | --- |
  /// | `version` | empty string |
  /// | `description` | `null` |
  /// | `type` | [MigrationType.versioned] |
  /// | `checksum` | empty string |
  /// | `installed_by` | empty string |
  /// | `installed_on` / `applied_at` | `null` |
  /// | `execution_time` | `0` |
  /// | `success` | `true` |
  ///
  /// `applied_at` is preferred over `installed_on`, and the chosen value is
  /// parsed with `DateTime.tryParse`, so an unparseable timestamp becomes
  /// `null` rather than throwing.
  ///
  /// The `success` value is treated as `false` only when it is the boolean
  /// `false` or the exact string `'false'`. Everything else, including `null`,
  /// `0` and the string `'0'`, counts as success. That differs from the SQL
  /// implementation, which also treats the string `'0'` and numeric zero as
  /// failure.
  ///
  /// ### Parameters
  /// - [document]: one document read from the history collection.
  ///
  /// ### Returns
  /// The history row represented by [document], with defaults applied.
  ///
  /// ### Throws
  /// A `MigrationException` when a non-null `type` is not a known
  /// [MigrationType]; [MigrationType.parse] rejects unknown values.
  ///
  /// ### See Also
  /// - [_toDocument]
  /// {@endtemplate}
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

  /// {@template jetleaf_data_migration_history_document_migration_history_repository_to_document}
  /// Converts [migration] into the document written to the history collection.
  ///
  /// The document uses the same field names as the SQL history table so both
  /// backends stay interchangeable:
  ///
  /// | Field | Source |
  /// | --- | --- |
  /// | `version` | [AppliedMigration.getVersion] |
  /// | `description` | [AppliedMigration.getDescription] |
  /// | `type` | [AppliedMigration.getType] name |
  /// | `checksum` | [AppliedMigration.getChecksum] |
  /// | `installed_by` | [AppliedMigration.getInstalledBy] |
  /// | `applied_at` | ISO-8601 timestamp |
  /// | `execution_time` | [AppliedMigration.getExecutionTime] |
  /// | `success` | [AppliedMigration.isSuccess] |
  ///
  /// `applied_at` is the row's installation time, or the current UTC time when
  /// the row has none. It is always written, so `_fromDocument` never has to
  /// guess whether a timestamp was intended.
  ///
  /// ### Parameters
  /// - [migration]: the row to store.
  /// - [forceFailed]: when `true`, writes `success` as `false` regardless of
  ///   the row's flag. [recordFailed] uses it to make a failure survive a
  ///   restart even if the model was built with the default `success: true`.
  ///
  /// ### Returns
  /// The document map inserted into the collection. It is a fresh mutable map
  /// on every call.
  ///
  /// ### See Also
  /// - [_fromDocument]
  /// {@endtemplate}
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