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
import '../configuration/migration_customization.dart';
import 'configurable_migration_engine.dart';
import '../configuration/migration_properties.dart';

/// {@template jetleaf_migration_engine_factory}
/// Creates the [MigrationEngine] used by the initializer.
///
/// Replace this pod to supply a different engine implementation without
/// touching the lifecycle integration.
/// {@endtemplate}
abstract interface class MigrationEngineFactory {
  /// Reflective [Class] handle for [MigrationEngineFactory].
  static final Class<MigrationEngineFactory> CLASS =
      Class<MigrationEngineFactory>(null, PackageNames.DATA);

  /// Creates an engine for [client] and [dialect] from [customization].
  ConfigurableMigrationEngine create({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
    required MigrationCustomization customization,
  });
}
