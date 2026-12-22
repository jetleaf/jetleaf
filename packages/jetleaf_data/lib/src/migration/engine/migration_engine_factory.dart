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
import '../configuration/migration_customization.dart';
import './configurable_migration_engine.dart';
import '../configuration/migration_properties.dart';

/// {@template jetleaf_data_migration_engine_migration_engine_factory_type}
/// Creates the [ConfigurableMigrationEngine] a migration run uses.
///
/// It is the seam between the assembled configuration and the engine: the
/// initializer resolves the client, dialect, properties and a
/// [MigrationCustomization], then calls [create]. Replace this pod to supply a
/// different engine implementation without touching the lifecycle
/// integration.
///
/// ### Contract and invariants
/// - [create] returns a new, fully configured engine; the initializer does not
///   configure it afterwards.
/// - The engine must use the client and dialect it is given, so statements and
///   transaction handling stay consistent with the rest of the run.
///
/// ### See Also
/// - [ConfigurableMigrationEngine] for the engine contract.
/// - [MigrationCustomization] for the collaborators passed in.
/// {@endtemplate}
abstract interface class MigrationEngineFactory {
  /// {@template jetleaf_data_migration_engine_migration_engine_factory_class}
  /// Reflective [Class] handle for [MigrationEngineFactory].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<MigrationEngineFactory> CLASS = Class<MigrationEngineFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_engine_migration_engine_factory_create}
  /// Builds a fully configured engine from the run's infrastructure and
  /// customization.
  ///
  /// It is called once by the initializer after every `MigrationConfigurer`
  /// has run, so [customization] already holds the final collaborators. The
  /// factory is responsible for wiring them into the engine it returns.
  ///
  /// ### Parameters
  /// - [client]: the database client statements execute against.
  /// - [dialect]: the dialect that renders them.
  /// - [properties]: the active `jetleaf.data.migration.*` configuration.
  /// - [customization]: the history repository, lock manager, sources,
  ///   resolver, checksum, callbacks, placeholders, operations factory and
  ///   optional generator/entity-type provider.
  ///
  /// ### Returns
  /// A [ConfigurableMigrationEngine] ready for the strategy to run.
  ///
  /// ### Notes
  /// The default implementation returns a `DefaultMigrationEngine` and reads
  /// every collaborator from [customization]; a replacement may honor only the
  /// ones it needs.
  ///
  /// ### Throws
  /// Whatever the engine constructor throws for invalid collaborators; the
  /// contract itself adds no validation.
  ///
  /// ### See Also
  /// - `DefaultMigrationEngineFactory` for the default implementation.
  /// - [MigrationEngineFactory] for the contract this method belongs to.
  /// {@endtemplate}
  ConfigurableMigrationEngine create({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
    required MigrationCustomization customization,
  });
}