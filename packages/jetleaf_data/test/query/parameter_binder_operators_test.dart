// test/query/parameter_binder_operators_test.dart

import 'package:test/test.dart';
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data/src/exception/mapping_exception.dart';

import './manual_metadata.dart';

void main() {
  final metadata = manualUserMetadata();
  final binder = ParameterBinder();

  BoundParameters bind(String method, List<Object?> args) {
    final tree = PartTree.parse(method, metadata: metadata);
    return binder.bindDerived(args, tree, methodName: method);
  }

  group('argument-free operators', () {
    test('IsEmpty consumes nothing', () {
      expect(bind('findByOrdersIsEmpty', const []).getPositional(), isEmpty);
    });

    test('IsNotEmpty consumes nothing', () {
      expect(bind('findByOrdersIsNotEmpty', const []).getPositional(), isEmpty);
    });

    test('Exists consumes nothing', () {
      expect(bind('findByOrdersExists', const []).getPositional(), isEmpty);
    });

    test('NotExists consumes nothing', () {
      expect(bind('findByOrdersNotExists', const []).getPositional(), isEmpty);
    });

    test('a surplus argument is still rejected', () {
      expect(
        () => bind('findByOrdersIsEmpty', const ['extra']),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('Matches', () {
    test('binds the regex verbatim, without LIKE wildcards', () {
      final bound = bind('findByEmailMatches', [r'^ada@.*\.com$']);
      expect(bound.getPositional(), [r'^ada@.*\.com$']);
    });

    test('rejects a non-string regex argument', () {
      expect(
        () => bind('findByEmailMatches', [42]),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('geo operators', () {
    test('Near binds one argument', () {
      expect(bind('findByAgeNear', [10]).getPositional(), [10]);
    });

    test('Within binds one argument', () {
      expect(bind('findByAgeWithin', [5]).getPositional(), [5]);
    });
  });

  group('AllIgnoreCase', () {
    test('does not change the number of bound values', () {
      final bound = bind('findByFirstNameAndLastNameAllIgnoreCase', ['Ada', 'Lovelace']);
      expect(bound.getPositional(), ['Ada', 'Lovelace']);
    });
  });
}
