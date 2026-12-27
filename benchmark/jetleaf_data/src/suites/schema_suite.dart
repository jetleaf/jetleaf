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

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/mapping.dart';
import 'package:jetleaf_data_sql/jetleaf_data_sql.dart';

import '../harness.dart';
import '../support/fixtures.dart';

/// {@template bench_schema_suite}
/// Measures schema snapshot, diff, DDL generation and migration scripting.
///
/// The suite models the migration pipeline stage by stage: build a snapshot
/// from entity metadata, serialize it, diff it against the previous snapshot,
/// generate DDL per dialect, and render a migration script from the diff. All
/// stages are pure in-memory work.
///
/// ### See Also
/// - [BenchFixtures]
/// - [SchemaSnapshot]
/// - [SchemaDiffer]
/// {@endtemplate}
BenchmarkSuite schemaSuite(BenchFixtures fixtures) {
  final entities = [
    fixtures.userMetadata,
    fixtures.productMetadata,
    fixtures.orderMetadata,
  ];
  final postgresMapper = PostgresTypeMapper();

  final manyEntities = [
    for (var i = 0; i < 50; i++)
      EntityMetadata<Object>(
        entityClass: Class<Object>(null, PackageNames.DATA),
        entityType: _syntheticUserTypes[i % _syntheticUserTypes.length],
        simpleName: 'BenchUser$i',
        tableName: 'bench_users_$i',
        columns: fixtures.userMetadata.getColumns(),
        relationships: const [],
        indexes: fixtures.userMetadata.getIndexes(),
        fields: const {},
      ),
  ];

  final snapshot = SchemaSnapshot.fromEntities(
    entities,
    columnType: (entity, column) => postgresMapper.getColumnType(column),
  );
  final json = snapshot.toJson();

  final previous = SchemaSnapshot(
    tables: {
      'bench_users': SchemaTable(
        name: 'bench_users',
        columns: {
          'id': SchemaColumn(name: 'id', type: 'BIGSERIAL', primaryKey: true),
          'email_address': SchemaColumn(
            name: 'email_address',
            type: 'VARCHAR(100)',
          ),
        },
      ),
    },
  );

  const differ = DefaultSchemaDiffer();
  const writer = DefaultMigrationScriptWriter();

  final createAllDiff = differ.diff(SchemaSnapshot(), snapshot);
  final alterDiff = differ.diff(previous, snapshot);
  final entityMap = {
    for (final entity in entities) entity.getTableName().toLowerCase(): entity,
  };

  final postgresGenerator = DefaultSchemaGenerator(const PostgreSqlDialect());
  final mysqlGenerator = DefaultSchemaGenerator(const MySqlDialect());
  final sqliteGenerator = DefaultSchemaGenerator(const SqliteDialect());

  return BenchmarkSuite(
    name: 'schema',
    description:
        'Schema snapshot, diff, DDL generation and migration scripting.',
    benchmarks: [
      Benchmark(
        'schema.snapshot_from_entities_3',
        () => SchemaSnapshot.fromEntities(
          entities,
          columnType: (entity, column) => postgresMapper.getColumnType(column),
        ),
        description: 'Builds a snapshot for three entities.',
      ),
      Benchmark(
        'schema.snapshot_from_entities_50',
        () => SchemaSnapshot.fromEntities(
          manyEntities,
          columnType: (entity, column) => postgresMapper.getColumnType(column),
        ),
        description: 'Builds a snapshot for fifty tables.',
      ),
      Benchmark(
        'schema.snapshot_to_json',
        () => snapshot.toJson(),
        description: 'Serializes three tables to JSON.',
      ),
      Benchmark(
        'schema.snapshot_from_json',
        () => SchemaSnapshot.fromJson(json),
        description: 'Restores three tables from JSON.',
      ),
      Benchmark(
        'schema.diff_identical',
        () => differ.diff(snapshot, snapshot),
        description: 'Diffs a snapshot against itself.',
      ),
      Benchmark(
        'schema.diff_create_all',
        () => differ.diff(SchemaSnapshot(), snapshot),
        description: 'Diffs an empty schema against three tables.',
      ),
      Benchmark(
        'schema.diff_alter',
        () => differ.diff(previous, snapshot),
        description: 'Diffs a changed column and added tables.',
      ),
      Benchmark(
        'schema.generator_postgres',
        () => postgresGenerator.generateFor(fixtures.userMetadata),
        description: 'Generates PostgreSQL DDL for one entity.',
      ),
      Benchmark(
        'schema.generator_mysql',
        () => mysqlGenerator.generateFor(fixtures.userMetadata),
        description: 'Generates MySQL DDL for one entity.',
      ),
      Benchmark(
        'schema.generator_sqlite',
        () => sqliteGenerator.generateFor(fixtures.userMetadata),
        description: 'Generates SQLite DDL for one entity.',
      ),
      Benchmark(
        'schema.script_create_all_postgres',
        () => writer.write(
          createAllDiff,
          entities: entityMap,
          dialect: const PostgreSqlDialect(),
        ),
        description: 'Renders a full migration script for PostgreSQL.',
      ),
      Benchmark(
        'schema.script_create_all_mysql',
        () => writer.write(
          createAllDiff,
          entities: entityMap,
          dialect: const MySqlDialect(),
        ),
        description: 'Renders a full migration script for MySQL.',
      ),
      Benchmark(
        'schema.script_alter_postgres',
        () => writer.write(
          alterDiff,
          entities: entityMap,
          dialect: const PostgreSqlDialect(),
        ),
        description: 'Renders an alter script for PostgreSQL.',
      ),
    ],
  );
}

/// {@template bench_synthetic_user_type}
/// Five distinct runtime types used to give each synthetic table its own key.
///
/// [SchemaSnapshot.fromEntities] keys tables by table name, not entity type, so
/// the type only has to be distinct for the metadata to be well formed. The
/// cycle of five keeps the fixture allocation-free.
/// {@endtemplate}
const List<Type> _syntheticUserTypes = [
  _SyntheticUserTypeA,
  _SyntheticUserTypeB,
  _SyntheticUserTypeC,
  _SyntheticUserTypeD,
  _SyntheticUserTypeE,
];

/// {@template bench_synthetic_user_type_base}
/// Marker base for the synthetic entity types.
/// {@endtemplate}
abstract class _SyntheticUserType {}

class _SyntheticUserTypeA extends _SyntheticUserType {}

class _SyntheticUserTypeB extends _SyntheticUserType {}

class _SyntheticUserTypeC extends _SyntheticUserType {}

class _SyntheticUserTypeD extends _SyntheticUserType {}

class _SyntheticUserTypeE extends _SyntheticUserType {}
