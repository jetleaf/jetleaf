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

import 'dart:io';

import 'package:jetleaf_core/lang.dart';

import '../../exception/data_access_exception.dart';
import 'migration_resource_loader.dart';

/// {@template jetleaf_asset_migration_resource_loader}
/// Read-only [MigrationResourceLoader] that reads migrations through Jetleaf's
/// asset model.
///
/// Resolution mirrors `DefaultAssetBuilder`:
/// 1. runtime assets registered in `Runtime.getAllAssets()` via
///    `AssetPathResource(path)`;
/// 2. filesystem or bundled assets via `AssetPathResource.file(path, loader)`.
///
/// Locations are plain package-relative paths (for example
/// `resources/db/migration`).
///
/// ### Usage Example
/// ```dart
/// final loader = AssetMigrationResourceLoader(AssetLoader.forPackage('my_app'));
/// final source = FileMigrationSource(
///   locations: ['resources/db/migration'],
///   loader: loader,
///   namingStrategy: const DefaultMigrationNamingStrategy(),
/// );
/// ```
/// {@endtemplate}
final class AssetMigrationResourceLoader implements MigrationResourceLoader {
  /// Reflective [Class] handle for [AssetMigrationResourceLoader].
  static final Class<AssetMigrationResourceLoader> CLASS =
      Class<AssetMigrationResourceLoader>(null, PackageNames.DATA);

  final AssetLoaderInterface? _assetLoader;

  /// {@macro jetleaf_asset_migration_resource_loader}
  const AssetMigrationResourceLoader([this._assetLoader]);

  bool _isAbsolute(String location) =>
      location.startsWith('/') ||
      location.startsWith(r'\') ||
      location.startsWith('file:') ||
      RegExp(r'^[A-Za-z]:[\\/]').hasMatch(location);

  @override
  bool supports(String location) => !_isAbsolute(location);

  String _normalize(String path) {
    var normalized = path.trim();
    if (normalized.startsWith('file://')) {
      normalized = normalized.substring(7);
    }
    normalized = normalized.replaceAll('\\', '/');
    while (normalized.startsWith('./')) {
      normalized = normalized.substring(2);
    }
    return normalized;
  }

  AssetPathResource _resource(String path) {
    final runtime = AssetPathResource(path);
    if (runtime.exists()) {
      return runtime;
    }
    return AssetPathResource.file(path, _assetLoader);
  }

  Asset _asset(String location, String name) {
    final path = '$location/$name';
    return _resource(path).get(
      () => MigrationException('Asset migration resource "$path" not found'),
    );
  }

  @override
  Future<bool> exists(String location) async {
    if (_resource(location).exists()) {
      return true;
    }

    final prefix = _normalize(location);
    if (Runtime.getAllAssets().any((asset) => _normalize(asset.getFilePath()).startsWith(prefix))) {
      return true;
    }

    final loader = _assetLoader;
    if (loader != null) {
      final root = await loader.getPackageRoot();
      if (root != null) {
        return Directory('$root/$location').exists();
      }
    }

    return false;
  }

  @override
  Future<List<String>> list(String location) async {
    final prefix = _normalize(location);
    final names = <String>{};

    for (final asset in Runtime.getAllAssets()) {
      final path = _normalize(asset.getFilePath());
      if (!path.startsWith(prefix)) continue;

      var relative = path.substring(prefix.length);
      if (relative.startsWith('/')) relative = relative.substring(1);
      if (relative.isNotEmpty) names.add(relative);
    }

    final loader = _assetLoader;
    if (loader != null) {
      final root = await loader.getPackageRoot();
      if (root != null) {
        final directory = Directory('$root/$location');
        if (await directory.exists()) {
          await for (final entity in directory.list(recursive: true, followLinks: false)) {
            if (entity is! File) continue;
            var relative = entity.path.substring(directory.path.length);
            if (relative.startsWith(Platform.pathSeparator)) {
              relative = relative.substring(1);
            }
            names.add(relative.replaceAll(Platform.pathSeparator, '/'));
          }
        }
      }
    }

    final ordered = names.toList()..sort();
    return ordered;
  }

  @override
  Future<String> read(String location, String name) async =>
      _asset(location, name).getContentAsString();

  @override
  Future<List<int>> readBytes(String location, String name) async =>
      _asset(location, name).getContentBytes();

  @override
  Future<void> write(String location, String name, String content) async {
    throw MigrationException('Asset location "$location" is read-only');
  }
}
