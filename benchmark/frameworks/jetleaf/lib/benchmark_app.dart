import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:postgres/postgres.dart';

/// Application starter for the Jetleaf benchmark implementation.
///
/// The only infrastructure pod is the PostgreSQL pool. Controllers and
/// services are discovered from their stereotypes by the AOT registry.
@Configuration()
@JetleafApplicationStarter()
class BenchmarkApplication {
  const BenchmarkApplication();

  /// A bounded pool of exactly twenty PostgreSQL connections.
  ///
  /// The declared type is the `Pool` interface from the `postgres` package.
  /// The AOT generator emits a synthetic `Class` for this external type, which
  /// the pod factory now accepts without attempting a bogus conversion.
  @Pod()
  Pool<void> connectionPool() => Pool.withEndpoints(
        [
          Endpoint(
            host: Platform.environment['DB_HOST'] ?? 'localhost',
            port: int.tryParse(Platform.environment['DB_PORT'] ?? '') ?? 5432,
            database: Platform.environment['DB_NAME'] ?? 'benchdb',
            username: Platform.environment['DB_USER'] ?? 'bench',
            password: Platform.environment['DB_PASS'] ?? 'benchpassword',
          ),
        ],
        settings: const PoolSettings(maxConnectionCount: 20),
      );
}
