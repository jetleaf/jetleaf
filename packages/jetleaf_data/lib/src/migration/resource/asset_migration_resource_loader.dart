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

import 'dart:io';

import 'package:jetleaf_core/lang.dart';

import '../../exception/migration_exception.dart';
import './migration_resource_loader.dart';

/// {@template jetleaf_data_migration_resource_asset_migration_resource_loader}
/// Read-only [MigrationResourceLoader] that reads migrations through Jetleaf's
/// asset model.
///
/// Locations are plain package-relative paths (for example
/// `resources/db/migration`). Resolution mirrors `DefaultAssetBuilder`:
/// 1. runtime assets registered in `Runtime.getAllAssets()` via
///    `AssetPathResource(path)`;
/// 2. filesystem or bundled assets via `AssetPathResource.file(path, loader)`,
///    using the optional [AssetLoaderInterface].
///
/// ### Behavior
/// - [supports] rejects absolute paths, `file:` URIs and Windows drive paths,
///   which belong to a filesystem loader.
/// - [exists] checks the resolved resource, then the registered asset paths,
///   then the package-root directory reported by the asset loader.
/// - [list] merges registered assets under the location with files found under
///   the package root, and returns the names relative to the location, sorted
///   and using `/` separators.
/// - [read] and [readBytes] throw a [MigrationException] when the asset is
///   missing.
/// - [write] always throws: asset bundles are read-only.
/// - Without an [AssetLoaderInterface] only assets already registered in
///   `Runtime.getAllAssets()` are visible.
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
///
/// ### See Also
/// - [MigrationResourceLoader] for the contract.
/// - [MigrationException] for missing-asset and read-only errors.
/// {@endtemplate}
final class AssetMigrationResourceLoader implements MigrationResourceLoader {
  /// {@template jetleaf_data_migration_resource_asset_migration_resource_loader_class}
  /// Reflective [Class] handle for [AssetMigrationResourceLoader].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs the runtime
  /// type with the package that owns it, so the pod registry and
  /// `Class<T>()` comparisons can identify this loader without
  /// `dart:mirrors`.
  ///
  /// ### See Also
  /// - [MigrationResourceLoader]
  /// {@endtemplate}
  static final Class<AssetMigrationResourceLoader> CLASS =
      Class<AssetMigrationResourceLoader>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_resource_asset_migration_resource_loader_asset_loader}
  /// Optional loader used to locate package assets on disk.
  ///
  /// It is supplied to the constructor and never replaced. When it is `null`,
  /// only assets already registered in `Runtime.getAllAssets()` are visible.
  /// When it is present, [_resource] can also resolve bundled files through
  /// `AssetPathResource.file`, and [exists] and [list] can walk the package
  /// root it reports.
  /// {@endtemplate}
  final AssetLoaderInterface? _assetLoader;

  /// {@macro jetleaf_data_migration_resource_asset_migration_resource_loader}
  const AssetMigrationResourceLoader([this._assetLoader]);

  /// {@template jetleaf_data_migration_resource_asset_migration_resource_loader_is_absolute}
  /// Reports whether [location] names an absolute filesystem path.
  ///
  /// A leading `/` or `\`, a `file:` URI or a Windows drive prefix such as
  /// `C:\` or `C:/` counts as absolute. Such locations belong to
  /// `FileSystemMigrationResourceLoader`, so [supports] rejects them here.
  ///
  /// ### Parameters
  /// - [location]: the resource location to test.
  ///
  /// ### Returns
  /// `true` when [location] is absolute, otherwise `false`.
  /// {@endtemplate}
  bool _isAbsolute(String location) =>
      location.startsWith('/') ||
      location.startsWith(r'\') ||
      location.startsWith('file:') ||
      RegExp(r'^[A-Za-z]:[\\/]').hasMatch(location);

  @override
  bool supports(String location) => !_isAbsolute(location);

  /// {@template jetleaf_data_migration_resource_asset_migration_resource_loader_normalize}
  /// Normalizes [path] so asset paths from different sources compare equal.
  ///
  /// It trims surrounding whitespace, strips a `file://` prefix, converts
  /// backslashes to `/` and removes leading `./` segments. The result is used
  /// as a prefix when matching registered assets and as the directory under
  /// the package root.
  ///
  /// ### Parameters
  /// - [path]: the raw path, from a location or from an asset's file path.
  ///
  /// ### Returns
  /// The normalized path with forward slashes.
  /// {@endtemplate}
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

  /// {@template jetleaf_data_migration_resource_asset_migration_resource_loader_resource}
  /// Resolves [path] to an asset resource, preferring the runtime registry.
  ///
  /// It first tries `AssetPathResource(path)`, which covers assets registered
  /// in `Runtime.getAllAssets()`. When that does not exist, it falls back to
  /// `AssetPathResource.file(path, _assetLoader)` so bundled or on-disk assets
  /// are found through the optional loader.
  ///
  /// ### Parameters
  /// - [path]: the package-relative asset path.
  ///
  /// ### Returns
  /// The runtime resource when it exists, otherwise the file-backed one. The
  /// returned resource may still not exist; callers check it.
  /// {@endtemplate}
  AssetPathResource _resource(String path) {
    final runtime = AssetPathResource(path);
    if (runtime.exists()) {
      return runtime;
    }
    return AssetPathResource.file(path, _assetLoader);
  }

  /// {@template jetleaf_data_migration_resource_asset_migration_resource_loader_asset}
  /// Resolves the asset at `[location]/[name]`, failing with a
  /// [MigrationException] when it is missing.
  ///
  /// It joins the location and name, resolves them with [_resource] and asks
  /// the resource for its [Asset]. [read] and [readBytes] use it as the single
  /// lookup point, so a missing file reports the same error for both.
  ///
  /// ### Parameters
  /// - [location]: the directory or bundle holding the resource.
  /// - [name]: the resource name under [location].
  ///
  /// ### Returns
  /// The resolved [Asset].
  ///
  /// ### Throws
  /// [MigrationException] when the resource does not exist.
  /// {@endtemplate}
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