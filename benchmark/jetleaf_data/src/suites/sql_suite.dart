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

import 'package:jetleaf_data/paging.dart';
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data_sql/jetleaf_data_sql.dart';

import '../harness.dart';
import '../support/fixtures.dart';

/// {@template bench_sql_suite}
/// Measures SQL rendering and DDL generation for every relational dialect.
///
/// The same criteria and metadata are rendered through SQLite, PostgreSQL and
/// MySQL, so differences between dialects are visible in the numbers. Nothing
/// touches a database: this isolates the string-building and placeholder work
/// that happens on every statement.
///
/// ### See Also
/// - [BenchFixtures]
/// - [SqlDialect]
/// {@endtemplate}
BenchmarkSuite sqlSuite(BenchFixtures fixtures) {
  final user = fixtures.userMetadata;
  final product = fixtures.productMetadata;
  final index = product.getIndexes().first;

  final simpleSelect = QueryCriteria.select(
    metadata: user,
    predicate: PartCriterion(
      const Part(property: 'email', operator_: PartOperator.equals),
    ),
    values: const ['ada@example.com'],
  );

  final complexSelect = QueryCriteria.select(
    metadata: user,
    predicate: CompositeCriterion.and([
      PartCriterion(
        const Part(property: 'age', operator_: PartOperator.greaterThanEqual),
      ),
      PartCriterion(
        const Part(property: 'active', operator_: PartOperator.isTrue),
      ),
      PartCriterion(
        const Part(
          property: 'lastName',
          operator_: PartOperator.containing,
          ignoreCase: true,
        ),
      ),
      CompositeCriterion.or([
        PartCriterion(
          const Part(property: 'email', operator_: PartOperator.in_),
        ),
        PartCriterion(
          const Part(
            property: 'firstName',
            operator_: PartOperator.startingWith,
          ),
        ),
      ]),
    ]),
    values: const [
      30,
      'Lov',
      ['a@b.c', 'd@e.f'],
      'Ad',
    ],
    sort: Sort.by([SortOrder.desc('createdAt'), SortOrder.asc('lastName')]),
    limit: 20,
    offset: 40,
  );

  final countCriteria = QueryCriteria.count(
    metadata: user,
    predicate: PartCriterion(
      const Part(property: 'active', operator_: PartOperator.isTrue),
    ),
  );

  final deleteCriteria = QueryCriteria.delete(
    metadata: user,
    predicate: PartCriterion(
      const Part(property: 'age', operator_: PartOperator.lessThan),
    ),
    values: const [18],
  );

  final benchmarks = <Benchmark>[];

  void addDialect(String label, SqlDialect dialect, SqlTypeMapper typeMapper) {
    benchmarks.addAll([
      Benchmark(
        'sql.$label.render_select_simple',
        () => dialect.renderQuery(simpleSelect),
        description: 'Renders one equality predicate.',
      ),
      Benchmark(
        'sql.$label.render_select_complex',
        () => dialect.renderQuery(complexSelect),
        description: 'Renders nested AND/OR, IN, LIKE, sort, limit and offset.',
      ),
      Benchmark(
        'sql.$label.render_count',
        () => dialect.renderQuery(countCriteria),
        description: 'Renders a count projection.',
      ),
      Benchmark(
        'sql.$label.render_delete',
        () => dialect.renderQuery(deleteCriteria),
        description: 'Renders a conditional delete.',
      ),
      Benchmark(
        'sql.$label.build_insert',
        () => dialect.buildInsertQuery(user),
        description: 'Builds the INSERT column list and placeholders.',
      ),
      Benchmark(
        'sql.$label.build_update',
        () => dialect.buildUpdateQuery(user),
        description: 'Builds the UPDATE assignment list.',
      ),
      Benchmark(
        'sql.$label.build_delete',
        () => dialect.buildDeleteQuery(user),
        description: 'Builds the DELETE by id.',
      ),
      Benchmark(
        'sql.$label.create_table',
        () => dialect.buildCreateTableQuery(user),
        description: 'Renders CREATE TABLE with every column.',
      ),
      Benchmark(
        'sql.$label.create_table_with_indexes',
        () => dialect.buildCreateTableQuery(product),
        description: 'Renders CREATE TABLE for an indexed entity.',
      ),
      Benchmark(
        'sql.$label.create_index',
        () => dialect.buildCreateIndexQuery(product, index),
        description: 'Renders CREATE INDEX.',
      ),
      Benchmark(
        'sql.$label.drop_table',
        () => dialect.buildDropTableQuery(user),
        description: 'Renders DROP TABLE.',
      ),
      Benchmark(
        'sql.$label.inspect_columns',
        () => dialect.buildInspectColumnsQuery(user),
        description: 'Renders the dialect column-introspection statement.',
      ),
      Benchmark('sql.$label.type_mapping', () {
        for (final column in user.getColumns()) {
          typeMapper.getColumnType(column);
        }
      }, description: 'Maps nine columns to database types.'),
    ]);
  }

  addDialect('sqlite', const SqliteDialect(), SqliteTypeMapper());
  addDialect('postgres', const PostgreSqlDialect(), PostgresTypeMapper());
  addDialect('mysql', const MySqlDialect(), MySqlTypeMapper());

  return BenchmarkSuite(
    name: 'sql',
    description:
        'SQL statement rendering and DDL for SQLite, PostgreSQL and MySQL.',
    benchmarks: benchmarks,
  );
}
