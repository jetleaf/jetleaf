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

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';

import './migration_source.dart';
import '../core/migration.dart';

/// {@template jetleaf_data_migration_source_pod_migration_source}
/// A [MigrationSource] that discovers every [Migration] pod in the application
/// context.
///
/// Migrations are ordinary pods, so they can use constructor injection and
/// any Jetleaf lifecycle hook. Register them with `@Component()`, `@Service()`,
/// or a `@Pod()` factory method. The migration initializer registers this
/// source first, before the file source and application-defined sources.
///
/// On resolution the source asks [ApplicationContext.getPodsOf] for all pods
/// assignable to [Migration], keyed by [Migration.CLASS], and returns their
/// instances. It neither parses files nor instantiates migrations itself: it
/// only collects what the context already manages.
///
/// ### Behavior
/// - Only singletons are requested, with the context's default options.
/// - The result follows the map's iteration order, which is the context's pod
///   registration order; it is not sorted by version.
/// - A migration pod that cannot be created makes the resolution fail.
///
/// ### See Also
/// - [MigrationSource]
/// - [Migration]
/// {@endtemplate}
final class PodMigrationSource implements MigrationSource {
  /// {@template jetleaf_data_migration_source_pod_migration_source_class}
  /// Reflective [Class] handle for [PodMigrationSource].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the owning package instead of relying on `dart:mirrors`. The pod
  /// registry uses the handle to look the source up and compare it by type, so
  /// an application can register or inject it as a `MigrationSource` without
  /// reflection.
  /// {@endtemplate}
  static final Class<PodMigrationSource> CLASS = Class<PodMigrationSource>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_source_pod_migration_source_context}
  /// The application context searched for [Migration] pods.
  ///
  /// It is the same context that created the source, so it already knows every
  /// registered pod. [resolve] reads from it and never mutates it; the context
  /// stays responsible for instantiating and caching the migrations.
  /// {@endtemplate}
  final ApplicationContext _context;

  /// {@template jetleaf_data_migration_source_pod_migration_source_constructor}
  /// Creates a pod source over [_context].
  ///
  /// ### Parameters
  /// - [_context]: the context whose registered [Migration] pods are returned
  ///   by [resolve]. It must be able to resolve them when [resolve] runs.
  ///
  /// The constructor is `const` because the source holds only the context
  /// reference. See [PodMigrationSource] for how the context is queried.
  /// {@endtemplate}
  const PodMigrationSource(this._context);

  @override
  String getName() => 'pod';

  @override
  Future<List<Migration>> resolve() async {
    final pods = await _context.getPodsOf<Migration>(Migration.CLASS);
    return pods.values.toList(growable: false);
  }
}