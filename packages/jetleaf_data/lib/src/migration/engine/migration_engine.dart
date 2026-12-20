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

import '../../dialect/database_dialect.dart';
import '../../driver/database_client.dart';
import '../callback/migration_callback.dart';
import '../checksum/migration_checksum.dart';
import '../history/migration_history_repository.dart';
import '../lock/migration_lock_manager.dart';
import '../operations/migration_operations_factory.dart';
import '../resolver/migration_resolver.dart';
import '../source/migration_source.dart';
import '../core/migration_models.dart';
import '../configuration/migration_properties.dart';
import '../helpers/migration_version_support.dart';

/// {@template jetleaf_migration_engine}
/// Root contract of the migration engine hierarchy.
///
/// Exposes the read-only collaborators and the non-mutating operations
/// ([validate], [info]). Capability-specific contracts extend it
/// ([MigrationExecutorEngine] for [MigrationExecutorEngine.migrate],
/// [MigrationMaintenanceEngine] for baseline/repair/clean/undo, and
/// [MigrationGenerationEngine] for generation), mirroring the
/// `PodFactory` → `ConfigurablePodFactory` → `ConfigurableListablePodFactory`
/// chain in `jetleaf_core`.
/// {@endtemplate}
abstract interface class MigrationEngine {
  /// Reflective [Class] handle for [MigrationEngine].
  static final Class<MigrationEngine> CLASS = Class<MigrationEngine>(null, PackageNames.DATA);

  /// Returns the database client used by this engine.
  DatabaseClient getClient();

  /// Returns the dialect used by this engine.
  DatabaseDialect getDialect();

  /// Returns the schema history repository.
  MigrationHistoryRepository getHistoryRepository();

  /// Returns the configured lock manager.
  MigrationLockManager getLockManager();

  /// Returns the configured migration sources.
  List<MigrationSource> getSources();

  /// Returns the configured resolver.
  MigrationResolver getResolver();

  /// Returns the configured checksum strategy.
  MigrationChecksum getChecksumStrategy();

  /// Returns the configured callbacks.
  List<MigrationCallback> getCallbacks();

  /// Returns the active properties.
  MigrationProperties getProperties();

  /// Returns the operations factory used to build migration contexts.
  MigrationOperationsFactory getOperationsFactory();

  /// Returns the version arithmetic helper.
  MigrationVersionSupport getVersionSupport();

  /// Returns the configured operation mode.
  MigrationMode getMode();

  /// Validates the schema history against the supplied migrations.
  Future<MigrationResult> validate();

  /// Returns the current state of every known migration.
  Future<MigrationResult> info();
}
