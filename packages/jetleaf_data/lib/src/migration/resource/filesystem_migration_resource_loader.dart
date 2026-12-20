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

import 'dart:io';

import 'migration_resource_loader.dart';
import '../../exception/data_access_exception.dart';

/// {@template jetleaf_filesystem_migration_resource_loader}
/// [MigrationResourceLoader] that reads and writes local directories.
///
/// Supported locations are absolute paths, relative paths, and `file:` URIs.
/// `classpath:` and `asset:` locations are rejected so that asset-aware
/// loaders can handle them.
/// {@endtemplate}
final class FileSystemMigrationResourceLoader implements MigrationResourceLoader {
  /// Reflective [Class] handle for [FileSystemMigrationResourceLoader].
  static final Class<FileSystemMigrationResourceLoader> CLASS = Class<FileSystemMigrationResourceLoader>(null, PackageNames.DATA);
  /// {@macro jetleaf_filesystem_migration_resource_loader}
  const FileSystemMigrationResourceLoader();

  String _pathOf(String location) {
    if (location.startsWith('file:')) {
      return Uri.parse(location).toFilePath();
    }
    return location;
  }

  @override
  bool supports(String location) =>
      !location.startsWith('classpath:') && !location.startsWith('asset:');

  @override
  Future<bool> exists(String location) => Directory(_pathOf(location)).exists();

  @override
  Future<List<String>> list(String location) async {
    final directory = Directory(_pathOf(location));
    if (!await directory.exists()) {
      return const [];
    }

    final base = directory.path;
    final names = <String>[];
    await for (final entity in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      var relative = entity.path.substring(base.length);
      if (relative.startsWith(Platform.pathSeparator)) {
        relative = relative.substring(1);
      }
      names.add(relative.replaceAll(Platform.pathSeparator, '/'));
    }

    names.sort();
    return names;
  }

  @override
  Future<String> read(String location, String name) async {
    final file = File('${_pathOf(location)}/$name');
    if (!await file.exists()) {
      throw MigrationException('Migration resource "$name" not found in "$location"');
    }
    return file.readAsString();
  }

  @override
  Future<List<int>> readBytes(String location, String name) async {
    final file = File('${_pathOf(location)}/$name');
    if (!await file.exists()) {
      throw MigrationException('Migration resource "$name" not found in "$location"');
    }
    return file.readAsBytes();
  }

  @override
  Future<void> write(String location, String name, String content) async {
    final file = File('${_pathOf(location)}/$name');
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
  }
}
