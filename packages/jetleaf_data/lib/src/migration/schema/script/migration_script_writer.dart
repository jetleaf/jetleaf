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

import '../../../dialect/sql_dialect.dart';
import '../../../mapping/entity_metadata.dart';
import '../diff/schema_diff.dart';

/// {@template jetleaf_migration_script_writer}
/// Renders a [SchemaDiff] into executable DDL statements.
///
/// Implementations receive the entity metadata for the current application
/// model so they can reuse the dialect's `CREATE TABLE`, `ADD COLUMN`, and
/// index builders instead of re-deriving DDL from the snapshot.
/// {@endtemplate}
abstract interface class MigrationScriptWriter {
  /// Reflective [Class] handle for [MigrationScriptWriter].
  static final Class<MigrationScriptWriter> CLASS = Class<MigrationScriptWriter>(null, PackageNames.DATA);

  /// Renders [diff] for [entities] using [dialect].
  ///
  /// [entities] is keyed by lowercase physical table name.
  List<String> write(
    SchemaDiff diff, {
    required Map<String, EntityMetadata<dynamic>> entities,
    required SqlDialect dialect,
  });
}
