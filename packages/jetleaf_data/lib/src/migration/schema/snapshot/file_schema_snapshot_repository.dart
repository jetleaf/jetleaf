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

import 'dart:convert';

import '../../resource/migration_resource_loader.dart';
import './schema_snapshot.dart';
import './schema_snapshot_repository.dart';

/// {@template jetleaf_file_schema_snapshot_repository}
/// [SchemaSnapshotRepository] backed by a JSON file in a migration resource
/// location.
///
/// The snapshot is stored as one pretty-printed JSON document, named
/// [DEFAULT_FILE_NAME] by default. Reads and writes go through a
/// [MigrationResourceLoader], so the same repository works with a filesystem
/// directory, a classpath or an asset bundle, as long as the loader supports
/// the configured location. That makes it the durable counterpart of
/// [InMemorySchemaSnapshotRepository]: the snapshot survives a restart and can
/// be committed next to the migration scripts.
///
/// When the loader does not support the location, every operation is a no-op:
/// [load] returns `null` and [save] or [clear] does nothing. A missing file and
/// an empty file also load as `null`, which callers treat as "no previous
/// snapshot".
///
/// ### Usage Example
/// ```dart
/// final repository = FileSchemaSnapshotRepository(
///   loader: FileSystemMigrationResourceLoader(),
///   location: 'db/migration',
/// );
/// ```
///
/// ### See Also
/// - [SchemaSnapshot]
/// - [MigrationResourceLoader]
/// {@endtemplate}
final class FileSchemaSnapshotRepository implements SchemaSnapshotRepository {
  /// {@template jetleaf_file_schema_snapshot_repository_class}
  /// Reflective [Class] handle for [FileSchemaSnapshotRepository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<FileSchemaSnapshotRepository> CLASS = Class<FileSchemaSnapshotRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_file_schema_snapshot_repository_default_file_name}
  /// Default name of the snapshot file: `jetleaf-schema-snapshot.json`.
  ///
  /// Used when the constructor's file name is not supplied. It is the file to
  /// commit alongside the migration scripts so every machine starts from the
  /// same known schema.
  /// {@endtemplate}
  static const String DEFAULT_FILE_NAME = 'jetleaf-schema-snapshot.json';

  /// {@template jetleaf_file_schema_snapshot_repository_loader_field}
  /// Loader that reads and writes the snapshot resource.
  ///
  /// It abstracts the storage medium, so this repository never touches the
  /// filesystem directly. Every operation first asks it whether it [supports]
  /// the configured location.
  /// {@endtemplate}
  final MigrationResourceLoader _loader;

  /// {@template jetleaf_file_schema_snapshot_repository_location_field}
  /// Directory, classpath or asset path that holds the snapshot file.
  ///
  /// It is passed verbatim to the loader, so its syntax depends on the loader
  /// in use (for example a relative directory or a package asset path).
  /// {@endtemplate}
  final String _location;

  /// {@template jetleaf_file_schema_snapshot_repository_file_name_field}
  /// Name of the snapshot file inside [_location].
  ///
  /// It defaults to [DEFAULT_FILE_NAME]; a custom name is useful when several
  /// schemas or datasources share one directory.
  /// {@endtemplate}
  final String _fileName;

  /// {@template jetleaf_file_schema_snapshot_repository_constructor}
  /// Creates a file-backed snapshot repository.
  ///
  /// ### Parameters
  /// - [loader]: reads and writes the snapshot resource.
  /// - [location]: the directory or resource path containing the file.
  /// - [fileName]: the snapshot file name; defaults to [DEFAULT_FILE_NAME].
  ///
  /// The constructor only stores its arguments; no I/O happens until [load],
  /// [save] or [clear] is called.
  /// {@endtemplate}
  FileSchemaSnapshotRepository({
    required MigrationResourceLoader loader,
    required String location,
    String fileName = DEFAULT_FILE_NAME,
  })  : _loader = loader,
        _location = location,
        _fileName = fileName;

  @override
  Future<SchemaSnapshot?> load() async {
    if (!_loader.supports(_location)) {
      return null;
    }

    final names = await _loader.list(_location);
    if (!names.contains(_fileName)) {
      return null;
    }

    final content = await _loader.read(_location, _fileName);
    if (content.trim().isEmpty) {
      return null;
    }

    return SchemaSnapshot.fromJson(Map<String, Object?>.from(jsonDecode(content) as Map));
  }

  @override
  Future<void> save(SchemaSnapshot snapshot) async {
    if (!_loader.supports(_location)) {
      return;
    }
    await _loader.write(_location, _fileName, const JsonEncoder.withIndent('  ').convert(snapshot.toJson()));
  }

  @override
  Future<void> clear() async {
    if (!_loader.supports(_location)) {
      return;
    }
    await _loader.write(_location, _fileName, '');
  }
}
