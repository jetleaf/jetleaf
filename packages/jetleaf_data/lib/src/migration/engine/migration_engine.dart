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

import '../../dialect/base/database_dialect.dart';
import '../../driver/client/database_client.dart';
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
/// It exposes the read-only collaborators a migration run needs and the two
/// non-mutating operations, [validate] and [info]. Capability-specific
/// contracts extend it: `MigrationExecutorEngine` adds `migrate`,
/// `MigrationMaintenanceEngine` adds baseline/repair/clean/undo and
/// `MigrationGenerationEngine` adds generation. Depend on the narrowest
/// contract a caller needs; the initializer works with the fully capable
/// `ConfigurableMigrationEngine`.
///
/// ### Contract and invariants
/// - The collaborators returned by the getters are the ones the engine was
///   built with and do not change for its lifetime.
/// - [validate] and [info] only read: they initialize and inspect the history
///   but never write rows.
/// - Every mutating operation is declared on a sub-contract, not here.
///
/// ### See Also
/// - `ConfigurableMigrationEngine` for the composed contract.
/// - [MigrationProperties] for the configuration the getters expose.
/// {@endtemplate}
abstract interface class MigrationEngine {
  /// Reflective [Class] handle for [MigrationEngine].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationEngine> CLASS = Class<MigrationEngine>(null, PackageNames.DATA);

  /// The low-level client every statement of a run executes against.
  ///
  /// It is the same [DatabaseClient] the initializer resolved from the
  /// application context, so migrations, callbacks and the history repository
  /// share one connection. The engine reads it to open transactions and to
  /// hand it to the operations factory.
  ///
  /// ### Returns
  /// The client backing this engine.
  DatabaseClient getClient();

  /// The dialect that renders SQL, DDL and document queries for the connected
  /// database.
  ///
  /// The engine uses it to decide whether a run is SQL-backed (which gates
  /// transactions and grouping) and the operations factory uses it to build
  /// the handle passed to `Migration.up` and `down`.
  ///
  /// ### Returns
  /// The dialect backing this engine.
  DatabaseDialect getDialect();

  /// The store of schema history: one row per applied, failed or baseline
  /// migration.
  ///
  /// The engine reads it to know what already ran, writes it after each
  /// migration, and the maintenance operations repair or drop it. For SQL
  /// stores the lock table sits beside it.
  ///
  /// ### Returns
  /// The history repository backing this engine.
  MigrationHistoryRepository getHistoryRepository();

  /// The lock that serializes runs across application instances.
  ///
  /// The engine acquires it before applying or maintaining anything and
  /// releases it in a `finally` block, so two instances cannot alter the same
  /// history at once. The default is a no-op lock, which is safe only when one
  /// instance migrates at a time.
  ///
  /// ### Returns
  /// The configured lock manager.
  MigrationLockManager getLockManager();

  /// Where the available migrations come from.
  ///
  /// Each [MigrationSource] resolves its own set (files, Dart classes,
  /// generated diffs) and the engine concatenates them in order before
  /// rejecting duplicate ids. The list is fixed for the engine's lifetime.
  ///
  /// ### Returns
  /// The sources in resolution order, possibly empty.
  List<MigrationSource> getSources();

  /// The component that orders, filters and reconciles available migrations
  /// against the history.
  ///
  /// It turns the raw available list into the execution list, applying target
  /// and cherry-pick filters, out-of-order rules and repeatable checksum
  /// semantics. The engine calls it once per run.
  ///
  /// ### Returns
  /// The configured resolver.
  MigrationResolver getResolver();

  /// The algorithm that fingerprints migrations for history integrity.
  ///
  /// The engine computes a checksum when it records a migration, and
  /// validation compares the recorded value with a freshly computed one to
  /// detect edits. Every migration in one history table must use the same
  /// algorithm or old rows look modified.
  ///
  /// ### Returns
  /// The configured checksum strategy.
  MigrationChecksum getChecksumStrategy();

  /// The lifecycle hooks fired around a run and around each migration.
  ///
  /// The engine sorts them by [MigrationCallback.getOrder] and awaits them one
  /// at a time. They are the extension point for auditing, logging or seeding
  /// data.
  ///
  /// ### Returns
  /// The configured callbacks in their original order, possibly empty.
  List<MigrationCallback> getCallbacks();

  /// The configuration that drives this engine.
  ///
  /// It carries the mode, target and cherry-pick filters, validation toggles,
  /// lock retries, placeholder settings and the rest of
  /// `jetleaf.data.migration.*`. Both the engine and its collaborators read
  /// it.
  ///
  /// ### Returns
  /// The active properties object.
  MigrationProperties getProperties();

  /// The factory that creates the operations handle migrations execute with.
  ///
  /// It is called once per run with the client and placeholder replacer, and
  /// its result is passed to `Migration.up`/`down` and to callbacks. Replace
  /// the pod to intercept statement execution.
  ///
  /// ### Returns
  /// The configured operations factory.
  MigrationOperationsFactory getOperationsFactory();

  /// The version arithmetic shared by the engine's services.
  ///
  /// It computes the baseline version, the highest applied and available
  /// versions, and the next version for generation, so ordering rules live in
  /// one place instead of being reimplemented per operation.
  ///
  /// ### Returns
  /// The version helper used by this engine.
  MigrationVersionSupport getVersionSupport();

  /// The operation configured for the next run.
  ///
  /// It is read from [MigrationProperties.mode] and dispatched by the strategy
  /// through `execute`. [MigrationMode.none] means the run is skipped
  /// entirely.
  ///
  /// ### Returns
  /// The configured [MigrationMode].
  MigrationMode getMode();

  /// Checks the schema history against the supplied migrations without
  /// applying anything.
  ///
  /// It resolves every source, rejects duplicate ids, loads the history and
  /// reports as errors: failed rows, applied migrations that are missing or
  /// future, checksum changes, and pending migrations older than the newest
  /// applied one when out-of-order execution is disabled. Ignored patterns and
  /// the missing/future toggles suppress the corresponding reports.
  ///
  /// ### Returns
  /// A [MigrationResult] with mode `validate` and one entry per known
  /// migration in [MigrationResult.getInfos].
  ///
  /// ### Throws
  /// `MigrationException` listing every inconsistency found.
  Future<MigrationResult> validate();

  /// Reports the current state of every known migration without changing
  /// anything.
  ///
  /// It pairs each supplied migration with its history row, when present, and
  /// assigns a state such as pending, applied, failed or changed. History rows
  /// that no longer have a supplied migration are added as historical entries.
  /// Unlike [validate], it never throws on an inconsistent history; it reports
  /// it.
  ///
  /// ### Returns
  /// A [MigrationResult] with mode `info` and the state views sorted by
  /// version in [MigrationResult.getInfos].
  Future<MigrationResult> info();
}
