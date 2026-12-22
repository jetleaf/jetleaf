// test/core/data_package_names_test.dart

import 'package:test/test.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

void main() {
  test('existing package-name constants keep working', () {
    expect(DataPackageNames.DATA, PackageNames.DATA);
    expect(DataPackageNames.DATA_SQL, 'jetleaf_data_sql');
    expect(DataPackageNames.DATA_MONGO, 'jetleaf_data_mongo');
  });

  test('a package can register its own name', () {
    DataPackageNames.register('TestSqlPackage', 'jetleaf_test_sql_package');

    expect(DataPackageNames.get('testsqlpackage'), 'jetleaf_test_sql_package');
    expect(DataPackageNames.isRegistered('TESTSQLPACKAGE'), isTrue);
    expect(DataPackageNames.require('testsqlpackage'), 'jetleaf_test_sql_package');
    expect(DataPackageNames.getKeys(), contains('testsqlpackage'));
  });

  test('registering an existing key replaces its value', () {
    DataPackageNames.register('replace_me', 'first_name');
    DataPackageNames.register('replace_me', 'second_name');

    expect(DataPackageNames.get('replace_me'), 'second_name');
  });

  test('blank keys and names are rejected', () {
    expect(
      () => DataPackageNames.register('   ', 'jetleaf_x'),
      throwsA(isA<IllegalArgumentException>()),
    );
    expect(
      () => DataPackageNames.register('x', '   '),
      throwsA(isA<IllegalArgumentException>()),
    );
  });

  test('require reports an unknown key with a Jetleaf exception', () {
    expect(
      () => DataPackageNames.require('definitely_not_registered'),
      throwsA(isA<IllegalStateException>()),
    );
  });

  test('getKeys returns a sorted snapshot', () {
    final keys = DataPackageNames.getKeys();
    final sorted = [...keys]..sort();

    expect(keys, sorted);
    keys.add('mutated');
    expect(DataPackageNames.getKeys(), isNot(contains('mutated')));
  });
}
