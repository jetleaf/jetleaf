import 'package:jetleaf_data/paging.dart';
import 'package:test/test.dart';

void main() {
  group('SimplePage', () {
    test('map converts content without recursing through convert', () {
      final page = SimplePage<int>([1, 2, 3], PageRequest(0, 2), 3);

      final mapped = page.map((value) => value * 2);

      expect(mapped.getContent(), [2, 4, 6]);
      expect(mapped.getTotalElements(), 3);
      expect(mapped.getPageable(), page.getPageable());
    });

    test('convert materializes and maps the chunk', () {
      final page = SimplePage<int>([1, 2, 3], PageRequest(0, 2), 3);

      expect(page.convert((value) => '$value'), ['1', '2', '3']);
    });

    test('an empty page is empty and has no total pages', () {
      final page = SimplePage<int>([], PageRequest(0, 10), 0);

      expect(page.isEmpty(), isTrue);
      expect(page.getTotalPages(), 0);
    });

    test('total pages rounds up the dataset-wide total', () {
      final page = SimplePage<int>([1, 2, 3], PageRequest(0, 2), 5);

      expect(page.getTotalPages(), 3);
    });

    test('SimpleSlice keeps hasNext without a total count', () {
      final slice = SimpleSlice<int>([1, 2, 3], PageRequest(0, 3), hasNext: true);

      expect(slice.hasNext(), isTrue);
      expect(slice.getNumberOfElements(), 3);
      expect(slice.map((value) => '$value').hasNext(), isTrue);
    });
  });
}