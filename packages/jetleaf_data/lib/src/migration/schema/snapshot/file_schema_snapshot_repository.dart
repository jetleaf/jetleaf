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
import 'schema_snapshot.dart';
import 'schema_snapshot_repository.dart';

/// {@template jetleaf_file_schema_snapshot_repository}
/// [SchemaSnapshotRepository] backed by a JSON file in a migration resource
/// location.
///
/// ### Usage Example
/// ```dart
/// final repository = FileSchemaSnapshotRepository(
///   loader: FileSystemMigrationResourceLoader(),
///   location: 'db/migration',
/// );
/// ```
/// {@endtemplate}
final class FileSchemaSnapshotRepository implements SchemaSnapshotRepository {
  /// Reflective [Class] handle for [FileSchemaSnapshotRepository].
  static final Class<FileSchemaSnapshotRepository> CLASS = Class<FileSchemaSnapshotRepository>(null, PackageNames.DATA);
  /// Default snapshot file name.
  static const String DEFAULT_FILE_NAME = 'jetleaf-schema-snapshot.json';

  final MigrationResourceLoader _loader;
  final String _location;
  final String _fileName;

  /// {@macro jetleaf_file_schema_snapshot_repository}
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

    return SchemaSnapshot.fromJson(
      Map<String, Object?>.from(jsonDecode(content) as Map),
    );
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
