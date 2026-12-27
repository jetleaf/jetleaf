// test/migration/configuration_properties_test.dart
//
// Pure unit coverage for the configuration-properties classes: prefixes,
// documented defaults and the derived helpers. It deliberately does not import
// the generated AOT registry, so it runs without reflective metadata.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/jetleaf_data_sql.dart';
import 'package:test/test.dart';

void main() {
  group('MigrationProperties', () {
    test('exposes the documented prefix and defaults', () {
      final properties = MigrationProperties();

      expect(MigrationProperties.PREFIX, 'jetleaf.data.migration');
      expect(properties.enabled, isTrue);
      expect(properties.mode, MigrationMode.migrate);
      expect(properties.table, MigrationProperties.DEFAULT_TABLE);
      expect(properties.locations, ['db/migration']);
      expect(properties.placeholderPrefix, r'${');
      expect(properties.placeholderSuffix, '}');
      expect(properties.suffixes, ['.sql']);
      expect(properties.placeholders, isEmpty);
      expect(properties.isEnabled(), isTrue);
    });

    test('isEnabled follows enabled and mode', () {
      final properties = MigrationProperties();

      properties.mode = MigrationMode.none;
      expect(properties.isEnabled(), isFalse);

      properties.mode = MigrationMode.validate;
      properties.enabled = false;
      expect(properties.isEnabled(), isFalse);

      properties.enabled = true;
      expect(properties.isEnabled(), isTrue);
    });

    test('isGenerateMode trims and lowercases the legacy ddl-auto value', () {
      final properties = MigrationProperties();

      expect(properties.isGenerateMode(' GENERATE '), isTrue);
      expect(properties.isGenerateMode('migrate'), isFalse);
      expect(properties.isGenerateMode(null), isFalse);
    });

    test('value equality covers every configured field', () {
      final first = MigrationProperties();
      final second = MigrationProperties();

      expect(first, second);
      expect(first.hashCode, second.hashCode);

      second.table = 'other_history';
      expect(first, isNot(second));
    });
  });

  group('SqlInitProperties', () {
    test('exposes the documented prefix and defaults', () {
      final properties = SqlInitProperties();

      expect(SqlInitProperties.PREFIX, 'jetleaf.data.sql.init');
      expect(properties.enabled, isTrue);
      expect(properties.mode, SqlInitMode.always);
      expect(properties.schemaLocations, ['schema.sql']);
      expect(properties.dataLocations, ['data.sql']);
      expect(properties.separator, ';');
      expect(properties.encoding, 'utf-8');
      expect(properties.continueOnError, isFalse);
      expect(properties.platform, isNull);
      expect(properties.embeddedDatabases, ['sqlite', 'h2', 'hsqldb', 'derby']);
    });

    test('shouldRun gates on enabled, mode and the dialect name', () {
      final properties = SqlInitProperties();

      expect(properties.shouldRun('postgresql'), isTrue);

      properties.mode = SqlInitMode.embedded;
      expect(properties.shouldRun('SQLite'), isTrue);
      expect(properties.shouldRun('postgresql'), isFalse);

      properties.mode = SqlInitMode.never;
      expect(properties.shouldRun('sqlite'), isFalse);

      properties.mode = SqlInitMode.always;
      properties.enabled = false;
      expect(properties.shouldRun('sqlite'), isFalse);
    });

    test('SqlInitMode.parse accepts aliases and rejects unknown values', () {
      expect(SqlInitMode.parse('Always'), SqlInitMode.always);
      expect(SqlInitMode.parse(' embedded '), SqlInitMode.embedded);
      expect(SqlInitMode.parse('off'), SqlInitMode.never);
      expect(() => SqlInitMode.parse('sometimes'), throwsA(isA<IllegalArgumentException>()));
    });

    test('value equality covers every configured field', () {
      final first = SqlInitProperties();
      final second = SqlInitProperties();

      expect(first, second);
      expect(first.hashCode, second.hashCode);

      second.continueOnError = true;
      expect(first, isNot(second));
    });
  });
}
