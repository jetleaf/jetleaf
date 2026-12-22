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

import '../../dialect/base/database_dialect.dart';
import '../../driver/client/database_client.dart';
import './migration_engine_factory.dart';
import '../configuration/migration_customization.dart';
import './configurable_migration_engine.dart';
import './default_migration_engine.dart';
import '../configuration/migration_properties.dart';

/// {@template jetleaf_data_migration_engine_default_migration_engine_factory_type}
/// The default [MigrationEngineFactory]: it builds a [DefaultMigrationEngine].
///
/// It is the seam between configuration and the engine. The initializer
/// resolves the client, dialect, properties and a [MigrationCustomization],
/// and this factory turns them into one engine, wiring every customization
/// collaborator (history repository, lock manager, sources, resolver,
/// checksum, callbacks, placeholders, operations factory and the optional
/// generator/entity-type provider).
///
/// Register a different factory pod to build a different engine.
/// {@endtemplate}
final class DefaultMigrationEngineFactory implements MigrationEngineFactory {
  /// {@template jetleaf_data_migration_engine_default_migration_engine_factory_class}
  /// Reflective [Class] handle for [DefaultMigrationEngineFactory].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DefaultMigrationEngineFactory> CLASS = Class<DefaultMigrationEngineFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_engine_default_migration_engine_factory_constructor}
  /// Creates the stateless factory.
  ///
  /// It has no configuration: everything comes from the arguments of
  /// `create`.
  ///
  /// {@macro jetleaf_data_migration_engine_default_migration_engine_factory_type}
  ///
  /// ### See Also
  /// - [MigrationEngineFactory] for the contract it implements.
  /// - [DefaultMigrationEngine] for the engine it builds.
  /// {@endtemplate}
  const DefaultMigrationEngineFactory();

  @override
  ConfigurableMigrationEngine create({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
    required MigrationCustomization customization,
  }) => DefaultMigrationEngine(
    client: client,
    dialect: dialect,
    historyRepository: customization.historyRepository,
    lockManager: customization.lockManager,
    sources: customization.sources,
    resolver: customization.resolver,
    checksum: customization.checksum,
    callbacks: customization.callbacks,
    properties: properties,
    placeholders: customization.placeholders,
    operationsFactory: customization.operationsFactory,
    generator: customization.generator,
    entityTypeProvider: customization.entityTypeProvider,
  );
}