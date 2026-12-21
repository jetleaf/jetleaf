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

import './repository_context.dart';

/// {@template jetleaf_repository_context_participant}
/// Extension point invoked by [RepositoryContext] during startup, hot reload
/// and shutdown.
///
/// Participants replace direct dependencies from the repository context on
/// higher-level subsystems (migrations, schema synchronization, custom
/// initialization). They are registered as pods and executed in ascending
/// [getOrder].
///
/// ### Hook order
/// 1. [onRepositoryContextReady] once after startup.
/// 2. [onRepositoryContextHotReload] after a qualifying reload.
/// 3. [onRepositoryContextDestroy] on shutdown.
///
/// ### Contract and invariants
/// - Each hook is awaited; a throwing participant stops the ones after it.
/// - Implementations must not assume a hook runs twice.
/// - The default implementations are no-ops, so override only what you need.
///
/// ### Example
/// ```dart
/// @Service()
/// final class MigrateOnReady implements RepositoryContextParticipant {
///   @override
///   int getOrder() => 10;
///
///   @override
///   Future<void> onRepositoryContextReady(RepositoryContext context) async {
///     // run pending migrations once the context is ready
///   }
/// }
/// ```
///
/// ### See Also
/// - [RepositoryContext]
/// - [HotReloadDelta]
/// {@endtemplate}
abstract interface class RepositoryContextParticipant implements Ordered {
  /// {@template jl_ctx_repository_context_participant_class}
  /// Reflective [Class] handle for [RepositoryContextParticipant].
  ///
  /// [Class] is JetLeaf's runtime type descriptor, used as a key when the
  /// context asks the pod registry for every participant. It is scoped to
  /// [PackageNames.DATA].
  ///
  /// ### Contract and invariants
  /// - Shared `static final` instance per isolate.
  ///
  /// ### See Also
  /// - [RepositoryContextParticipant]
  /// {@endtemplate}
  static final Class<RepositoryContextParticipant> CLASS = Class<RepositoryContextParticipant>(null, PackageNames.DATA);

  @override
  int getOrder() => 0;

  /// {@template jl_ctx_repository_context_participant_on_ready}
  /// Called once after the repository context finished startup.
  ///
  /// By the time it runs, data configurers have been applied, the executor is
  /// resolved and repository definitions are registered, so participants can
  /// safely perform migrations, schema synchronization or other work that
  /// depends on the fully initialized context.
  ///
  /// ### Parameters
  /// - [context]: the ready context; use it to read definitions or the
  ///   executor.
  ///
  /// ### Behavior
  /// The default is a no-op. Override it and return a [Future] for async work:
  /// the context awaits each participant in order before continuing.
  /// {@endtemplate}
  Future<void> onRepositoryContextReady(RepositoryContext context) async {}

  /// {@template jl_ctx_repository_context_participant_on_hot_reload}
  /// Called after a hot reload when entities changed or the reload is structural.
  ///
  /// Participants use it to re-apply schema changes or re-run migrations that
  /// depend on the reloaded classes. The default implementation does nothing.
  ///
  /// ### Parameters
  /// - [context]: the repository context being refreshed.
  /// - [delta]: describes the modified classes, pods and assets of the reload.
  ///
  /// ### Notes
  /// It is not called for every reload: the context only invokes it when an
  /// entity class changed or the delta reports a structural change.
  /// {@endtemplate}
  Future<void> onRepositoryContextHotReload(RepositoryContext context, HotReloadDelta delta) async {}

  /// {@template jl_ctx_repository_context_participant_on_destroy}
  /// Called when the repository context is being destroyed.
  ///
  /// Use it to release resources a participant acquired during startup, such
  /// as connections, file handles or background workers. The default
  /// implementation does nothing.
  ///
  /// ### Parameters
  /// - [context]: the context being shut down; its executor may still be
  ///   available during this call.
  ///
  /// ### Notes
  /// Participants run in ascending [getOrder] order and the context awaits each
  /// one, so a throwing participant stops the ones after it.
  /// {@endtemplate}
  Future<void> onRepositoryContextDestroy(RepositoryContext context) async {}
}