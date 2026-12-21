import 'package:jetleaf_data/src/repository/marker/persistable.dart';
import 'package:test/test.dart';

/// Test entity with a manually assigned identifier.
final class Book implements Persistable<String> {
  String? id;

  bool _new = true;

  Book([this.id]);

  @override
  String? getId() => id;

  @override
  bool isNew() => _new;

  void markPersisted() => _new = false;
}

void main() {
  group('Persistable', () {
    test('reports a new entity even when the id is already assigned', () {
      final book = Book('isbn-1');

      expect(book.getId(), 'isbn-1');
      expect(book.isNew(), isTrue);
    });

    test('returns a null id before assignment', () {
      final book = Book();

      expect(book.getId(), isNull);
      expect(book.isNew(), isTrue);
    });

    test('is no longer new after being marked persisted', () {
      final book = Book('isbn-1')..markPersisted();

      expect(book.isNew(), isFalse);
    });

    test('exposes a class descriptor', () {
      expect(Persistable.CLASS, isNotNull);
    });
  });
}
