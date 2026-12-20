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

import 'migration_source.dart';
import '../core/migration.dart';

/// {@template jetleaf_list_migration_source}
/// [MigrationSource] backed by an explicit list, used by `MigrationRunner`.
/// {@endtemplate}
final class ListMigrationSource implements MigrationSource {
  /// Reflective [Class] handle for [ListMigrationSource].
  static final Class<ListMigrationSource> CLASS = Class<ListMigrationSource>(null, PackageNames.DATA);
  final List<Migration> _migrations;

  /// {@macro jetleaf_list_migration_source}
  ListMigrationSource(Iterable<Migration> migrations) : _migrations = List.unmodifiable(migrations);

  @override
  String getName() => 'list';

  @override
  Future<List<Migration>> resolve() async => _migrations;
}
