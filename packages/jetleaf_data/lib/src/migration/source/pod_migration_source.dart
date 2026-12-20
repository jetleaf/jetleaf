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

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';

import 'migration_source.dart';
import '../core/migration.dart';

/// {@template jetleaf_pod_migration_source}
/// [MigrationSource] that discovers every [Migration] pod in the application
/// context.
///
/// Migrations are ordinary pods, so they can use constructor injection and
/// any Jetleaf lifecycle hook. Register them with `@Component()`, `@Service()`,
/// or a `@Pod()` factory method.
/// {@endtemplate}
final class PodMigrationSource implements MigrationSource {
  /// Reflective [Class] handle for [PodMigrationSource].
  static final Class<PodMigrationSource> CLASS = Class<PodMigrationSource>(null, PackageNames.DATA);
  final ApplicationContext _context;

  /// {@macro jetleaf_pod_migration_source}
  const PodMigrationSource(this._context);

  @override
  String getName() => 'pod';

  @override
  Future<List<Migration>> resolve() async {
    final pods = await _context.getPodsOf<Migration>(Migration.CLASS);
    return pods.values.toList(growable: false);
  }
}
