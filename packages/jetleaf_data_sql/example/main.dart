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

import 'demo/ddl_demo.dart';
import 'demo/metadata_demo.dart';
import 'demo/migration_demo.dart';
import 'demo/query_demo.dart';
import 'demo/type_mapping_demo.dart';
import 'support/demo.dart';

/// {@template example_main}
/// Entrypoint of the offline `jetleaf_data_sql` example.
///
/// It registers one [Demo] per topic and hands them to [runDemos], which
/// prints the output and returns the process exit code: zero when every demo
/// succeeded, one otherwise. No database server and no generated AOT registry
/// are required.
///
/// Run it from the package directory:
/// ```bash
/// cd packages/jetleaf_data_sql
/// dart run example/main.dart
/// ```
/// {@endtemplate}
void main() {
  exitCode = runDemos([
    Demo(
      title: 'Entity metadata',
      summary: 'Describe the sample User mapping and its derived column sets.',
      run: runMetadataDemo,
    ),
    Demo(
      title: 'Query rendering',
      summary: 'Render SELECT/DELETE criteria and DML statements per dialect.',
      run: runQueryDemo,
    ),
    Demo(
      title: 'DDL generation',
      summary:
          'Generate CREATE TABLE, CREATE INDEX, ADD COLUMN and DROP TABLE.',
      run: runDdlDemo,
    ),
    Demo(
      title: 'Type mapping',
      summary: 'Map Dart field types to column types on every dialect.',
      run: runTypeMappingDemo,
    ),
    Demo(
      title: 'Migration script',
      summary: 'Diff two schema snapshots and write the migration SQL.',
      run: runMigrationDemo,
    ),
  ]);
}
