import 'package:jetleaf_core/lang.dart';
import 'package:test/test.dart';

import 'lang/meta/test_data.dart' show ensureTestAotRegisteredSync, TestComparable, TestProduct;

@JetleafTest()
void main() {
  ensureTestAotRegisteredSync();

  test('scratch assignability', () {
    final generic = Class<TestComparable>();
    final concrete = Class<TestProduct>();
    print('generic=${generic.getQualifiedName()} concrete=${concrete.getQualifiedName()}');
    print('generic.isAssignableFrom(concrete)=${generic.isAssignableFrom(concrete)}');
    print('concrete.isAssignableTo(generic)=${concrete.isAssignableTo(generic)}');
    print('generic.isInstance(concrete)=${generic.isInstance(concrete)}');
  }, timeout: const Timeout(Duration(seconds: 10)));
}
