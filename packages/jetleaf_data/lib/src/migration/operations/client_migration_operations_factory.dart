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

import '../../driver/database_client.dart';
import 'migration_operations_factory.dart';
import '../helpers/placeholder_replacer.dart';
import '../core/migration.dart';
import 'client_migration_operations.dart';

/// {@template jetleaf_client_migration_operations_factory}
/// Default [MigrationOperationsFactory] producing [ClientMigrationOperations].
/// {@endtemplate}
final class ClientMigrationOperationsFactory implements MigrationOperationsFactory {
  /// Reflective [Class] handle for [ClientMigrationOperationsFactory].
  static final Class<ClientMigrationOperationsFactory> CLASS = Class<ClientMigrationOperationsFactory>(null, PackageNames.DATA);
  /// {@macro jetleaf_client_migration_operations_factory}
  const ClientMigrationOperationsFactory();

  @override
  MigrationOperations create(DatabaseClient client, PlaceholderReplacer placeholders) =>
      ClientMigrationOperations(client, placeholders);
}
