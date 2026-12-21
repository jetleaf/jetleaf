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
import './migration_initializer.dart';

/// {@template jetleaf_migration_repository_context_participant}
/// Runs the migration initializer as a [RepositoryContextParticipant].
///
/// The repository context calls [onRepositoryContextReady] once it is ready
/// and [onRepositoryContextHotReload] when its configuration changes.
/// [onRepositoryContextDestroy] does nothing, because the initializer owns no
/// resources that this participant must release.
///
/// ### Contract and invariants
/// - Without an injected [ApplicationContext], every hook is a no-op.
/// - Hooks are also no-ops when the context has no [MigrationInitializer] pod.
/// - A hot reload forces the initializer to run again; the ready pass does not.
///
/// ### See Also
/// - [MigrationInitializer]
/// - [RepositoryContextParticipant]
/// {@endtemplate}
final class MigrationRepositoryContextParticipant implements RepositoryContextParticipant, ApplicationContextAware {
  /// Reflective [Class] handle for [MigrationRepositoryContextParticipant].
  static final Class<MigrationRepositoryContextParticipant> CLASS =
      Class<MigrationRepositoryContextParticipant>(null, PackageNames.DATA);

  /// The application context injected through [setApplicationContext].
  ///
  /// It is `null` until the context is injected; [_run] returns early while it
  /// is `null`.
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

  /// Runs the migration initializer, forcing it when [force] is set.
  ///
  /// Steps:
  /// 1. Returns when no [ApplicationContext] has been injected.
  /// 2. Returns when the context has no [MigrationInitializer] pod.
  /// 3. Resolves the initializer and awaits
  ///    [MigrationInitializer.runIfNeeded].
  ///
  /// ### Parameters
  /// - [force]: re-run even after a completed run; `true` on hot reload,
  ///   `false` on the ready pass.
  Future<void> _run({required bool force}) async {
    final applicationContext = _context;
    if (applicationContext == null) return;
    if (!await applicationContext.containsType(MigrationInitializer.CLASS)) return;

    final initializer = await applicationContext.get(MigrationInitializer.CLASS);
    await initializer.runIfNeeded(force: force);
  }
}