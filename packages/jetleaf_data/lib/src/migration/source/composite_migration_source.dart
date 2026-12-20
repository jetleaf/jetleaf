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

/// {@template jetleaf_composite_migration_source}
/// [MigrationSource] that aggregates several other sources.
/// {@endtemplate}
final class CompositeMigrationSource implements MigrationSource {
  /// Reflective [Class] handle for [CompositeMigrationSource].
  static final Class<CompositeMigrationSource> CLASS = Class<CompositeMigrationSource>(null, PackageNames.DATA);
  final List<MigrationSource> _sources;

  /// {@macro jetleaf_composite_migration_source}
  const CompositeMigrationSource([this._sources = const []]);

  @override
  String getName() => 'composite(${_sources.map((source) => source.getName()).join(',')})';

  @override
  Future<List<Migration>> resolve() async {
    final migrations = <Migration>[];
    for (final source in _sources) {
      migrations.addAll(await source.resolve());
    }
    return migrations;
  }
}
