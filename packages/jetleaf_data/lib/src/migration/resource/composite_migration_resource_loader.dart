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

import 'migration_resource_loader.dart';

/// {@template jetleaf_composite_migration_resource_loader}
/// [MigrationResourceLoader] that dispatches to the first delegate supporting
/// a location, and aggregates listings across all delegates.
/// {@endtemplate}
final class CompositeMigrationResourceLoader implements MigrationResourceLoader {
  /// Reflective [Class] handle for [CompositeMigrationResourceLoader].
  static final Class<CompositeMigrationResourceLoader> CLASS = Class<CompositeMigrationResourceLoader>(null, PackageNames.DATA);
  final List<MigrationResourceLoader> _loaders;

  /// {@macro jetleaf_composite_migration_resource_loader}
  const CompositeMigrationResourceLoader(this._loaders);

  @override
  bool supports(String location) => _loaders.any((loader) => loader.supports(location));

  @override
  Future<bool> exists(String location) async {
    for (final loader in _loaders) {
      if (loader.supports(location) && await loader.exists(location)) return true;
    }
    return false;
  }

  MigrationResourceLoader _delegateFor(String location) {
    for (final loader in _loaders) {
      if (loader.supports(location)) return loader;
    }
    throw ArgumentError('No migration resource loader supports "$location"');
  }

  @override
  Future<List<String>> list(String location) async {
    final names = <String>{};
    for (final loader in _loaders) {
      if (!loader.supports(location)) continue;
      names.addAll(await loader.list(location));
    }
    final ordered = names.toList()..sort();
    return ordered;
  }

  @override
  Future<String> read(String location, String name) => _delegateFor(location).read(location, name);

  @override
  Future<List<int>> readBytes(String location, String name) =>
      _delegateFor(location).readBytes(location, name);

  @override
  Future<void> write(String location, String name, String content) =>
      _delegateFor(location).write(location, name, content);
}
