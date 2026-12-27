// test/driver/pool_and_template_test.dart
//
// Independent coverage for the connection pool and the database template.
// Deliberately avoids the generated AOT registry.

import 'dart:async';

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/repository.dart' as repo;
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

final class _SlowValidClient extends FakeDatabaseClient {
  @override
  Future<bool> isValid([String validationQuery = 'SELECT 1']) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return true;
  }
}

final class _MapRowMapper implements RowMapper<Map<String, Object?>> {
  const _MapRowMapper();

  @override
  Map<String, Object?> mapRow(Map<String, Object?> row) => row;
}

void main() {
  group('DefaultConnectionPool correctness', () {
    test('never exceeds max capacity under concurrent checkouts', () async {
      var opened = 0;
      final pool = DefaultConnectionPool(
        clientFactory: () async {
          opened++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return FakeDatabaseClient();
        },
        configuration: const PoolConfiguration(
          maxConnections: 2,
          connectionTimeout: Duration(milliseconds: 100),
        ),
      );

      final attempts = <Future<void>>[
        for (var i = 0; i < 5; i++)
          pool
              .getConnection()
              .then((connection) => connection.close())
              .catchError((Object _) {}),
      ];
      await Future.wait(attempts);

      expect(opened, lessThanOrEqualTo(2));
      expect(pool.getActiveCount(), 0);
      await pool.close();
    });

    test('a timed-out waiter does not steal the released connection', () async {
      final pool = DefaultConnectionPool(
        clientFactory: () async => FakeDatabaseClient(),
        configuration: const PoolConfiguration(
          maxConnections: 1,
          connectionTimeout: Duration(milliseconds: 50),
        ),
      );

      final first = await pool.getConnection();
      await expectLater(
        pool.getConnection(),
        throwsA(isA<CannotGetDatabaseConnectionException>()),
      );

      await first.close();

      expect(pool.getActiveCount(), 0);
      expect(pool.getIdleCount(), 1);
      await pool.close();
    });

    test('validate is safe while a connection is leased concurrently', () async {
      final client = _SlowValidClient();
      final pool = DefaultConnectionPool(
        clientFactory: () async => client,
        configuration: const PoolConfiguration(maxConnections: 2),
      );

      final connection = await pool.getConnection();
      await connection.close();

      final validation = pool.validate();
      final leased = await pool.getConnection();
      await validation;

      await leased.close();
      await pool.close();
    });

    test('session state is reset when a lease is returned', () async {
      final client = FakeDatabaseClient();
      final pool = DefaultConnectionPool(clientFactory: () async => client);

      final connection = await pool.getConnection();
      await connection.setReadOnly(true);
      await connection.close();

      expect(client.readOnlyFlag, isFalse);
      await pool.close();
    });

    test('expired idle connections are retired by max lifetime', () async {
      var opened = 0;
      final pool = DefaultConnectionPool(
        clientFactory: () async {
          opened++;
          return FakeDatabaseClient();
        },
        configuration: const PoolConfiguration(maxLifetime: Duration(milliseconds: 20)),
      );

      final first = await pool.getConnection();
      await first.close();
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final second = await pool.getConnection();
      expect(opened, 2);

      await second.close();
      await pool.close();
    });

    test('validate maintains min-idle connections', () async {
      final pool = DefaultConnectionPool(
        clientFactory: () async => FakeDatabaseClient(),
        configuration: const PoolConfiguration(maxConnections: 3, minIdle: 2),
      );

      await pool.validate();
      expect(pool.getIdleCount(), 2);

      await pool.close();
    });

    test('reports leases held past the leak threshold', () async {
      final pool = DefaultConnectionPool(
        clientFactory: () async => FakeDatabaseClient(),
        configuration: const PoolConfiguration(
          leakDetectionThreshold: Duration(milliseconds: 10),
        ),
      );

      final connection = await pool.getConnection();
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(pool.getLeakedConnections(), contains(connection));

      await connection.close();
      await pool.close();
    });

    test('closeGracefully drains returned leases', () async {
      final pool = DefaultConnectionPool(
        clientFactory: () async => FakeDatabaseClient(),
        configuration: const PoolConfiguration(maxConnections: 1),
      );

      final connection = await pool.getConnection();
      Future<void>.delayed(const Duration(milliseconds: 20), connection.close);

      final stopwatch = Stopwatch()..start();
      await pool.closeGracefully(const Duration(seconds: 2));
      stopwatch.stop();

      expect(pool.isClosed(), isTrue);
      expect(stopwatch.elapsedMilliseconds, lessThan(1500));
    });
  });

  group('DatabaseTemplate', () {
    test('maps rows and returns raw lists', () async {
      final client = FakeDatabaseClient(defaultRows: [
        {'id': 1, 'name': 'ada'},
      ]);
      final template = DatabaseTemplate(client);

      final mapped = await template.query(
        'SELECT * FROM users',
        rowMapper: const _MapRowMapper(),
      );
      expect(mapped.single['name'], 'ada');

      expect(await template.queryForList('SELECT * FROM users'), hasLength(1));
    });

    test('queryForObject enforces cardinality', () async {
      final template = DatabaseTemplate(FakeDatabaseClient(defaultRows: []));

      expect(
        () => template.queryForObject('SELECT * FROM users', rowMapper: const _MapRowMapper(), required: true),
        throwsA(isA<EmptyResultDataAccessException>()),
      );

      final many = DatabaseTemplate(FakeDatabaseClient(defaultRows: [
        {'id': 1},
        {'id': 2},
      ]));
      expect(
        () => many.queryForObject('SELECT * FROM users', rowMapper: const _MapRowMapper()),
        throwsA(isA<IncorrectResultSizeDataAccessException>()),
      );
    });

    test('translates driver errors into the data exception model', () async {
      final client = FakeDatabaseClient();
      client.when((sql, _) {
        if (sql.contains('BAD')) throw StateError('syntax error near BAD');
        return null;
      });

      final template = DatabaseTemplate(client);
      await expectLater(
        template.queryForList('BAD'),
        throwsA(isA<BadSqlGrammarException>()),
      );
    });
  });

  group('PoolLeasingDatabaseClient', () {
    test('is exported and returns each lease to the pool', () async {
      var opened = 0;
      final pool = DefaultConnectionPool(
        clientFactory: () async {
          opened++;
          return FakeDatabaseClient(defaultRows: [
            {'id': 1},
          ]);
        },
        configuration: const PoolConfiguration(maxConnections: 2),
      );
      final client = repo.PoolLeasingDatabaseClient(pool);

      final result = await client.query('SELECT * FROM users');

      expect(result.getRows(), hasLength(1));
      expect(opened, 1);
      expect(pool.getActiveCount(), 0);

      await pool.close();
    });

    test('pins one lease for the duration of a transaction', () async {
      var opened = 0;
      final pool = DefaultConnectionPool(
        clientFactory: () async {
          opened++;
          return FakeDatabaseClient();
        },
        configuration: const PoolConfiguration(maxConnections: 2),
      );
      final client = PoolLeasingDatabaseClient(pool);

      await client.beginTransaction();
      await client.query('SELECT 1');
      await client.query('SELECT 2');
      await client.commitTransaction();

      expect(opened, 1);
      expect(pool.getActiveCount(), 0);

      await pool.close();
    });
  });
}