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
  });
}
