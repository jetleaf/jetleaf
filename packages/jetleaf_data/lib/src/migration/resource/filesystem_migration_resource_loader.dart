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

/// {@template jetleaf_data_migration_resource_filesystem_migration_resource_loader}
/// [MigrationResourceLoader] that reads and writes local directories.
///
/// It is the loader for migrations stored as ordinary files. A location is a
/// plain path or a `file:` URI, converted by [_pathOf] before any I/O, so both
/// forms work everywhere: [supports] accepts every location, [exists] checks a
/// directory, [list] walks it recursively and [read], [readBytes] and [write]
/// operate on individual files under it.
///
/// ### Behavior
/// - [supports] is always `true`; the loader claims every location and lets
///   [exists] decide whether anything is there.
/// - [exists] is `true` only for an existing directory.
/// - [list] returns file names relative to the location, with `/` separators,
///   sorted. Symlinked directories are not followed, and a missing directory
///   yields an empty list rather than an error.
/// - [read] and [readBytes] throw a [MigrationException] when the file is
///   missing.
/// - [write] creates the parent directory chain before writing, so a new
///   migration can be saved under a location that does not exist yet.
/// - Nothing is cached: every call reflects the current filesystem state.
///
/// ### Example
/// ```dart
/// final loader = FileSystemMigrationResourceLoader();
/// if (await loader.exists('db/migration')) {
///   for (final name in await loader.list('db/migration')) {
///     final sql = await loader.read('db/migration', name);
///     print('$name: ${sql.length} characters');
///   }
/// }
/// ```
///
/// ### See Also
/// - [MigrationResourceLoader] for the contract.
/// - [MigrationException] for the errors raised on missing files.
/// {@endtemplate}
final class FileSystemMigrationResourceLoader implements MigrationResourceLoader {
  /// {@template jetleaf_data_migration_resource_filesystem_migration_resource_loader_class}
  /// Reflective [Class] handle for [FileSystemMigrationResourceLoader].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs the runtime
  /// type with the package that owns it, so the pod registry and
  /// `Class<T>()` comparisons can identify this loader without
  /// `dart:mirrors`.
  ///
  /// ### See Also
  /// - [MigrationResourceLoader]
  /// {@endtemplate}
  static final Class<FileSystemMigrationResourceLoader> CLASS =
      Class<FileSystemMigrationResourceLoader>(null, PackageNames.DATA);

  /// {@macro jetleaf_data_migration_resource_filesystem_migration_resource_loader}
  const FileSystemMigrationResourceLoader();

  /// {@template jetleaf_data_migration_resource_filesystem_migration_resource_loader_path_of}
  /// Converts [location] into a filesystem path.
  ///
  /// A `file:` URI is parsed and turned into an OS path with
  /// [Uri.toFilePath]; every other value is treated as a plain path and
  /// returned unchanged. All I/O methods route through it, so both forms are
  /// accepted everywhere.
  ///
  /// ### Parameters
  /// - [location]: a directory path or a `file:` URI.
  ///
  /// ### Returns
  /// The path understood by `dart:io`.
  /// {@endtemplate}
  String _pathOf(String location) {
    if (location.startsWith('file:')) {
      return Uri.parse(location).toFilePath();
    }
    return location;
  }

  @override
  bool supports(String location) => true;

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