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

/// {@template jetleaf_data_migration_engine_migration_engine_type}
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
/// The getters are the engine's wiring made visible: the client and dialect the
/// statements run on, the history store and lock that serialize runs, the
/// sources migrations come from, and the resolver, checksum, callbacks,
/// properties, operations factory and version helper that shape a run. Services
/// such as the strategy and the maintenance operations read them instead of
/// holding their own copies.
///
/// ### Contract and invariants
/// - The collaborators returned by the getters are the ones the engine was
///   built with and do not change for its lifetime.
/// - [validate] and [info] only read: they initialize and inspect the history
///   but never write rows.
/// - Every mutating operation is declared on a sub-contract, not here.
/// - Implementations may be used by more than one service at a time, so the
///   getters must be safe to call concurrently.
///
/// ### See Also
/// - `ConfigurableMigrationEngine` for the composed contract.
/// - [MigrationProperties] for the configuration the getters expose.
/// - [MigrationResult] for the value [validate] and [info] return.
/// {@endtemplate}
abstract interface class MigrationEngine {
  /// {@template jetleaf_data_migration_engine_migration_engine_class}
  /// Reflective [Class] handle for [MigrationEngine].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// The value is a `static final`, created once per isolate and shared by
  /// every implementation of the contract. Use it to register or look up the
  /// engine type in the pod container instead of relying on runtime type
  /// reflection.
  /// {@endtemplate}
  static final Class<MigrationEngine> CLASS = Class<MigrationEngine>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_engine_migration_engine_get_client}
  /// The low-level client every statement of a run executes against.
  ///
  /// It is the same [DatabaseClient] the initializer resolved from the
  /// application context, so migrations, callbacks and the history repository
  /// share one connection. The engine reads it to open transactions and to
  /// hand it to the operations factory.
  ///
  /// ### Returns
  /// The client backing this engine.
  ///
  /// ### See Also
  /// - [getOperationsFactory], which receives this client.
  /// - [getDialect] for the component that renders the statements it executes.
  /// {@endtemplate}
  DatabaseClient getClient();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_dialect}
  /// The dialect that renders SQL, DDL and document queries for the connected
  /// database.
  ///
  /// The engine uses it to decide whether a run is SQL-backed (which gates
  /// transactions and grouping) and the operations factory uses it to build
  /// the handle passed to `Migration.up` and `down`.
  ///
  /// ### Returns
  /// The dialect backing this engine.
  ///
  /// ### See Also
  /// - [getClient] for the connection the dialect targets.
  /// - [getOperationsFactory] for the component that consumes it.
  /// {@endtemplate}
  DatabaseDialect getDialect();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_history_repository}
  /// The store of schema history: one row per applied, failed or baseline
  /// migration.
  ///
  /// The engine reads it to know what already ran, writes it after each
  /// migration, and the maintenance operations repair or drop it. For SQL
  /// stores the lock table sits beside it.
  ///
  /// ### Returns
  /// The history repository backing this engine.
  ///
  /// ### See Also
  /// - [getLockManager] for the lock that serializes access to it.
  /// - [MigrationMode.repair] and [MigrationMode.clean] for the operations
  ///   that modify it.
  /// {@endtemplate}
  MigrationHistoryRepository getHistoryRepository();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_lock_manager}
  /// The lock that serializes runs across application instances.
  ///
  /// The engine acquires it before applying or maintaining anything and
  /// releases it in a `finally` block, so two instances cannot alter the same
  /// history at once. The default is a no-op lock, which is safe only when one
  /// instance migrates at a time.
  ///
  /// ### Returns
  /// The configured lock manager.
  ///
  /// ### Notes
  /// A no-op lock succeeds immediately and protects nothing. Configure a
  /// database-backed lock when several instances share one schema.
  ///
  /// ### See Also
  /// - [getHistoryRepository] for the store the lock guards.
  /// - [MigrationProperties.lockRetryCount] for how often acquisition is
  ///   retried.
  /// {@endtemplate}
  MigrationLockManager getLockManager();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_sources}
  /// Where the available migrations come from.
  ///
  /// Each [MigrationSource] resolves its own set (files, Dart classes,
  /// generated diffs) and the engine concatenates them in order before
  /// rejecting duplicate ids. The list is fixed for the engine's lifetime.
  ///
  /// ### Returns
  /// The sources in resolution order, possibly empty.
  ///
  /// ### Notes
  /// An empty list means nothing can be migrated, validated against or
  /// generated from. Duplicate identities across sources are rejected when the
  /// engine resolves them, not when this list is read.
  ///
  /// ### See Also
  /// - [getResolver] for the component that filters the resolved set.
  /// {@endtemplate}
  List<MigrationSource> getSources();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_resolver}
  /// The component that orders, filters and reconciles available migrations
  /// against the history.
  ///
  /// It turns the raw available list into the execution list, applying target
  /// and cherry-pick filters, out-of-order rules and repeatable checksum
  /// semantics. The engine calls it once per run.
  ///
  /// ### Returns
  /// The configured resolver.
  ///
  /// ### See Also
  /// - [getSources] for where the available list comes from.
  /// - [getChecksumStrategy] for the fingerprints repeatable semantics use.
  /// {@endtemplate}
  MigrationResolver getResolver();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_checksum_strategy}
  /// The algorithm that fingerprints migrations for history integrity.
  ///
  /// The engine computes a checksum when it records a migration, and
  /// validation compares the recorded value with a freshly computed one to
  /// detect edits. Every migration in one history table must use the same
  /// algorithm or old rows look modified.
  ///
  /// ### Returns
  /// The configured checksum strategy.
  ///
  /// ### Notes
  /// Repeatable migrations are exempt from the comparison during validation:
  /// they are expected to change and are re-applied when their checksum does.
  ///
  /// ### See Also
  /// - [getResolver] for the component that consumes repeatable checksums.
  /// {@endtemplate}
  MigrationChecksum getChecksumStrategy();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_callbacks}
  /// The lifecycle hooks fired around a run and around each migration.
  ///
  /// The engine sorts them by [MigrationCallback.getOrder] and awaits them one
  /// at a time. They are the extension point for auditing, logging or seeding
  /// data.
  ///
  /// ### Returns
  /// The configured callbacks in their original order, possibly empty.
  ///
  /// ### Notes
  /// The list is not sorted here; sorting happens per run, so callers see the
  /// order they were configured with.
  ///
  /// ### See Also
  /// - [MigrationCallback] for the hook contract.
  /// {@endtemplate}
  List<MigrationCallback> getCallbacks();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_properties}
  /// The configuration that drives this engine.
  ///
  /// It carries the mode, target and cherry-pick filters, validation toggles,
  /// lock retries, placeholder settings and the rest of
  /// `jetleaf.data.migration.*`. Both the engine and its collaborators read
  /// it.
  ///
  /// ### Returns
  /// The active properties object.
  ///
  /// ### See Also
  /// - [getMode] for the one property that selects the operation.
  /// - [MigrationProperties] for every setting it carries.
  /// {@endtemplate}
  MigrationProperties getProperties();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_operations_factory}
  /// The factory that creates the operations handle migrations execute with.
  ///
  /// It is called once per run with the client and placeholder replacer, and
  /// its result is passed to `Migration.up`/`down` and to callbacks. Replace
  /// the pod to intercept statement execution.
  ///
  /// ### Returns
  /// The configured operations factory.
  ///
  /// ### See Also
  /// - [getClient] for the client it receives.
  /// - [getProperties] for the placeholder settings used to build the handle.
  /// {@endtemplate}
  MigrationOperationsFactory getOperationsFactory();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_version_support}
  /// The version arithmetic shared by the engine's services.
  ///
  /// It computes the baseline version, the highest applied and available
  /// versions, and the next version for generation, so ordering rules live in
  /// one place instead of being reimplemented per operation.
  ///
  /// ### Returns
  /// The version helper used by this engine.
  ///
  /// ### See Also
  /// - `MigrationVersion` for the parsed version value it works with.
  /// {@endtemplate}
  MigrationVersionSupport getVersionSupport();

  /// {@template jetleaf_data_migration_engine_migration_engine_get_mode}
  /// The operation configured for the next run.
  ///
  /// It is read from [MigrationProperties.mode] and dispatched by the strategy
  /// through `execute`. [MigrationMode.none] means the run is skipped
  /// entirely.
  ///
  /// ### Returns
  /// The configured [MigrationMode].
  ///
  /// ### See Also
  /// - [MigrationMode] for every operation value.
  /// {@endtemplate}
  MigrationMode getMode();

  /// {@template jetleaf_data_migration_engine_migration_engine_validate}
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
  ///
  /// ### See Also
  /// - [info] for the same state view without the exception.
  /// {@endtemplate}
  Future<MigrationResult> validate();

  /// {@template jetleaf_data_migration_engine_migration_engine_info}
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
  ///
  /// ### See Also
  /// - [validate] for the same state view as an error check.
  /// {@endtemplate}
  Future<MigrationResult> info();
}