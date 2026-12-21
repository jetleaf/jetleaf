// test/query/sql_query_rendering_operators_test.dart

import 'package:test/test.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data/src/dialect/base/database_dialect.dart';
import 'package:jetleaf_data/src/dialect/base/sql_dialect.dart';
import 'package:jetleaf_data/src/dialect/mysql/mysql_dialect.dart';
import 'package:jetleaf_data/src/dialect/postgres/postgres_dialect.dart';
import 'package:jetleaf_data/src/dialect/sqlite/sqlite_dialect.dart';
import 'package:jetleaf_data/src/exception/mapping_exception.dart';

import './manual_metadata.dart';

void main() {
  final metadata = manualUserMetadata();

  RenderedQuery render(
    SqlDialect dialect,
    String property,
    PartOperator operator, {
    bool ignoreCase = false,
    List<Object?> values = const [],
  }) {
    final part = Part(property: property, operator: operator, ignoreCase: ignoreCase);
    return dialect.renderQuery(
      QueryCriteria.select(
        metadata: metadata,
        predicate: PartCriterion(part),
        values: values,
      ),
    );
  }

  group('Matches', () {
    test('renders REGEXP on PostgreSQL with a dollar placeholder', () {
      final rendered = render(
        const PostgreSqlDialect(),
        'email',
        PartOperator.matches,
        values: ['^ada'],
      );
      expect(rendered.getSql(), contains('"email" REGEXP \$1'));
      expect(rendered.getParameters(), ['^ada']);
    });

    test('renders REGEXP on MySQL', () {
      final rendered = render(
        const MySqlDialect(),
        'email',
        PartOperator.matches,
        values: ['^ada'],
      );
      expect(rendered.getSql(), contains('REGEXP ?'));
      expect(rendered.getParameters(), ['^ada']);
    });

    test('ignoreCase lowercases both sides', () {
      final rendered = render(
        const PostgreSqlDialect(),
        'email',
        PartOperator.matches,
        ignoreCase: true,
        values: ['^ada'],
      );
      expect(rendered.getSql(), contains('LOWER("email") REGEXP LOWER(\$1)'));
    });

    test('SQLite fails loudly instead of degrading to LIKE', () {
      expect(
        () => render(
          const SqliteDialect(),
          'email',
          PartOperator.matches,
          values: ['^ada'],
        ),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });
  });

  group('emptiness operators', () {
    test('IsEmpty is rejected with an EXISTS explanation', () {
      expect(
        () => render(const PostgreSqlDialect(), 'orders', PartOperator.isEmpty),
        throwsA(
          isA<QueryDerivationException>().having(
            (error) => error.getMessage(),
            'message',
            contains('EXISTS'),
          ),
        ),
      );
    });

    test('IsNotEmpty is rejected too', () {
      expect(
        () => render(const PostgreSqlDialect(), 'orders', PartOperator.isNotEmpty),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('existence operators', () {
    test('Exists is rejected as a predicate subquery', () {
      expect(
        () => render(const PostgreSqlDialect(), 'orders', PartOperator.exists),
        throwsA(
          isA<QueryDerivationException>().having(
            (error) => error.getMessage(),
            'message',
            contains('subquery'),
          ),
        ),
      );
    });

    test('NotExists is rejected too', () {
      expect(
        () => render(const PostgreSqlDialect(), 'orders', PartOperator.notExists),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('geo operators', () {
    test('Near is rejected', () {
      expect(
        () => render(const PostgreSqlDialect(), 'age', PartOperator.near, values: [1]),
        throwsA(
          isA<QueryDerivationException>().having(
            (error) => error.getMessage(),
            'message',
            contains('geo'),
          ),
        ),
      );
    });

    test('Within is rejected', () {
      expect(
        () => render(const PostgreSqlDialect(), 'age', PartOperator.within, values: [1]),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });
}
