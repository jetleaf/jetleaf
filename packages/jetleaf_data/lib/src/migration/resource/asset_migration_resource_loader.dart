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

import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/lang.dart';

import 'migration_resource_loader.dart';
import '../../exception/data_access_exception.dart';

/// {@template jetleaf_asset_migration_resource_loader}
/// Read-only [MigrationResourceLoader] for `classpath:` and `asset:` locations.
///
/// File enumeration uses the package root reported by the supplied
/// [AssetLoaderInterface]; content is read through the asset loader so it works
/// both from source and from bundled artifacts.
///
/// ### Usage Example
/// ```dart
/// final loader = AssetMigrationResourceLoader(AssetLoader.forPackage('my_app'));
/// final source = FileMigrationSource(
///   locations: ['classpath:db/migration'],
///   loader: loader,
///   namingStrategy: const DefaultMigrationNamingStrategy(),
/// );
/// ```
/// {@endtemplate}
final class AssetMigrationResourceLoader implements MigrationResourceLoader {
  /// Reflective [Class] handle for [AssetMigrationResourceLoader].
  static final Class<AssetMigrationResourceLoader> CLASS = Class<AssetMigrationResourceLoader>(null, PackageNames.DATA);
  final AssetLoaderInterface _loader;

  /// {@macro jetleaf_asset_migration_resource_loader}
  const AssetMigrationResourceLoader(this._loader);

  String _relative(String location) {
    final separator = location.indexOf(':');
    return separator >= 0 ? location.substring(separator + 1) : location;
  }

  @override
  bool supports(String location) =>
      location.startsWith('classpath:') || location.startsWith('asset:');

  @override
  Future<bool> exists(String location) async {
    final root = await _loader.getPackageRoot();
    if (root == null) return false;
    return Directory('$root/${_relative(location)}').exists();
  }

  @override
  Future<List<String>> list(String location) async {
    final root = await _loader.getPackageRoot();
    if (root == null) {
      return const [];
    }

    final directory = Directory('$root/${_relative(location)}');
    if (!await directory.exists()) {
      return const [];
    }

    final names = <String>[];
    await for (final entity in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      var relative = entity.path.substring(directory.path.length);
      if (relative.startsWith(Platform.pathSeparator)) {
        relative = relative.substring(1);
      }
      names.add(relative.replaceAll(Platform.pathSeparator, '/'));
    }

    names.sort();
    return names;
  }

  @override
  Future<String> read(String location, String name) =>
      _loader.load('${_relative(location)}/$name');

  @override
  Future<List<int>> readBytes(String location, String name) async =>
      utf8.encode(await read(location, name));

  @override
  Future<void> write(String location, String name, String content) async {
    throw MigrationException('Asset location "$location" is read-only');
  }
}
