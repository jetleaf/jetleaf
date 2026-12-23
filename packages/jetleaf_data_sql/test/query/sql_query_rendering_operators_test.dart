// test/query/sql_query_rendering_operators_test.dart

import 'package:test/test.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data/jetleaf_data.dart' show QueryDerivationException;

import 'package:jetleaf_data_sql/mysql.dart';
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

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
    final part = Part(
      property: property,
      operator: operator,
      ignoreCase: ignoreCase,
    );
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
        () => render(
          const PostgreSqlDialect(),
          'orders',
          PartOperator.isNotEmpty,
        ),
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
        () =>
            render(const PostgreSqlDialect(), 'orders', PartOperator.notExists),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('geo operators', () {
    test('Near is rejected', () {
      expect(
        () => render(
          const PostgreSqlDialect(),
          'age',
          PartOperator.near,
          values: [1],
        ),
        throwsA(
          isA<QueryDerivationException>().having(
            (error) => error.getMessage(),
            'message',
            contains('GeoCircle'),
          ),
        ),
      );
    });

    test('Within is rejected', () {
      expect(
        () => render(
          const PostgreSqlDialect(),
          'age',
          PartOperator.within,
          values: [1],
        ),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('query hints', () {
    test('a comment hint prefixes the statement', () {
      final rendered = const PostgreSqlDialect().renderQuery(
        QueryCriteria.select(
          metadata: metadata,
          queryHints: const {'comment': 'orders report'},
        ),
      );

      expect(rendered.getSql(), startsWith('/* orders report */ SELECT'));
    });

    test('execution hints are accepted without changing the text', () {
      final rendered = const PostgreSqlDialect().renderQuery(
        QueryCriteria.select(
          metadata: metadata,
          queryHints: const {'timeout': '5000', 'fetchSize': '100', 'maxRows': '10'},
        ),
      );

      expect(rendered.getSql(), startsWith('SELECT'));
    });

    test('a comment cannot terminate the hint comment early', () {
      final rendered = const PostgreSqlDialect().renderQuery(
        QueryCriteria.select(
          metadata: metadata,
          queryHints: const {'comment': 'a */ b'},
        ),
      );

      expect(rendered.getSql(), startsWith('/* a * / b */ SELECT'));
    });

    test('an unsupported hint is rejected instead of dropped', () {
      expect(
        () => const PostgreSqlDialect().renderQuery(
          QueryCriteria.select(
            metadata: metadata,
            queryHints: const {'optimizer': 'fast'},
          ),
        ),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });
  });
}