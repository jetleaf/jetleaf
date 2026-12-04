import 'dart:io';
import 'package:postgres/postgres.dart';

Pool? _pool;

Future<Pool> db() async {
  _pool ??= Pool.withEndpoints([
    Endpoint(
      host: Platform.environment['DB_HOST'] ?? 'localhost',
      port: int.tryParse(Platform.environment['DB_PORT'] ?? '') ?? 5432,
      database: Platform.environment['DB_NAME'] ?? 'benchdb',
      username: Platform.environment['DB_USER'] ?? 'bench',
      password: Platform.environment['DB_PASS'] ?? 'benchpassword',
    ),
  ], settings: const PoolSettings(maxConnectionCount: 20));
  return _pool!;
}
