import 'package:jetleaf_data/src/repository/marker/streamable.dart';
import 'package:test/test.dart';

void main() {
  group('Streamable.of', () {
    test('copies the source so later mutations are invisible', () {
      final source = [1, 2, 3];
      final streamable = Streamable.of(source);

      source.add(4);
      source[0] = 99;

      expect(streamable.toList(), [1, 2, 3]);
    });

    test('accepts any iterable', () {
      final streamable = Streamable.of({1, 2, 3}.where((value) => value.isOdd));

      expect(streamable.toList(), [1, 3]);
    });
  });

  group('Streamable.empty', () {
    test('has no elements', () {
      final empty = Streamable<int>.empty();

      expect(empty.length(), 0);
      expect(empty.isEmpty(), isTrue);
      expect(empty.isNotEmpty(), isFalse);
      expect(empty.toList(), isEmpty);
    });
  });

  group('transformations', () {
    test('map transforms every element', () {
      final mapped = Streamable.of([1, 2, 3]).map((value) => value * 2);

      expect(mapped.toList(), [2, 4, 6]);
    });

    test('filter keeps matching elements', () {
      final filtered = Streamable.of([1, 2, 3, 4]).filter((value) => value.isEven);

      expect(filtered.toList(), [2, 4]);
    });

    test('flatMap flattens the iterables produced for each element', () {
      final digits = Streamable.of([12, 34]).flatMap((value) => value.toString().split(''));

      expect(digits.toList(), ['1', '2', '3', '4']);
    });

    test('transformations do not modify the original instance', () {
      final original = Streamable.of([1, 2, 3]);

      original.map((value) => value + 1);
      original.filter((value) => value > 1);

      expect(original.toList(), [1, 2, 3]);
    });

    test('chained transformations compose in order', () {
      final result = Streamable.of([1, 2, 3, 4])
          .filter((value) => value.isEven)
          .map((value) => value * 10);

      expect(result.toList(), [20, 40]);
    });
  });

  group('materialization', () {
    test('toList is unmodifiable', () {
      final list = Streamable.of([1, 2]).toList();

      expect(() => list.add(3), throwsUnsupportedError);
    });

    test('toSet removes duplicates and is unmodifiable', () {
      final set = Streamable.of([1, 2, 2, 3]).toSet();

      expect(set, {1, 2, 3});
      expect(() => set.add(4), throwsUnsupportedError);
    });

    test('stream replays the elements in order', () async {
      final values = await Streamable.of([1, 2, 3]).stream().toList();

      expect(values, [1, 2, 3]);
    });

    test('iterator walks the elements', () {
      final iterator = Streamable.of(['a', 'b']).iterator();
      final values = <String>[];

      while (iterator.moveNext()) {
        values.add(iterator.current);
      }

      expect(values, ['a', 'b']);
    });
  });

  group('element access', () {
    test('length, isEmpty and isNotEmpty describe the content', () {
      final streamable = Streamable.of([1, 2]);

      expect(streamable.length(), 2);
      expect(streamable.isEmpty(), isFalse);
      expect(streamable.isNotEmpty(), isTrue);
    });

    test('get returns the element at an index', () {
      expect(Streamable.of(['a', 'b', 'c']).get(1), 'b');
    });

    test('get rejects an out-of-range index', () {
      expect(() => Streamable.of([1]).get(1), throwsRangeError);
    });

    test('first returns index zero', () {
      expect(Streamable.of([7, 8]).first(), 7);
    });

    test('first rejects an empty instance', () {
      expect(() => Streamable<int>.empty().first(), throwsStateError);
    });

    test('single returns the only element', () {
      expect(Streamable.of([42]).single(), 42);
    });

    test('single rejects empty and multi-element instances', () {
      expect(() => Streamable<int>.empty().single(), throwsStateError);
      expect(() => Streamable.of([1, 2]).single(), throwsStateError);
    });
  });

  group('concatenation', () {
    test('and appends the other elements', () {
      final combined = Streamable.of([1, 2]).and(Streamable.of([3, 4]));

      expect(combined.toList(), [1, 2, 3, 4]);
    });

    test('and keeps both operands unchanged', () {
      final first = Streamable.of([1]);
      final second = Streamable.of([2]);

      first.and(second);

      expect(first.toList(), [1]);
      expect(second.toList(), [2]);
    });

    test('concat is the static form of and', () {
      final combined = Streamable.concat(Streamable.of(['a']), Streamable.of(['b']));

      expect(combined.toList(), ['a', 'b']);
    });
  });

  group('value semantics', () {
    test('equal content in the same order is equal', () {
      final left = Streamable.of([1, 2, 3]);
      final right = Streamable.of([1, 2, 3]);

      expect(left, right);
      expect(left.hashCode, right.hashCode);
    });

    test('different order or content is not equal', () {
      expect(Streamable.of([1, 2]), isNot(Streamable.of([2, 1])));
      expect(Streamable.of([1, 2]), isNot(Streamable.of([1, 3])));
    });
  });
}
