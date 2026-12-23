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

import 'package:jetleaf_data/driver.dart';
import 'package:jetleaf_data/mapping.dart';

import '../harness.dart';
import '../support/fixtures.dart';

/// {@template bench_metadata_suite}
/// Measures entity metadata construction, derived accessors and mapping.
///
/// It covers the work that happens once per entity type (building the
/// descriptor) and the work that happens per row (column lookups, attribute
/// access, type conversion and row mapping). The reflective annotation scan
/// done by `EntityMetadataBuilder` is not included: it needs generated AOT
/// artifacts, and the benchmark project runs without a build step. Everything
/// downstream of that scan is measured here with hand-registered fields.
///
/// ### See Also
/// - [BenchFixtures]
/// - [BenchmarkSuite]
/// {@endtemplate}
BenchmarkSuite metadataSuite(BenchFixtures fixtures) {
  final user = fixtures.userMetadata;
  final order = fixtures.orderMetadata;
  final product = fixtures.productMetadata;
  final converters = TypeConverterRegistry.defaults();
  final mapper = EntityRowMapper<BenchUser>(user);
  final row = fixtures.userRow(id: 42);
  final instance = fixtures.user();
  final emailColumn = user.columnByProperty('email')!;
  final ageColumn = user.columnByProperty('age')!;
  final activeColumn = user.columnByProperty('active')!;
  final createdAtColumn = user.columnByProperty('createdAt')!;
  final statusColumn = product.columnByProperty('status')!;

  final columnList = user.getColumns();
  final relationshipList = order.getRelationships();
  final fieldMap = fixtures.userEntity.fields;

  return BenchmarkSuite(
    name: 'metadata',
    description: 'Entity metadata construction, derived accessors and mapping.',
    benchmarks: [
      Benchmark('metadata.construct_user', () {
        EntityMetadata<BenchUser>(
          entityClass: fixtures.userEntity.handle,
          entityType: BenchUser,
          simpleName: 'BenchUser',
          tableName: 'bench_users',
          columns: columnList,
          relationships: const [],
          indexes: const [],
          fields: fieldMap,
        );
      }, description: 'Builds EntityMetadata from nine column descriptors.'),
      Benchmark('metadata.construct_order_with_relationship', () {
        EntityMetadata<BenchOrder>(
          entityClass: fixtures.orderEntity.handle,
          entityType: BenchOrder,
          simpleName: 'BenchOrder',
          tableName: 'bench_orders',
          columns: order.getColumns(),
          relationships: relationshipList,
          indexes: const [],
          fields: fixtures.orderEntity.fields,
        );
      }, description: 'Builds EntityMetadata with a to-one relationship.'),
      Benchmark(
        'metadata.get_id_column',
        () => user.getIdColumn(),
        description: 'Scans columns for the identifier.',
      ),
      Benchmark(
        'metadata.get_insert_columns',
        () => user.getInsertColumns(),
        description: 'Filters insertable columns and skips generated ids.',
      ),
      Benchmark(
        'metadata.get_update_columns',
        () => user.getUpdateColumns(),
        description: 'Filters updatable columns and skips the id.',
      ),
      Benchmark(
        'metadata.get_select_columns',
        () => user.getSelectColumns(),
        description: 'Returns the select projection.',
      ),
      Benchmark(
        'metadata.column_by_property',
        () => user.columnByProperty('version'),
        description: 'Exact property lookup for the last column.',
      ),
      Benchmark(
        'metadata.column_by_name',
        () => user.columnByName('EMAIL_ADDRESS'),
        description: 'Case-insensitive physical-name lookup.',
      ),
      Benchmark(
        'metadata.relationship_by_property',
        () => order.relationshipByProperty('owner'),
        description: 'Finds a to-one association by property.',
      ),
      Benchmark(
        'metadata.get_qualified_table_name',
        () => order.getQualifiedTableName(),
        description: 'Composes catalog, schema and table.',
      ),
      Benchmark(
        'metadata.new_instance',
        () => user.newInstance(),
        description: 'Constructs an entity through the registered constructor.',
      ),
      Benchmark(
        'metadata.read_attribute',
        () => user.readAttribute(instance, 'email'),
        description: 'Reads one mapped property through a reflective field.',
      ),
      Benchmark(
        'metadata.write_attribute',
        () => user.writeAttribute(instance, 'email', 'user1@example.com'),
        description: 'Writes one mapped property through a reflective field.',
      ),
      Benchmark('mapping.to_column', () {
        converters.toColumn(36, int);
        converters.toColumn('ada@example.com', String);
        converters.toColumn(true, bool);
        converters.toColumn(DateTime.utc(2024, 1, 1), DateTime);
        converters.toColumn(BenchStatus.active, BenchStatus);
      }, description: 'Converts five attribute values to column values.'),
      Benchmark('mapping.from_column', () {
        converters.fromColumn('36', int);
        converters.fromColumn(1, bool);
        converters.fromColumn('2024-01-01T00:00:00.000Z', DateTime);
        converters.fromColumn('active', BenchStatus);
      }, description: 'Converts four raw column values back to Dart values.'),
      Benchmark('mapping.from_column_value', () {
        converters.fromColumnValue(ageColumn, '36');
        converters.fromColumnValue(activeColumn, 1);
        converters.fromColumnValue(createdAtColumn, '2024-01-01T00:00:00.000Z');
        converters.fromColumnValue(statusColumn, 'active');
        converters.fromColumnValue(emailColumn, 'ada@example.com');
      }, description: 'Uses column metadata to drive five conversions.'),
      Benchmark(
        'mapping.row_mapper',
        () => mapper.mapRow(row),
        description: 'Hydrates a nine-column row into an entity.',
      ),
      Benchmark('mapping.naming_snake_case', () {
        NamingStrategy.snakeCase.classToTableName('UserProfile');
        for (final name in const [
          'createdAt',
          'HTMLParser',
          'field2Go',
          'isActive',
        ]) {
          NamingStrategy.snakeCase.fieldToColumnName(name);
        }
      }, description: 'Applies snake_case to five names.'),
      Benchmark('mapping.naming_camel_case', () {
        NamingStrategy.camelCase.classToTableName('UserProfile');
        for (final name in const [
          'created_at',
          'HTMLParser',
          'field2Go',
          'is_active',
        ]) {
          NamingStrategy.camelCase.fieldToColumnName(name);
        }
      }, description: 'Applies camelCase to five names.'),
    ],
  );
}
