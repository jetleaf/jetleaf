// test/dialect/sqlite_type_mapper_test.dart
//
// SQLite type-mapping tests. The column descriptors are built by hand so the
// mapper is exercised without any entity or runtime registry.

import 'package:jetleaf_data/mapping.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

void main() {
  group('SqliteTypeMapper', () {
    test('a @DataVersion column maps to INTEGER, not BIGINT', () {
      const version = ColumnMetadata(
        name: 'version',
        property: 'version',
        fieldType: int,
        isVersion: true,
      );

      expect(SqliteTypeMapper().getColumnType(version), 'INTEGER');
      expect(SqliteTypeMapper().getVersionColumnType(), 'INTEGER');
    });

    test('the version flag wins over the declared field type', () {
      const version = ColumnMetadata(
        name: 'version',
        property: 'version',
        fieldType: DateTime,
        isVersion: true,
      );

      expect(SqliteTypeMapper().getColumnType(version), 'INTEGER');
    });

    test('a plain int column stays INTEGER', () {
      const age = ColumnMetadata(name: 'age', property: 'age', fieldType: int);

      expect(SqliteTypeMapper().getColumnType(age), 'INTEGER');
    });
  });
}
