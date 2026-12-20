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

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';

import '../../core/context/repository_context.dart';
import '../../core/context/repository_context_participant.dart';
import 'migration_initializer.dart';

/// {@template jetleaf_migration_repository_context_participant}
/// Runs the migration initializer as a [RepositoryContextParticipant].
/// {@endtemplate}
final class MigrationRepositoryContextParticipant implements RepositoryContextParticipant, ApplicationContextAware {
  /// Reflective [Class] handle for [MigrationRepositoryContextParticipant].
  static final Class<MigrationRepositoryContextParticipant> CLASS =
      Class<MigrationRepositoryContextParticipant>(null, PackageNames.DATA);

  ApplicationContext? _context;

  /// {@macro jetleaf_migration_repository_context_participant}
  MigrationRepositoryContextParticipant();

  @override
  void setApplicationContext(ApplicationContext applicationContext) => _context = applicationContext;

  @override
  int getOrder() => 0;

  @override
  Future<void> onRepositoryContextReady(RepositoryContext context) => _run(force: false);

  @override
  Future<void> onRepositoryContextHotReload(RepositoryContext context, HotReloadDelta delta) => _run(force: true);

  @override
  Future<void> onRepositoryContextDestroy(RepositoryContext context) async {}

  Future<void> _run({required bool force}) async {
    final applicationContext = _context;
    if (applicationContext == null) return;
    if (!await applicationContext.containsType(MigrationInitializer.CLASS)) return;

    final initializer = await applicationContext.get(MigrationInitializer.CLASS);
    await initializer.runIfNeeded(force: force);
  }
}