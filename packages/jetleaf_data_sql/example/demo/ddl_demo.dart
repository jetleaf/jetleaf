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

import 'package:jetleaf_data_sql/sql.dart';

import '../domain/user.dart';
import '../support/demo.dart';
import '../support/dialects.dart';

/// {@template example_ddl_demo}
/// Generates schema DDL for the sample entity on each dialect.
///
/// Every statement is derived from [UserMapping.metadata] alone: the dialect
/// escapes identifiers, maps Dart field types to column types and applies the
/// engine's conventions. Nothing is executed.
///
/// The demo prints `CREATE TABLE`, one `CREATE INDEX` per declared index, an
/// `ALTER TABLE ... ADD COLUMN` and the matching `DROP TABLE`.
///
/// ### See Also
/// - [SqlDialect]
/// - [EntityMetadata]
/// {@endtemplate}
void runDdlDemo() {
  final metadata = UserMapping.metadata();
  final ageColumn = metadata.columnByProperty('age')!;

  for (final entry in exampleDialects) {
    final dialect = entry.dialect;

    print('');
    printLabel('${entry.label} (${dialect.getName()})');

    printLabel('CREATE TABLE');
    printBlock(dialect.buildCreateTableQuery(metadata));

    for (final index in metadata.getIndexes()) {
      printLabel('CREATE INDEX ${index.getName()}');
      printBlock(dialect.buildCreateIndexQuery(metadata, index));
    }

    printLabel('ADD COLUMN ${ageColumn.getName()}');
    printBlock(dialect.buildAddColumnQuery(metadata, ageColumn));

    printLabel('DROP TABLE');
    printBlock(dialect.buildDropTableQuery(metadata));
  }

  printNote(
    'SQLite declares the auto-increment primary key inline '
    '(hasInlineAutoIncrementPrimaryKey: true), so no separate PRIMARY KEY '
    'clause is emitted for it.',
  );
}
