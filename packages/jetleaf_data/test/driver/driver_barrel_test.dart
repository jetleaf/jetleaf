// test/driver/driver_barrel_test.dart

import 'package:jetleaf_data/driver.dart';
import 'package:test/test.dart';

void main() {
  test('driver.dart exposes the client contract and Isolation together', () {
    // A driver author needs both: DatabaseClient to implement, and Isolation
    // to implement setIsolationLevel. One import must be enough.
    expect(DatabaseClient.CLASS, isNotNull);
    expect(Isolation.values, isNotEmpty);
    expect(Isolation.values, contains(Isolation.serializable));
  });
}
