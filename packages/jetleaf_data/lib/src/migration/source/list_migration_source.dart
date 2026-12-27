import 'package:jetleaf_core/lang.dart';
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

import './migration_source.dart';
import '../core/migration.dart';

/// {@template jetleaf_data_migration_source_list_migration_source}
/// A [MigrationSource] backed by an explicit list of migrations.
///
/// It is the simplest source: it returns exactly the migrations it was given,
/// with no discovery, parsing or filtering. `DefaultMigrationRunner` uses it
/// internally to expose the migrations passed to its `migrate` and `validate`
/// methods to an engine, and it is convenient for tests and for programmatically
/// assembled migrations.
///
/// The iterable is materialized and made unmodifiable at construction, so a lazy
/// iterable is evaluated once, and [resolve] returns that same unmodifiable list
/// on every call.
/// {@endtemplate}
final class ListMigrationSource implements MigrationSource {
  /// {@template jetleaf_data_migration_source_list_migration_source_class}
  /// Reflective [Class] handle for [ListMigrationSource].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the owning package instead of relying on `dart:mirrors`. The pod
  /// registry uses the handle to look the source up and compare it by type, so
  /// an application can register or inject it as a `MigrationSource` without
  /// reflection.
  /// {@endtemplate}
  static final Class<ListMigrationSource> CLASS = Class<ListMigrationSource>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_source_list_migration_source_migrations}
  /// The migrations supplied at construction, in order.
  ///
  /// They are wrapped with [List.unmodifiable], so neither this source nor a
  /// caller can add, remove or reorder entries after construction. [resolve]
  /// hands the same list back, so callers must not expect a fresh copy.
  /// {@endtemplate}
  final List<Migration> _migrations;

  /// {@template jetleaf_data_migration_source_list_migration_source_constructor}
  /// Creates a list source over [migrations].
  ///
  /// ### Parameters
  /// - [migrations]: the migrations to expose, in order. The iterable is
  ///   materialized once here, so a lazy iterable is evaluated at construction
  ///   rather than on every [resolve].
  ///
  /// The resulting source is immutable: later changes to the original iterable
  /// are not visible. See [ListMigrationSource] for the type-level contract.
  /// {@endtemplate}
  ListMigrationSource(Iterable<Migration> migrations) : _migrations = List.unmodifiable(migrations);

  @override
  String getName() => 'list';

  @override
  Future<List<Migration>> resolve() async => _migrations;
}