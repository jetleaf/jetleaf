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

import '../../driver/client/database_client.dart';
import '../helpers/placeholder_replacer.dart';
import '../core/migration.dart';

/// {@template jetleaf_data_migration_operations_migration_operations_factory}
/// SPI that creates the [MigrationOperations] handed to [Migration.up] and
/// [Migration.down].
///
/// The engine calls [create] once per run with the client it is already using
/// and the run's placeholder replacer. The returned object is the only channel
/// a migration has to the database, so an implementation decides what a
/// migration is allowed to do.
///
/// The pod container resolves the factory by [CLASS];
/// `ClientMigrationOperationsFactory` is the default binding. Replace it to
/// intercept or extend migration execution, for example to add statement
/// logging, metrics, or a sandboxed client.
///
/// ### Contract and invariants
/// - [create] returns a ready-to-use operations object; it never returns
///   `null`.
/// - Implementations must not open or close connections: the client and its
///   transaction are owned by the engine.
/// - The returned operations must be bound to the given client, so a migration
///   can never reach a different connection.
///
/// ### See Also
/// - [MigrationOperations] for what the result must provide.
/// - [DatabaseClient] for the client the operations wrap.
/// - [PlaceholderReplacer] for the expansion the operations apply.
/// {@endtemplate}
abstract interface class MigrationOperationsFactory {
  /// {@template jetleaf_data_migration_operations_migration_operations_factory_class_handle}
  /// Reflective [Class] handle for [MigrationOperationsFactory].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the
  /// represented type and its owning package without `dart:mirrors`. The handle
  /// is registered in the materialized runtime registry, so `Class<T>()`
  /// equality and pod lookups can find this interface by type. The migration
  /// initializer uses it to select the configured factory.
  ///
  /// It is a `static final`, initialized once when the library loads, and is
  /// tagged with [PackageNames.DATA] because the interface ships in
  /// `jetleaf_data`.
  ///
  /// ### See Also
  /// - [Class]
  /// - [MigrationOperations.CLASS]
  /// {@endtemplate}
  static final Class<MigrationOperationsFactory> CLASS = Class<MigrationOperationsFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_operations_migration_operations_factory_create}
  /// Creates the operations for one migration run.
  ///
  /// It is called once per run, after the client is connected and inside
  /// whatever transaction the engine started. Its result is passed to every
  /// migration executed in that run.
  ///
  /// ### Parameters
  /// - [client]: the driver client the operations execute against. It is
  ///   already connected and inside the engine's transaction; implementations
  ///   must not close it or commit its transaction.
  /// - [placeholders]: expands `${...}` in SQL before execution. The engine
  ///   builds it from the run's `MigrationProperties`, and it is never `null`.
  ///
  /// ### Returns
  /// A [MigrationOperations] bound to [client] and [placeholders]. It is never
  /// `null`.
  ///
  /// ### Contract and invariants
  /// - Implementations may wrap, log or restrict the operations, but writes
  ///   must still reach [client].
  /// - The call must not start or end a transaction.
  ///
  /// ### See Also
  /// - [MigrationOperations]
  /// - [PlaceholderReplacer]
  /// {@endtemplate}
  MigrationOperations create(DatabaseClient client, PlaceholderReplacer placeholders);
}