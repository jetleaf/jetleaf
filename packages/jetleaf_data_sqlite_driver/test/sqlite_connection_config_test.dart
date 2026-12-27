// test/sqlite_connection_config_test.dart
//
// Value semantics and validation for SqliteConnectionConfig. No database is
// opened here.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';
import 'package:test/test.dart';

void main() {
  group('SqliteConnectionConfig', () {
    test('defaults to a reusable in-memory database', () {
      final config = SqliteConnectionConfig();

      expect(config.getPath(), SqliteConnectionConfig.inMemoryPath);
      expect(config.isInMemory(), isTrue);
      expect(config.isReadOnly(), isFalse);
      expect(config.isForeignKeysEnabled(), isTrue);
      expect(config.getBusyTimeout(), const Duration(seconds: 5));
      expect(config.getMaxConnections(), 4);
      expect(config.getMinIdle(), 0);
      expect(config.shouldReuseInMemoryConnection(), isTrue);
    });

    test('file factory keeps the path and options', () {
      final config = SqliteConnectionConfig.file(
        '/tmp/app.sqlite',
        readOnly: true,
        foreignKeys: false,
        busyTimeout: const Duration(seconds: 2),
        maxConnections: 8,
        minIdle: 2,
      );

      expect(config.getPath(), '/tmp/app.sqlite');
      expect(config.isInMemory(), isFalse);
      expect(config.isReadOnly(), isTrue);
      expect(config.isForeignKeysEnabled(), isFalse);
      expect(config.getBusyTimeout(), const Duration(seconds: 2));
      expect(config.getMaxConnections(), 8);
      expect(config.getMinIdle(), 2);
    });

    test('in-memory factory defaults to a single shared connection', () {
      final config = SqliteConnectionConfig.inMemory();

      expect(config.isInMemory(), isTrue);
      expect(config.getMaxConnections(), 1);
    });

    test('compares by value', () {
      final a = SqliteConnectionConfig.file('/tmp/a.sqlite', maxConnections: 2);
      final b = SqliteConnectionConfig.file('/tmp/a.sqlite', maxConnections: 2);
      final c = SqliteConnectionConfig.file('/tmp/b.sqlite', maxConnections: 2);

      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(c)));
    });

    test('copyWith replaces only the named fields', () {
      final base = SqliteConnectionConfig.file('/tmp/a.sqlite', maxConnections: 3);
      final copy = base.copyWith(path: '/tmp/b.sqlite', minIdle: 1);

      expect(copy.getPath(), '/tmp/b.sqlite');
      expect(copy.getMinIdle(), 1);
      expect(copy.getMaxConnections(), 3);
      expect(base.getPath(), '/tmp/a.sqlite');
    });

    test('rejects an empty path', () {
      expect(
        () => SqliteConnectionConfig(path: '   '),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects a negative busy timeout', () {
      expect(
        () => SqliteConnectionConfig(busyTimeout: const Duration(milliseconds: -1)),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects a non-positive pool size', () {
      expect(
        () => SqliteConnectionConfig(maxConnections: 0),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects min idle above max connections', () {
      expect(
        () => SqliteConnectionConfig(maxConnections: 2, minIdle: 3),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
