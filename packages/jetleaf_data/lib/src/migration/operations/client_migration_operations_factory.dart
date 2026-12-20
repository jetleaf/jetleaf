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

import '../../driver/client/database_client.dart';
import './migration_operations_factory.dart';
import '../helpers/placeholder_replacer.dart';
import '../core/migration.dart';
import './client_migration_operations.dart';

/// {@template jetleaf_client_migration_operations_factory}
/// Default [MigrationOperationsFactory] that builds [ClientMigrationOperations].
///
/// It is the bridge between the migration engine and a concrete
/// [DatabaseClient]. The engine resolves it from the pod container (falling
/// back to a `const` instance) and calls [create] once per run with the client
/// it already holds and the run's [PlaceholderReplacer]. The returned
/// operations are the only channel a migration has to the database, so
/// replacing this binding changes how every migration executes for the whole
/// run.
///
/// The factory is stateless: it keeps no client, connection or configuration.
/// All of that arrives through [create], which makes one instance safe to share
/// across runs.
///
/// ### Contract and invariants
/// - [create] never returns `null` and never caches: each call builds a fresh
///   [ClientMigrationOperations] over the client it was given.
/// - The returned operations share the client's connection and transaction;
///   they neither open nor close one.
/// - The factory itself never touches the database.
///
/// ### Notes
/// - Document operations on the result bypass placeholder expansion; only SQL
///   statements are expanded.
/// - A custom binding can wrap, log or restrict the operations without
///   changing the migrations themselves.
///
/// ### See Also
/// - [MigrationOperationsFactory] for the contract this implements.
/// - [ClientMigrationOperations] for the operations it builds.
/// - [MigrationOperations] for what a migration can call.
/// {@endtemplate}
final class ClientMigrationOperationsFactory implements MigrationOperationsFactory {
  /// {@template jetleaf_client_migration_operations_factory_class_handle}
  /// Reflective [Class] handle for [ClientMigrationOperationsFactory].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the
  /// represented type and its owning package without `dart:mirrors`. The handle
  /// is registered in the materialized runtime registry, so `Class<T>()`
  /// equality and pod lookups can find this factory by type. The migration
  /// initializer relies on exactly that lookup when it chooses the operations
  /// factory for a run.
  ///
  /// It is a `static final`, initialized once when the library loads, and is
  /// tagged with [PackageNames.DATA] because the class ships in `jetleaf_data`.
  ///
  /// ### See Also
  /// - [Class]
  /// - [MigrationOperationsFactory.CLASS]
  /// {@endtemplate}
  static final Class<ClientMigrationOperationsFactory> CLASS = Class<ClientMigrationOperationsFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_client_migration_operations_factory_constructor}
  /// Creates a stateless factory.
  ///
  /// Because the factory keeps no state, the constructor is `const` and the
  /// container can share a single instance. It takes no arguments: the client
  /// and the replacer are supplied per run to [create].
  ///
  /// ### Example
  /// ```dart
  /// const factory = ClientMigrationOperationsFactory();
  /// final operations = factory.create(client, placeholders);
  /// ```
  ///
  /// ### See Also
  /// - [ClientMigrationOperations]
  /// {@endtemplate}
  const ClientMigrationOperationsFactory();

  @override
  MigrationOperations create(DatabaseClient client, PlaceholderReplacer placeholders) =>
      ClientMigrationOperations(client, placeholders);
}
