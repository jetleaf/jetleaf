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

import '../../dialect/database_dialect.dart';
import '../../driver/database_client.dart';
import 'migration_engine_factory.dart';
import '../configuration/migration_customization.dart';
import 'configurable_migration_engine.dart';
import 'default_migration_engine.dart';
import '../configuration/migration_properties.dart';

/// {@template jetleaf_default_migration_engine_factory}
/// Default [MigrationEngineFactory] that constructs a [MigrationEngine].
/// {@endtemplate}
final class DefaultMigrationEngineFactory implements MigrationEngineFactory {
  /// Reflective [Class] handle for [DefaultMigrationEngineFactory].
  static final Class<DefaultMigrationEngineFactory> CLASS = Class<DefaultMigrationEngineFactory>(null, PackageNames.DATA);
  /// {@macro jetleaf_default_migration_engine_factory}
  const DefaultMigrationEngineFactory();

  @override
  ConfigurableMigrationEngine create({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
    required MigrationCustomization customization,
  }) =>
      DefaultMigrationEngine(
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
