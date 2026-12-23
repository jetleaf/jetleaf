// test/sqlite_exception_translator_test.dart
//
// Translation of real sqlite3 failures into the Jetleaf Data hierarchy.

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  const translator = SqliteExceptionTranslator();

  late Database database;

  setUp(() {
    database = sqlite3.openInMemory();
  });

  tearDown(() {
    database.dispose();
  });

  test('supports only SqliteException', () {
    expect(translator.supports(SqliteException(1, 'boom')), isTrue);
    expect(translator.supports(StateError('boom')), isFalse);
  });

  test('passes an existing DataAccessException through', () {
    final original = DataAccessException('already translated');
    expect(translator.translate(original), same(original));
  });

  test('maps a missing table to BadSqlGrammarException', () {
    try {
      database.execute('SELECT * FROM missing_table');
      fail('expected a SqliteException');
    } on SqliteException catch (error) {
      final translated = translator.translate(error, sql: 'SELECT * FROM missing_table');

      expect(translated, isA<BadSqlGrammarException>());
      expect(translated.cause, same(error));
      expect(translated.message, contains('SELECT * FROM missing_table'));
    }
  });

  test('maps a unique violation to DuplicateKeyException', () {
    database.execute('CREATE TABLE unique_values (value TEXT UNIQUE)');
    database.execute("INSERT INTO unique_values (value) VALUES ('x')");

    try {
      database.execute("INSERT INTO unique_values (value) VALUES ('x')");
      fail('expected a SqliteException');
    } on SqliteException catch (error) {
      expect(translator.translate(error), isA<DuplicateKeyException>());
    }
  });

  test('falls back to DataAccessException for an unknown error', () {
    final translated = translator.translate(Exception('mystery'));

    expect(translated, isA<DataAccessException>());
    expect(translated.cause, isA<Exception>());
  });
}
