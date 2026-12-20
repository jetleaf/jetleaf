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

import '../../driver/database_client.dart';
import '../helpers/placeholder_replacer.dart';
import '../core/migration.dart';

/// {@template jetleaf_migration_operations_factory}
/// Creates the [MigrationOperations] handed to `Migration.up` and
/// `Migration.down`.
///
/// Replace this pod to intercept or extend migration execution (for example to
/// add statement logging, metrics, or a sandboxed client).
/// {@endtemplate}
abstract interface class MigrationOperationsFactory {
  /// Reflective [Class] handle for [MigrationOperationsFactory].
  static final Class<MigrationOperationsFactory> CLASS =
      Class<MigrationOperationsFactory>(null, PackageNames.DATA);

  /// Creates operations for [client], resolving placeholders with
  /// [placeholders].
  MigrationOperations create(DatabaseClient client, PlaceholderReplacer placeholders);
}
