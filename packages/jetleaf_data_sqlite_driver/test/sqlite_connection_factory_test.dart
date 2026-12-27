// test/sqlite_connection_factory_test.dart
//
// Connection lifecycle for the factory and the pool factory, against real
// in-memory and file-backed SQLite databases.

import 'dart:io';

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';
import 'package:test/test.dart';

void main() {
  group('SqliteConnectionFactory', () {
    test('shares one in-memory connection across leases', () async {
      final factory = SqliteConnectionFactory(SqliteConnectionConfig.inMemory());
      expect(factory.sharesSingleConnection(), isTrue);
      expect(factory.getMaxConnections(), 1);

      final first = await factory.getConnection();
      await first.execute('CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)');
      await first.close();

      final second = await factory.getConnection();
      await second.execute("INSERT INTO items (name) VALUES ('shared')");
      final result = await second.query('SELECT name FROM items');
      expect(result.getFirst(), {'name': 'shared'});
      await second.close();

      await factory.close();
    });

    test('rejects checkouts after close', () async {
      final factory = SqliteConnectionFactory(SqliteConnectionConfig.inMemory());
      await factory.close();

      await expectLater(
        factory.getConnection(),
        throwsA(isA<CannotGetDatabaseConnectionException>()),
      );
    });

    test('opens independent handles for a file database', () async {
      final directory = Directory.systemTemp.createTempSync('sqlite_factory_');
      final path = '${directory.path}/app.sqlite';
      final config = SqliteConnectionConfig.file(path, maxConnections: 2);
      final factory = SqliteConnectionFactory(config);

      try {
        expect(factory.sharesSingleConnection(), isFalse);
        expect(factory.getMaxConnections(), 2);

        final first = await factory.getConnection();
        await first.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT)');

        final second = await factory.getConnection();
        await second.execute("INSERT INTO notes (body) VALUES ('from second')");
        await second.close();

        final result = await first.query('SELECT body FROM notes');
        expect(result.getFirst(), {'body': 'from second'});

        await first.close();
      } finally {
        await factory.close();
        directory.deleteSync(recursive: true);
      }
    });
  });

  group('SqliteConnectionPoolFactory', () {
    test('clamps an in-memory pool to one connection', () async {
      final poolFactory = SqliteConnectionPoolFactory(SqliteConnectionConfig.inMemory());
      final pool = poolFactory.create(
        clientFactory: () async => SqliteDatabaseClient.open(SqliteConnectionConfig.inMemory()),
      );

      expect(pool.getMaxConnections(), 1);
      await pool.close();
    });

    test('builds a working file-backed pool', () async {
      final directory = Directory.systemTemp.createTempSync('sqlite_pool_');
      final path = '${directory.path}/pool.sqlite';
      final config = SqliteConnectionConfig.file(path, maxConnections: 2);

      final pool = SqliteConnectionPoolFactory(config).create(
        clientFactory: () async => SqliteDatabaseClient.open(config),
      );

      try {
        final lease = await pool.getConnection();
        await lease.execute('CREATE TABLE logs (id INTEGER PRIMARY KEY, message TEXT)');
        await lease.execute("INSERT INTO logs (message) VALUES ('hello')");
        await lease.close();

        final next = await pool.getConnection();
        final result = await next.query('SELECT message FROM logs');
        expect(result.getFirst(), {'message': 'hello'});
        await next.close();

        expect(pool.getActiveCount(), 0);
        expect(pool.isClosed(), isFalse);
      } finally {
        await pool.close();
        directory.deleteSync(recursive: true);
      }
    });
  });
}
