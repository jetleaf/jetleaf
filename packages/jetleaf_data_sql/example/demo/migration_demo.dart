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

import 'package:jetleaf_data_sql/migration.dart';
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

import '../domain/user.dart';
import '../support/demo.dart';
import '../support/dialects.dart';

/// {@template example_migration_demo}
/// Diffs two schema snapshots and writes the migration script for them.
///
/// The previous snapshot is a hand-written description of an older `users`
/// table. The current snapshot is derived from [UserMapping] with the
/// PostgreSQL column types. [DefaultSchemaDiffer] turns the pair into an
/// ordered [SchemaDiff] - creations first, removals last - and
/// [DefaultMigrationScriptWriter] renders each change through a dialect.
///
/// The same diff is written for PostgreSQL and SQLite: PostgreSQL can alter a
/// column in place, while SQLite emits a `-- MANUAL REVIEW` comment because
/// it cannot.
///
/// ### See Also
/// - [SchemaSnapshot]
/// - [SchemaDiff]
/// {@endtemplate}
void runMigrationDemo() {
  final metadata = UserMapping.metadata();
  final postgres = PostgreSqlDialect();
  final sqlite = SqliteDialect();

  final previous = SchemaSnapshot(
    tables: {
      'users': SchemaTable(
        name: 'users',
        columns: const {
          'id': SchemaColumn(
            name: 'id',
            type: 'BIGSERIAL',
            nullable: false,
            primaryKey: true,
          ),
          'email_address': SchemaColumn(
            name: 'email_address',
            type: 'VARCHAR(320)',
            nullable: false,
            unique: true,
          ),
          'display_name': SchemaColumn(
            name: 'display_name',
            type: 'VARCHAR(50)',
          ),
          'legacy_flag': SchemaColumn(name: 'legacy_flag', type: 'BOOLEAN'),
        },
      ),
    },
  );

  final current = SchemaSnapshot.fromEntities([
    metadata,
  ], columnType: (entity, column) => postgres.buildColumnType(entity, column));

  final diff = const DefaultSchemaDiffer().diff(previous, current);
  printLabel('Schema changes (${diff.getChanges().length})');
  final lines = <String>[
    for (final change in diff.getChanges())
      '${change.getKind().name.padRight(12)} ${change.getTable()}',
  ];
  printBlock(lines.join('\n'));

  final engines = [
    DialectEntry('PostgreSQL', postgres),
    DialectEntry('SQLite', sqlite),
  ];

  for (final entry in engines) {
    final statements = const DefaultMigrationScriptWriter().write(
      diff,
      entities: {'users': metadata},
      dialect: entry.dialect,
    );

    print('');
    printLabel('${entry.label} script (${statements.length} statements)');
    for (var index = 0; index < statements.length; index++) {
      printBlock(statements[index]);
      if (index != statements.length - 1) print('');
    }
  }

  printNote(
    'A table that exists only in the current snapshot would produce '
    'CREATE TABLE plus its indexes; here both snapshots have `users`, so the '
    'script contains column and index changes only.',
  );
  printNote(
    'The generated ADD COLUMN statements are not executed: adding a NOT NULL '
    'column without a default would fail on a table that already has rows.',
  );
}
