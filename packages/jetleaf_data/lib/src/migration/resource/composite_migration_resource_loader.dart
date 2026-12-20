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

import 'package:jetleaf_core/lang.dart';

import '../../exception/data_access_exception.dart';
import 'migration_resource_loader.dart';

/// {@template jetleaf_composite_migration_resource_loader}
/// [MigrationResourceLoader] that composes several loaders.
///
/// Listings are aggregated across every loader that supports the location,
/// reads fall through to the next loader on failure, and writes use the first
/// loader that supports the location. This lets a filesystem loader and an
/// asset loader serve the same plain path.
/// {@endtemplate}
final class CompositeMigrationResourceLoader implements MigrationResourceLoader {
  /// Reflective [Class] handle for [CompositeMigrationResourceLoader].
  static final Class<CompositeMigrationResourceLoader> CLASS =
      Class<CompositeMigrationResourceLoader>(null, PackageNames.DATA);

  final List<MigrationResourceLoader> _loaders;

  /// {@macro jetleaf_composite_migration_resource_loader}
  const CompositeMigrationResourceLoader(this._loaders);

  /// Returns the delegates.
  List<MigrationResourceLoader> getLoaders() => _loaders;

  @override
  bool supports(String location) => _loaders.any((loader) => loader.supports(location));

  @override
  Future<bool> exists(String location) async {
    for (final loader in _loaders) {
      if (loader.supports(location) && await loader.exists(location)) return true;
    }
    return false;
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
  Future<String> read(String location, String name) async {
    Object? lastError;
    for (final loader in _loaders) {
      if (!loader.supports(location)) continue;
      try {
        return await loader.read(location, name);
      } on Object catch (error) {
        lastError = error;
      }
    }

    throw lastError is MigrationException
        ? lastError
        : MigrationException('No migration resource loader could read "$name" from "$location"', lastError);
  }

  @override
  Future<List<int>> readBytes(String location, String name) async {
    Object? lastError;
    for (final loader in _loaders) {
      if (!loader.supports(location)) continue;
      try {
        return await loader.readBytes(location, name);
      } on Object catch (error) {
        lastError = error;
      }
    }

    throw lastError is MigrationException
        ? lastError
        : MigrationException('No migration resource loader could read "$name" from "$location"', lastError);
  }

  @override
  Future<void> write(String location, String name, String content) async {
    for (final loader in _loaders) {
      if (!loader.supports(location)) continue;
      await loader.write(location, name, content);
      return;
    }
    throw MigrationException('No migration resource loader supports writing to "$location"');
  }
}
