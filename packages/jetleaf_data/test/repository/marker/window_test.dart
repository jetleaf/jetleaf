import 'package:jetleaf_data/src/repository/marker/window.dart';
import 'package:test/test.dart';

void main() {
  group('Window.from', () {
    test('exposes the content, position and hasNext flag', () {
      final window = Window.from([1, 2, 3], position: 10, hasNext: true);

      expect(window.getContent().toList(), [1, 2, 3]);
      expect(window.getPosition(), 10);
      expect(window.hasNext(), isTrue);
      expect(window.isEmpty(), isFalse);
      expect(window.size(), 3);
    });

    test('defaults to position zero with no next window', () {
      final window = Window.from(['a']);

      expect(window.getPosition(), 0);
      expect(window.hasNext(), isFalse);
    });

    test('an empty window reports isEmpty', () {
      final window = Window<int>.from([]);

      expect(window.isEmpty(), isTrue);
      expect(window.size(), 0);
      expect(window.getContent().isEmpty(), isTrue);
    });

    test('copies the source so later mutations are invisible', () {
      final source = [1, 2];
      final window = Window.from(source);

      source.add(3);

      expect(window.getContent().toList(), [1, 2]);
    });
  });

  group('Window.map', () {
    test('transforms content and preserves position and hasNext', () {
      final window = Window.from([1, 2], position: 5, hasNext: true);

      final mapped = window.map((value) => 'v$value');

      expect(mapped.getContent().toList(), ['v1', 'v2']);
      expect(mapped.getPosition(), 5);
      expect(mapped.hasNext(), isTrue);
    });
  });

  group('iteration', () {
    test('iterator walks the content', () {
      final iterator = Window.from([1, 2]).iterator();
      final values = <int>[];

      while (iterator.moveNext()) {
        values.add(iterator.current);
      }

      expect(values, [1, 2]);
    });

    test('stream replays the content in order', () async {
      final values = await Window.from([1, 2, 3]).stream().toList();

      expect(values, [1, 2, 3]);
    });
  });

  group('value semantics', () {
    test('equal content, position and flag are equal', () {
      final left = Window.from([1, 2], position: 4, hasNext: true);
      final right = Window.from([1, 2], position: 4, hasNext: true);

      expect(left, right);
      expect(left.hashCode, right.hashCode);
    });

    test('a different position or flag is not equal', () {
      final base = Window.from([1, 2], position: 4, hasNext: true);

      expect(base, isNot(Window.from([1, 2], position: 5, hasNext: true)));
      expect(base, isNot(Window.from([1, 2], position: 4, hasNext: false)));
    });
  });
}
