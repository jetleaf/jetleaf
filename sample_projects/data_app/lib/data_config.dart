// sample_projects/data_app/lib/data_config.dart

import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

import 'support/sqlite_database_client.dart';

/// Infrastructure pods for a real SQLite-backed application.
@Configuration()
class DataConfig {
  /// Deterministic path so every configuration and pool instance in the
  /// container opens the same SQLite file.
  static final String databasePath = _resolvePath();

  static String _resolvePath() {
    final directory = Directory('${Directory.current.path}/.jetleaf');
    if (!directory.existsSync()) directory.createSync(recursive: true);
    return '${directory.path}/data_app.sqlite';
  }

  @Pod()
  DatabaseDialect databaseDialect() => const SqliteDialect();

  @Pod()
  ConnectionPool connectionPool() =>
      DefaultConnectionPool(clientFactory: () async => SqliteDatabaseClient.open(databasePath));

  @Pod()
  AuditorAware<String> auditorAware() => const _AppAuditor();
}

final class _AppAuditor implements AuditorAware<String> {
  const _AppAuditor();

  @override
  String? getCurrentAuditor() => 'container';
}