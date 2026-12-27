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

import '../../../mapping/entity_metadata.dart';
import '../../../dialect/base/database_dialect.dart';
import '../diff/schema_diff.dart';

/// {@template jetleaf_migration_script_writer}
/// Renders a [SchemaDiff] into executable DDL statements.
///
/// This is the last step of entity-driven migration: the differ produced an
/// ordered diff, and the writer turns it into SQL (or SQL comments) that a
/// migration runner executes. Implementations receive the entity metadata for
/// the current application model so they can reuse the dialect's
/// `CREATE TABLE`, `ADD COLUMN`, and index builders instead of re-deriving DDL
/// from the snapshot. The default implementation is
/// `DefaultMigrationScriptWriter`.
///
/// ### Contract and invariants
/// - Statements are returned in diff order and are meant to be executed
///   sequentially.
/// - A change whose table has no matching entity metadata is still rendered,
///   from the snapshot alone, using escaped raw SQL, except where no statement
///   can be derived without metadata.
/// - A change that cannot be expressed portably is returned as a comment, not
///   silently skipped, so a human can finish the migration.
/// - The writer does not execute anything and does not touch a database.
///
/// ### See Also
/// - [SchemaDiff]
/// - [SchemaChange]
/// - `SqlDialect`
/// {@endtemplate}
abstract interface class MigrationScriptWriter {
  /// {@template jetleaf_migration_script_writer_class}
  /// Reflective [Class] handle for [MigrationScriptWriter].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, pairing the Dart type
  /// with its owning package. It is used for type-token lookups and equality
  /// without `dart:mirrors`, and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MigrationScriptWriter> CLASS = Class<MigrationScriptWriter>(null, PackageNames.DATA);

  /// {@template jetleaf_migration_script_writer_write}
  /// Renders [diff] for [entities] using [dialect].
  ///
  /// The returned list is the migration body: a runner joins it with statement
  /// separators and executes it in order. Comments are kept in place so the
  /// generated script stays readable and the manual steps are not lost.
  ///
  /// ### Parameters
  /// - [diff]: the ordered changes to render.
  /// - [entities]: the entity metadata for the current model, keyed by
  ///   lowercase physical table name. A lookup miss falls back to snapshot-only
  ///   SQL.
  /// - [dialect]: the SQL dialect used for quoting and statement builders.
  ///
  /// ### Returns
  /// The ordered DDL statements. Entries may be SQL comments such as
  /// `-- MANUAL REVIEW:` when a change cannot be automated.
  /// {@endtemplate}
  List<String> write(
    SchemaDiff diff, {
    required Map<String, EntityMetadata<dynamic>> entities,
    required DatabaseDialect dialect,
  });
}