// sample_projects/data_app_mysql/lib/data_config.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/mysql.dart';

import 'support/recording_database_client.dart';

/// Infrastructure pods for the MySQL parity app.
///
/// The "database" is a [RecordingDatabaseClient]: a deterministic in-memory
/// recorder, not a live MySQL connection. The dialect, however, is the real
/// [MySqlDialect], so every statement is rendered exactly as it would be for a
/// MySQL server.
@Configuration()
class DataConfig {
  /// The single recorder shared by the pool and by parity checks, so all
  /// leases observe the same tables and statement log.
  static final RecordingDatabaseClient recorder = RecordingDatabaseClient();

  @Pod()
  DatabaseDialect databaseDialect() => const MySqlDialect();

  @Pod()
  RecordingDatabaseClient recordingDatabaseClient() => recorder;

  @Pod()
  ConnectionPool connectionPool() => DefaultConnectionPool(
        clientFactory: () async => recorder,
        configuration: const PoolConfiguration(
          maxConnections: 1,
          validateOnCheckout: false,
        ),
      );

  @Pod()
  AuditorAware<String> auditorAware() => const _AppAuditor();
}

final class _AppAuditor implements AuditorAware<String> {
  const _AppAuditor();

  @override
  String? getCurrentAuditor() => 'container';
}