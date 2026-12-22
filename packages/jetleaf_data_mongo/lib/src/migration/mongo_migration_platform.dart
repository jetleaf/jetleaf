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

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

/// {@template jetleaf_mongo_migration_platform}
/// MongoDB [MigrationPlatform].
///
/// It recognizes every [DocumentDialect] and supplies the document-specific
/// parts of a migration run:
/// - [DocumentMigrationHistoryRepository] backed by a collection;
/// - the default no-op lock manager;
/// - no entity-driven generator and no SQL initialization.
///
/// Register it as a pod; `jetleaf_data`'s engine-neutral initializer picks it
/// for document dialects.
///
/// ### Contract and invariants
/// - The platform is stateless and `const`: every collaborator is created per
///   call from the client, dialect and [MigrationProperties] it receives.
/// - History is stored in the collection named by [MigrationProperties.table].
/// - Locking is a no-op, so the platform does not serialize concurrent
///   migration runs by itself.
///
/// ### See Also
/// - [MigrationPlatform]
/// - [DocumentDialect]
/// - [DocumentMigrationHistoryRepository]
/// {@endtemplate}
final class MongoMigrationPlatform implements MigrationPlatform {
  /// {@template jetleaf_mongo_migration_platform_class}
  /// Reflective [Class] handle for [MongoMigrationPlatform].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<MongoMigrationPlatform> CLASS = Class<MongoMigrationPlatform>(null, PackageNames.DATA);

  /// Creates the document migration platform.
  ///
  /// {@macro jetleaf_mongo_migration_platform}
  const MongoMigrationPlatform();

  @override
  bool supports(DatabaseDialect dialect) => dialect is DocumentDialect;

  @override
  MigrationHistoryRepository createHistoryRepository({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
  }) => DocumentMigrationHistoryRepository(
    client: client,
    collectionName: properties.table,
  );

  @override
  MigrationLockManager createLockManager({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
  }) => NoOpMigrationLockManager();

  @override
  MigrationGenerator? createGenerator({
    required DatabaseDialect dialect,
    required MigrationProperties properties,
    required MigrationResourceLoader loader,
    required EntityMetadataRegistry metadataRegistry,
  }) => null;

  @override
  Future<void> afterRun({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationResourceLoader loader,
  }) async {}
}
