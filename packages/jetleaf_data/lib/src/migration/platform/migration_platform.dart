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

import '../configuration/migration_properties.dart';
import '../generation/migration_generator.dart';
import '../history/migration_history_repository.dart';
import '../lock/migration_lock_manager.dart';
import '../lock/noop_migration_lock_manager.dart';
import '../resource/migration_resource_loader.dart';
import '../../dialect/base/database_dialect.dart';
import '../../driver/client/database_client.dart';
import '../../mapping/entity_metadata_registry.dart';

/// {@template jetleaf_data_migration_platform_migration_platform}
/// Engine-specific migration support supplied by a database package.
///
/// `jetleaf_data` owns the migration contracts and the engine-neutral
/// orchestration (resolve, validate, apply, record). A relational or document
/// engine package (`jetleaf_data_sql`, `jetleaf_data_mongo`) supplies a
/// [MigrationPlatform] describing the parts that are specific to it:
/// the history store, the lock manager, entity-driven generation and any
/// work to run once a migration run finishes (for example `schema.sql` /
/// `data.sql` initialization).
///
/// The initializer discovers every [MigrationPlatform] pod, keeps the first
/// one whose [supports] accepts the active dialect, and asks it for the
/// collaborators that were not supplied by the application.
///
/// ### Contract and invariants
/// - [supports] must be a pure type check on the dialect; it is called once
///   per run before any collaborator is created.
/// - [createHistoryRepository] must return a repository bound to the same
///   [DatabaseClient] the run executes on.
/// - Optional hooks return `null`/do nothing when the engine has nothing to
///   contribute, so the initializer stays engine-neutral.
///
/// ### See Also
/// - [MigrationHistoryRepository]
/// - [MigrationLockManager]
/// - [MigrationGenerator]
/// {@endtemplate}
abstract interface class MigrationPlatform {
  /// {@template jetleaf_data_migration_platform_migration_platform_class_handle}
  /// Reflective [Class] handle for [MigrationPlatform].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<MigrationPlatform> CLASS = Class<MigrationPlatform>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_platform_migration_platform_supports}
  /// Returns `true` when this platform can manage migrations for [dialect].
  ///
  /// Implementations usually check `dialect is SqlDialect` (relational) or
  /// `dialect is DocumentDialect` (document). The check must not open a
  /// connection or read configuration.
  /// {@endtemplate}
  bool supports(DatabaseDialect dialect);

  /// {@template jetleaf_data_migration_platform_migration_platform_create_history_repository}
  /// Creates the history store for a run.
  ///
  /// ### Parameters
  /// - [client]: the client the run executes on.
  /// - [dialect]: the active dialect, already accepted by [supports].
  /// - [properties]: the migration configuration (table, schema, ...).
  ///
  /// ### Returns
  /// A repository backed by the engine's native storage.
  /// {@endtemplate}
  MigrationHistoryRepository createHistoryRepository({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
  });

  /// {@template jetleaf_data_migration_platform_migration_platform_create_lock_manager}
  /// Creates the lock manager used to serialize migration processes.
  ///
  /// The default returns [NoOpMigrationLockManager] so an engine that does
  /// not implement locking still runs. Relational engines typically return a
  /// table-backed lock.
  /// {@endtemplate}
  MigrationLockManager createLockManager({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
  }) => NoOpMigrationLockManager();

  /// {@template jetleaf_data_migration_platform_migration_platform_create_generator}
  /// Creates the entity-driven migration generator, or `null`.
  ///
  /// It is consulted only when an [EntityMetadataRegistry] is available and
  /// the application has not registered a [MigrationGenerator] pod. Returning
  /// `null` disables generation for this engine.
  /// {@endtemplate}
  MigrationGenerator? createGenerator({
    required DatabaseDialect dialect,
    required MigrationProperties properties,
    required MigrationResourceLoader loader,
    required EntityMetadataRegistry metadataRegistry,
  }) => null;

  /// {@template jetleaf_data_migration_platform_migration_platform_after_run}
  /// Runs engine-specific work after a successful migration run.
  ///
  /// Relational engines use it to execute `schema.sql` / `data.sql`
  /// initialization. The default does nothing. It runs only after the
  /// configured strategy completed, with the same client, dialect and loader
  /// the run used.
  /// {@endtemplate}
  Future<void> afterRun({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationResourceLoader loader,
  }) async {}
}
