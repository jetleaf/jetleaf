import 'dart:io';

import 'package:postgres/postgres.dart' as pg;
import 'package:serverpod/serverpod.dart';
import 'package:serverpod_benchmark/src/bench_endpoints.dart';
import 'package:serverpod_benchmark/src/bench_protocol.dart';
import 'package:serverpod_benchmark/src/routes.dart';

Future<void> main(List<String> args) async {
  final pool = pg.Pool.withEndpoints([
    pg.Endpoint(
      host: Platform.environment['DB_HOST'] ?? 'localhost',
      port: int.tryParse(Platform.environment['DB_PORT'] ?? '') ?? 5432,
      database: Platform.environment['DB_NAME'] ?? 'benchdb',
      username: Platform.environment['DB_USER'] ?? 'bench',
      password: Platform.environment['DB_PASS'] ?? 'benchpassword',
    ),
  ], settings: const pg.PoolSettings(maxConnectionCount: 20));

  final pod = Serverpod(args, BenchProtocol(), BenchEndpoints());
  pod.webServer.addRoute(PingRoute(), '/api/v1/ping');
  pod.webServer.addRoute(ValidateRoute(), '/api/v1/orders/validate');
  pod.webServer.addRoute(UsersRoute(pool), '/api/v1/users/*');
  pod.webServer.addRoute(AuditRoute(pool), '/api/v1/audit');
  await pod.start();
}
