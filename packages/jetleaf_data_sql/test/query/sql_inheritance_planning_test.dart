// test/query/sql_inheritance_planning_test.dart
//
// Query-planning tests for single-table, joined and table-per-class
// inheritance. The hierarchy is injected through a test dialect, so no runtime
// registry or generated code is involved.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import './inheritance_metadata.dart';

/// A SQLite dialect that returns a fixed hierarchy instead of resolving one
/// from the runtime registry.
final class _HierarchyDialect extends AbstractSqlDialect {
  final List<EntityMetadata<dynamic>> hierarchy;

  _HierarchyDialect(this.hierarchy);

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.questionMark;

  @override
  bool supportsReturning() => false;

  @override
  bool supportsCreateIndexIfNotExists() => true;

  @override
  String getUnboundedLimitLiteral() => '-1';

  @override
  String getName() => 'sqlite';

  @override
  SqlTypeMapper getTypeMapper() => SqliteTypeMapper();

  @override
  List<EntityMetadata<dynamic>> resolveInheritanceHierarchy(
    EntityMetadata<dynamic> metadata,
  ) => hierarchy;
}

PartCriterion _equals(String property) =>
    PartCriterion(Part(property: property, operator_: PartOperator.equals));

void main() {
  group('joined inheritance', () {
    late List<EntityMetadata<dynamic>> hierarchy;
    late _HierarchyDialect dialect;

    setUp(() {
      hierarchy = joinedHierarchy();
      dialect = _HierarchyDialect(hierarchy);
    });

    EntityMetadata<dynamic> get(String simpleName) =>
        hierarchy.firstWhere((entry) => entry.getSimpleName() == simpleName);

    test('a subclass query joins its ancestors by id', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: get('JoinedCardPayment'),
          predicate: _equals('reference'),
          values: ['ref-1'],
        ),
      );

      final sql = rendered.getSql();
      expect(sql, startsWith('SELECT '));
      expect(sql, contains('FROM "card_payments" AS "e"'));
      expect(
        sql,
        contains('INNER JOIN "payments" AS "i1" ON "e"."id" = "i1"."id"'),
      );
      expect(sql, isNot(contains('cash_payments')));
      expect(rendered.getParameters(), ['ref-1']);
    });

    test('a subclass projection reads inherited columns from the ancestor', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(metadata: get('JoinedCardPayment')),
      );

      final sql = rendered.getSql();
      expect(sql, contains('"i1"."id" AS "id"'));
      expect(sql, contains('"i1"."payment_reference" AS "payment_reference"'));
      expect(sql, contains('"e"."card_number" AS "card_number"'));
      expect(sql, contains('NULL AS "cash_amount"'));
      expect(sql, contains("'JoinedCardPayment' AS \"dtype\""));
    });

    test(
      'a subclass predicate on an inherited column uses the ancestor alias',
      () {
        final rendered = dialect.renderQuery(
          QueryCriteria.select(
            metadata: get('JoinedCardPayment'),
            predicate: _equals('reference'),
            values: ['ref-2'],
          ),
        );

        expect(rendered.getSql(), contains('"i1"."payment_reference" = ?'));
      },
    );

    test('a subclass sort uses the owning table alias', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: get('JoinedCardPayment'),
          sort: Sort.by([
            SortOrder.asc('reference'),
            SortOrder.desc('cardNumber'),
          ]),
        ),
      );

      expect(
        rendered.getSql(),
        contains(
          'ORDER BY "i1"."payment_reference" ASC, "e"."card_number" DESC',
        ),
      );
    });

    test(
      'a root query left-joins every subclass and projects a discriminator case',
      () {
        final rendered = dialect.renderQuery(
          QueryCriteria.select(metadata: get('JoinedPayment')),
        );

        final sql = rendered.getSql();
        expect(sql, contains('FROM "payments" AS "e"'));
        expect(
          sql,
          contains('LEFT JOIN "card_payments" AS "i1" ON "e"."id" = "i1"."id"'),
        );
        expect(
          sql,
          contains('LEFT JOIN "cash_payments" AS "i2" ON "e"."id" = "i2"."id"'),
        );
        expect(
          sql,
          contains(
            'CASE WHEN "i2"."id" IS NOT NULL THEN \'JoinedCashPayment\' '
            'WHEN "i1"."id" IS NOT NULL THEN \'JoinedCardPayment\' '
            'ELSE \'JoinedPayment\' END AS "dtype"',
          ),
        );
      },
    );

    test('a root query projects subclass columns from their joined tables', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(metadata: get('JoinedPayment')),
      );

      final sql = rendered.getSql();
      expect(sql, contains('"e"."payment_reference" AS "payment_reference"'));
      expect(sql, contains('"i1"."card_number" AS "card_number"'));
      expect(sql, contains('"i2"."cash_amount" AS "cash_amount"'));
    });

    test('a root predicate on a subtype column uses the joined table', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: get('JoinedPayment'),
          predicate: _equals('cardNumber'),
          values: ['4111'],
        ),
      );

      expect(rendered.getSql(), contains('"i1"."card_number" = ?'));
      expect(rendered.getParameters(), ['4111']);
    });

    test('paging applies to the outer query', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: get('JoinedPayment'),
          sort: Sort.by([SortOrder.asc('reference')]),
          limit: 10,
          offset: 20,
        ),
      );

      final sql = rendered.getSql();
      expect(sql, contains('ORDER BY "e"."payment_reference" ASC'));
      expect(sql, endsWith('LIMIT 10 OFFSET 20'));
    });

    test('count keeps the joined source but aggregates', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.count(metadata: get('JoinedPayment')),
      );

      expect(
        rendered.getSql(),
        startsWith('SELECT COUNT(*) FROM "payments" AS "e"'),
      );
      expect(rendered.getSql(), contains('LEFT JOIN "card_payments"'));
    });

    test('bulk delete is rejected for a joined hierarchy', () {
      expect(
        () => dialect.renderQuery(
          QueryCriteria.delete(metadata: get('JoinedPayment')),
        ),
        throwsA(isA<UnsupportedOperationException>()),
      );
      expect(
        () => dialect.renderQuery(
          QueryCriteria.delete(metadata: get('JoinedCardPayment')),
        ),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });
  });

  group('single-table inheritance', () {
    late _HierarchyDialect dialect;

    setUp(() {
      dialect = _HierarchyDialect(singleTableHierarchy());
    });

    test(
      'a root query projects every subtype column without a discriminator filter',
      () {
        final hierarchy = singleTableHierarchy();
        final rendered = dialect.renderQuery(
          QueryCriteria.select(metadata: hierarchy.first),
        );

        final sql = rendered.getSql();
        expect(sql, startsWith('SELECT '));
        expect(sql, contains('"breed"'));
        expect(sql, contains('"dtype"'));
        expect(sql, contains('FROM "animals"'));
        expect(sql, isNot(contains('WHERE')));
      },
    );

    test(
      'a root sort on a subtype column resolves through the shared table',
      () {
        final hierarchy = singleTableHierarchy();
        final rendered = dialect.renderQuery(
          QueryCriteria.select(
            metadata: hierarchy.first,
            sort: Sort.by([SortOrder.asc('breed')]),
          ),
        );

        expect(rendered.getSql(), contains('ORDER BY "breed" ASC'));
      },
    );

    test(
      'a subclass query filters on the discriminator and binds its value',
      () {
        final hierarchy = singleTableHierarchy();
        final rendered = dialect.renderQuery(
          QueryCriteria.select(
            metadata: hierarchy.last,
            predicate: _equals('species'),
            values: ['canine'],
          ),
        );

        expect(rendered.getSql(), contains('"species" = ?'));
        expect(rendered.getSql(), contains('"dtype" = ?'));
        expect(rendered.getParameters(), ['canine', 'SingleDog']);
      },
    );

    test('bulk delete is allowed on a single table', () {
      final hierarchy = singleTableHierarchy();
      final rendered = dialect.renderQuery(
        QueryCriteria.delete(
          metadata: hierarchy.last,
          predicate: _equals('id'),
          values: ['a1'],
        ),
      );

      expect(rendered.getSql(), startsWith('DELETE FROM "animals"'));
      expect(rendered.getParameters(), ['a1', 'SingleDog']);
    });
  });

  group('table-per-class inheritance', () {
    late List<EntityMetadata<dynamic>> hierarchy;
    late _HierarchyDialect dialect;

    setUp(() {
      hierarchy = tablePerClassHierarchy();
      dialect = _HierarchyDialect(hierarchy);
    });

    EntityMetadata<dynamic> get(String simpleName) =>
        hierarchy.firstWhere((entry) => entry.getSimpleName() == simpleName);

    test('a root query reads through a union of every member table', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(metadata: get('UnionVehicle')),
      );

      final sql = rendered.getSql();
      expect(sql, contains('FROM (SELECT '));
      expect(sql, contains('FROM "vehicles"'));
      expect(sql, contains('UNION ALL SELECT '));
      expect(sql, contains('FROM "cars"'));
      expect(sql, contains(') AS "e"'));
      expect(sql, contains("'UnionVehicle' AS \"dtype\""));
      expect(sql, contains("'UnionCar' AS \"dtype\""));
      expect(sql, contains('NULL AS "car_model"'));
    });

    test('predicates, sort and paging apply to the union', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: get('UnionVehicle'),
          predicate: _equals('label'),
          values: ['van'],
          sort: Sort.by([SortOrder.desc('model')]),
          limit: 5,
          offset: 10,
        ),
      );

      final sql = rendered.getSql();
      expect(sql, contains('"e"."vehicle_label" = ?'));
      expect(sql, contains('ORDER BY "e"."car_model" DESC'));
      expect(sql, endsWith('LIMIT 5 OFFSET 10'));
      expect(rendered.getParameters(), ['van']);
    });

    test('count and exists read through the union', () {
      final count = dialect.renderQuery(
        QueryCriteria.count(metadata: get('UnionVehicle')),
      );
      expect(count.getSql(), startsWith('SELECT COUNT(*) FROM (SELECT '));

      final exists = dialect.renderQuery(
        QueryCriteria.exists(metadata: get('UnionVehicle')),
      );
      expect(exists.getSql(), startsWith('SELECT 1 FROM (SELECT '));
      expect(exists.getSql(), endsWith('LIMIT 1'));
    });

    test('findById targets the union column', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: get('UnionVehicle'),
          predicate: _equals('id'),
          values: ['v1'],
        ),
      );

      expect(rendered.getSql(), contains('"e"."id" = ?'));
      expect(rendered.getParameters(), ['v1']);
    });

    test(
      'bulk delete is rejected for the union root but allowed for a member',
      () {
        expect(
          () => dialect.renderQuery(
            QueryCriteria.delete(metadata: get('UnionVehicle')),
          ),
          throwsA(isA<UnsupportedOperationException>()),
        );

        final member = dialect.renderQuery(
          QueryCriteria.delete(
            metadata: get('UnionCar'),
            predicate: _equals('id'),
            values: ['c1'],
          ),
        );
        expect(member.getSql(), 'DELETE FROM "cars" WHERE "id" = ?');
        expect(member.getParameters(), ['c1']);
      },
    );

    test('a member query does not filter on a discriminator column', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: get('UnionCar'),
          predicate: _equals('model'),
          values: ['model-s'],
        ),
      );

      expect(rendered.getSql(), contains('"car_model" = ?'));
      expect(rendered.getSql(), isNot(contains('"dtype" =')));
      expect(rendered.getParameters(), ['model-s']);
    });
  });
}
