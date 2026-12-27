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

/// {@template jetleaf_data_migration_source_composite_migration_source}
/// A [MigrationSource] that aggregates several other sources into one.
///
/// It lets a caller treat an ordered group of sources as a single source: each
/// child contributes its migrations and the composite concatenates them in
/// source order. The migration initializer assembles its own source list
/// rather than using this type, so it is mainly useful to applications and
/// tests that want to hand one composed source to an engine, a runner or
/// another composite.
///
/// ### Contract and invariants
/// - The order of the children is preserved, and so is the order each child
///   returns.
/// - An error from any child aborts the whole resolution and propagates
///   unchanged; nothing from the aborted call is returned.
/// - The composite does not de-duplicate migrations; the resolver orders and
///   reconciles versions afterwards.
///
/// ### Example
/// ```dart
/// Future<List<Migration>> loadAll(MigrationSource primary, MigrationSource fallback) {
///   return CompositeMigrationSource([primary, fallback]).resolve();
/// }
/// ```
///
/// ### See Also
/// - [MigrationSource]
/// - [Migration]
/// {@endtemplate}
final class CompositeMigrationSource implements MigrationSource {
  /// {@template jetleaf_data_migration_source_composite_migration_source_class}
  /// Reflective [Class] handle for [CompositeMigrationSource].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the owning package instead of relying on `dart:mirrors`. The pod
  /// registry uses the handle to look the source up and compare it by type, so
  /// an application can register or inject this source as a `MigrationSource`
  /// without reflection.
  /// {@endtemplate}
  static final Class<CompositeMigrationSource> CLASS = Class<CompositeMigrationSource>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_source_composite_migration_source_sources}
  /// The child sources visited by [resolve], in order.
  ///
  /// The list is retained as supplied, not copied or wrapped, so a caller that
  /// keeps a reference to a non-const list can change what a later [resolve]
  /// visits. The default `const []` yields a source that contributes no
  /// migrations.
  /// {@endtemplate}
  final List<MigrationSource> _sources;

  /// {@template jetleaf_data_migration_source_composite_migration_source_constructor}
  /// Creates a composite over [_sources].
  ///
  /// ### Parameters
  /// - [_sources]: the sources to aggregate, resolved in the given order.
  ///   Defaults to an empty list, which contributes no migrations.
  ///
  /// The constructor is `const`, so a composite of const sources can itself be
  /// a compile-time constant. See the [CompositeMigrationSource] type for the
  /// contract [resolve] follows.
  /// {@endtemplate}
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