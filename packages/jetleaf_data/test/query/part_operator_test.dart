// test/query/part_operator_test.dart

import 'package:test/test.dart';
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data/src/exception/mapping_exception.dart';
import 'package:jetleaf_data/src/paging/sort.dart';

import './manual_metadata.dart';

void main() {
  final metadata = manualUserMetadata();

  PartTree parse(String method) => PartTree.parse(method, metadata: metadata);

  group('new operator keywords', () {
    test('IsEmpty parses as a zero-argument emptiness test', () {
      final part = parse('findByOrdersIsEmpty').getParts().single;
      expect(part.getProperty(), 'orders');
      expect(part.getOperator(), PartOperator.isEmpty);
      expect(part.getParameterCount(), 0);
      expect(part.getOperator().isEmptinessTest(), isTrue);
    });

    test('IsNotEmpty wins over IsNot and Is', () {
      final part = parse('findByOrdersIsNotEmpty').getParts().single;
      expect(part.getProperty(), 'orders');
      expect(part.getOperator(), PartOperator.isNotEmpty);
      expect(part.getParameterCount(), 0);
    });

    test('Matches parses as a one-argument regex test', () {
      final part = parse('findByEmailMatches').getParts().single;
      expect(part.getProperty(), 'email');
      expect(part.getOperator(), PartOperator.matches);
      expect(part.getOperator().isRegex(), isTrue);
      expect(part.getParameterCount(), 1);
    });

    test('Exists parses as a zero-argument existence test', () {
      final part = parse('findByOrdersExists').getParts().single;
      expect(part.getProperty(), 'orders');
      expect(part.getOperator(), PartOperator.exists);
      expect(part.getOperator().isExistenceTest(), isTrue);
      expect(part.getParameterCount(), 0);
    });

    test('NotExists wins over Exists', () {
      final part = parse('findByOrdersNotExists').getParts().single;
      expect(part.getProperty(), 'orders');
      expect(part.getOperator(), PartOperator.notExists);
      expect(part.getParameterCount(), 0);
    });

    test('Near parses as a one-argument geo test', () {
      final part = parse('findByAgeNear').getParts().single;
      expect(part.getOperator(), PartOperator.near);
      expect(part.getOperator().isGeo(), isTrue);
      expect(part.getParameterCount(), 1);
    });

    test('Within parses as a one-argument geo test', () {
      final part = parse('findByAgeWithin').getParts().single;
      expect(part.getOperator(), PartOperator.within);
      expect(part.getOperator().isGeo(), isTrue);
      expect(part.getParameterCount(), 1);
    });

    test('new keywords are present in the longest-first table', () {
      final keywords = PartOperator.byDescendingKeywordLength
          .map((entry) => entry.keyword)
          .toSet();
      expect(
        keywords,
        containsAll(['IsEmpty', 'IsNotEmpty', 'Matches', 'Exists', 'NotExists', 'Near', 'Within']),
      );
    });

    test('canonical keywords are exposed', () {
      expect(PartOperator.isEmpty.getKeyword(), 'IsEmpty');
      expect(PartOperator.isNotEmpty.getKeyword(), 'IsNotEmpty');
      expect(PartOperator.matches.getKeyword(), 'Matches');
      expect(PartOperator.exists.getKeyword(), 'Exists');
      expect(PartOperator.notExists.getKeyword(), 'NotExists');
      expect(PartOperator.near.getKeyword(), 'Near');
      expect(PartOperator.within.getKeyword(), 'Within');
    });
  });

  group('AllIgnoreCase', () {
    test('applies ignoreCase to every part', () {
      final parts = parse('findByFirstNameAndLastNameAllIgnoreCase').getParts();
      expect(parts, hasLength(2));
      expect(parts.every((part) => part.isIgnoreCase()), isTrue);
    });

    test('applies to a single part', () {
      final part = parse('findByEmailAllIgnoreCase').getParts().single;
      expect(part.isIgnoreCase(), isTrue);
      expect(part.getOperator(), PartOperator.equals);
    });

    test('applies to like-family operators', () {
      final part = parse('findByFirstNameStartingWithAllIgnoreCase').getParts().single;
      expect(part.isIgnoreCase(), isTrue);
      expect(part.getOperator(), PartOperator.startingWith);
    });

    test('applies to matches', () {
      final part = parse('findByEmailMatchesAllIgnoreCase').getParts().single;
      expect(part.isIgnoreCase(), isTrue);
      expect(part.getOperator(), PartOperator.matches);
    });

    test('is rejected on non-string operators', () {
      expect(
        () => parse('findByAgeGreaterThanAllIgnoreCase'),
        throwsA(isA<QueryDerivationException>()),
      );
    });

    test('without a predicate after By throws', () {
      expect(() => parse('findByAllIgnoreCase'), throwsA(isA<QueryDerivationException>()));
    });

    test('per-part IgnoreCase still works on its own', () {
      final parts = parse('findByFirstNameIgnoreCaseAndAge').getParts();
      expect(parts[0].isIgnoreCase(), isTrue);
      expect(parts[1].isIgnoreCase(), isFalse);
    });

    test('does not leak into the OrderBy clause', () {
      final tree = parse('findByLastNameAllIgnoreCaseOrderByFirstNameDesc');
      expect(tree.getParts().single.isIgnoreCase(), isTrue);
      expect(tree.getSort().getFor('firstName')?.getDirection(), SortDirection.DESC);
    });
  });
}
