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

import 'package:jetleaf_core/lang.dart';

import '../../exception/data_access_exception.dart';

/// {@template jetleaf_migration_resource_loader}
/// Loads migration resources (SQL files, callbacks, snapshots) from a
/// configured location.
///
/// The default filesystem loader understands absolute and relative directory
/// paths. Applications can contribute asset/classpath loaders as pods to read
/// migrations bundled with a package.
/// {@endtemplate}
abstract interface class MigrationResourceLoader {
  /// Reflective [Class] handle for [MigrationResourceLoader].
  static final Class<MigrationResourceLoader> CLASS = Class<MigrationResourceLoader>(null, PackageNames.DATA);

  /// Returns `true` if this loader understands [location].
  bool supports(String location);

  /// Returns `true` if [location] exists and can be read.
  Future<bool> exists(String location) async => supports(location);

  /// Lists the resource names (file names) available under [location].
  Future<List<String>> list(String location);

  /// Reads the raw bytes of [name] under [location].
  ///
  /// The default implementation UTF-8 encodes [read], so loaders that already
  /// produce text need no change.
  Future<List<int>> readBytes(String location, String name) async =>
      utf8.encode(await read(location, name));

  /// Reads the content of [name] under [location].
  Future<String> read(String location, String name);

  /// Writes [content] as [name] under [location], when the location is
  /// writable.
  Future<void> write(String location, String name, String content) async {
    throw MigrationException('Location "$location" is read-only for $runtimeType');
  }
}

/// {@template jetleaf_abstract_migration_resource_loader}
/// Convenience base class implementing the optional [MigrationResourceLoader]
/// members, so subclasses only provide [supports], [list], and [read].
/// {@endtemplate}
abstract class AbstractMigrationResourceLoader implements MigrationResourceLoader {
  /// Reflective [Class] handle for [AbstractMigrationResourceLoader].
  static final Class<AbstractMigrationResourceLoader> CLASS = Class<AbstractMigrationResourceLoader>(null, PackageNames.DATA);
  /// {@macro jetleaf_abstract_migration_resource_loader}
  const AbstractMigrationResourceLoader();

  @override
  Future<bool> exists(String location) async => supports(location);

  @override
  Future<List<int>> readBytes(String location, String name) async =>
      utf8.encode(await read(location, name));

  @override
  Future<void> write(String location, String name, String content) async {
    throw MigrationException('Location "$location" is read-only for $runtimeType');
  }
}
