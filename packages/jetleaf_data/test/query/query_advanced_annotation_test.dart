// test/query/query_advanced_annotation_test.dart

import 'package:test/test.dart';
import 'package:jetleaf_data/src/annotation/query.dart';
import 'package:jetleaf_data/src/annotation/query_advanced.dart';
import 'package:jetleaf_data/src/query/lock_mode.dart';

void main() {
  group('@Query countQuery', () {
    test('defaults to null', () {
      const query = Query('SELECT u FROM User u');
      expect(query.countQuery, isNull);
      expect(query.nativeQuery, isFalse);
    });

    test('carries the declared count statement', () {
      const query = Query(
        'SELECT u FROM User u WHERE u.active = true',
        countQuery: 'SELECT COUNT(u) FROM User u WHERE u.active = true',
      );
      expect(query.countQuery, startsWith('SELECT COUNT'));
    });

    test('participates in equality', () {
      expect(
        const Query('q', countQuery: 'c1'),
        isNot(const Query('q', countQuery: 'c2')),
      );
      expect(
        const Query('q', countQuery: 'c'),
        const Query('q', countQuery: 'c'),
      );
    });
  });

  group('@Modifying flushAutomatically', () {
    test('defaults to false', () {
      const modifying = Modifying();
      expect(modifying.clearAutomatically, isFalse);
      expect(modifying.flushAutomatically, isFalse);
    });

    test('carries both flags', () {
      const modifying = Modifying(clearAutomatically: true, flushAutomatically: true);
      expect(modifying.clearAutomatically, isTrue);
      expect(modifying.flushAutomatically, isTrue);
    });

    test('participates in equality', () {
      expect(
        const Modifying(flushAutomatically: true),
        isNot(const Modifying(flushAutomatically: false)),
      );
    });
  });

  group('LockModeType', () {
    test('classifies pessimistic modes', () {
      expect(LockModeType.read.isPessimistic(), isTrue);
      expect(LockModeType.write.isPessimistic(), isTrue);
      expect(LockModeType.pessimisticRead.isPessimistic(), isTrue);
      expect(LockModeType.pessimisticWrite.isPessimistic(), isTrue);
      expect(LockModeType.pessimisticForceIncrement.isPessimistic(), isTrue);
      expect(LockModeType.optimistic.isPessimistic(), isFalse);
    });

    test('optimistic is exclusive? no, and does not lock', () {
      expect(LockModeType.optimistic.isOptimistic(), isTrue);
      expect(LockModeType.optimistic.isExclusive(), isFalse);
      expect(LockModeType.optimistic.isPessimistic(), isFalse);
    });

    test('exclusive modes', () {
      expect(LockModeType.write.isExclusive(), isTrue);
      expect(LockModeType.pessimisticWrite.isExclusive(), isTrue);
      expect(LockModeType.pessimisticForceIncrement.isExclusive(), isTrue);
      expect(LockModeType.read.isExclusive(), isFalse);
      expect(LockModeType.pessimisticRead.isExclusive(), isFalse);
    });
  });

  group('@Lock', () {
    test('carries the mode', () {
      const lock = Lock(LockModeType.pessimisticWrite);
      expect(lock.value, LockModeType.pessimisticWrite);
      expect(lock.getValue(), LockModeType.pessimisticWrite);
      expect(lock.annotationType, Lock);
    });

    test('participates in equality', () {
      expect(const Lock(LockModeType.read), isNot(const Lock(LockModeType.write)));
      expect(const Lock(LockModeType.read), const Lock(LockModeType.read));
    });
  });

  group('@EntityGraph', () {
    test('defaults to no attribute paths', () {
      const graph = EntityGraph();
      expect(graph.attributePaths, isEmpty);
    });

    test('carries attribute paths', () {
      const graph = EntityGraph(attributePaths: ['orders', 'profile']);
      expect(graph.getAttributePaths(), ['orders', 'profile']);
      expect(graph.annotationType, EntityGraph);
    });
  });

  group('@QueryHints', () {
    test('hint carries name and value', () {
      const hint = QueryHint(name: 'timeout', value: '5000');
      expect(hint.name, 'timeout');
      expect(hint.value, '5000');
      expect(hint.annotationType, QueryHint);
    });

    test('groups hints in order', () {
      const hints = QueryHints([
        QueryHint(name: 'timeout', value: '5000'),
        QueryHint(name: 'readOnly', value: 'true'),
      ]);
      expect(hints.getValue().map((hint) => hint.name), ['timeout', 'readOnly']);
      expect(hints.annotationType, QueryHints);
    });

    test('participates in equality by hint content', () {
      expect(
        const QueryHints([QueryHint(name: 'a', value: '1')]),
        const QueryHints([QueryHint(name: 'a', value: '1')]),
      );
      expect(
        const QueryHints([QueryHint(name: 'a', value: '1')]),
        isNot(const QueryHints([QueryHint(name: 'a', value: '2')])),
      );
    });
  });

  group('@Procedure', () {
    test('defaults to a null procedure name', () {
      const procedure = Procedure();
      expect(procedure.procedureName, isNull);
      expect(procedure.getProcedureName(), isNull);
    });

    test('carries an explicit procedure name', () {
      const procedure = Procedure(procedureName: 'user_stats');
      expect(procedure.procedureName, 'user_stats');
      expect(procedure.annotationType, Procedure);
    });
  });
}
