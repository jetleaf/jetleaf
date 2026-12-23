// test/query/sql_query_rendering_types_test.dart
//
// Statement-shape tests for SqlQueryRendering.renderQuery: every QueryType must
// produce its own statement (or be rejected), never fall through to SELECT.
// Metadata is hand-built, so no runtime registry is involved.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/paging.dart';
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import './manual_metadata.dart';

void main() {
  final metadata = manualUserMetadata();
  const dialect = SqliteDialect();

  PartCriterion equals(String property) =>
      PartCriterion(Part(property: property, operator_: PartOperator.equals));

  group('renderQuery statement shapes', () {
    test('select projects rows with the predicate', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: metadata,
          predicate: equals('email'),
          values: ['ada@example.com'],
        ),
      );

      expect(rendered.getSql(), startsWith('SELECT '));
      expect(rendered.getSql(), contains('FROM "manual_users"'));
      expect(rendered.getSql(), contains('WHERE "email" = ?'));
      expect(rendered.getParameters(), ['ada@example.com']);
    });

    test('count aggregates and ignores sort, limit and offset', () {
      final rendered = dialect.renderQuery(
        QueryCriteria(
          metadata: metadata,
          type: QueryType.count,
          predicate: equals('active'),
          values: [true],
          sort: Sort.by([SortOrder.asc('email')]),
          limit: 10,
          offset: 5,
        ),
      );

      final sql = rendered.getSql();
      expect(sql, startsWith('SELECT COUNT(*) FROM "manual_users"'));
      expect(sql, contains('WHERE "active" = ?'));
      expect(sql, isNot(contains('ORDER BY')));
      expect(sql, isNot(contains('LIMIT')));
      expect(sql, isNot(contains('OFFSET')));
      expect(rendered.getParameters(), [true]);
    });

    test('exists probes at most one row', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.exists(metadata: metadata),
      );

      expect(rendered.getSql(), startsWith('SELECT 1 FROM "manual_users"'));
      expect(rendered.getSql(), endsWith('LIMIT 1'));
    });

    test('delete removes the matching rows', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.delete(
          metadata: metadata,
          predicate: equals('email'),
          values: ['ada@example.com'],
        ),
      );

      expect(rendered.getSql(), 'DELETE FROM "manual_users" WHERE "email" = ?');
      expect(rendered.getParameters(), ['ada@example.com']);
    });

    test('update is rejected and points at buildUpdateQuery', () {
      expect(
        () => dialect.renderQuery(
          QueryCriteria(
            metadata: metadata,
            type: QueryType.update,
            predicate: equals('email'),
            values: ['ada@example.com'],
          ),
        ),
        throwsA(
          isA<UnsupportedOperationException>().having(
            (error) => error.toString(),
            'message',
            allOf(contains('buildUpdateQuery'), contains('SET')),
          ),
        ),
      );
    });
  });
}
