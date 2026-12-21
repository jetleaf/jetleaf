// sample_projects/data_app_custom_driver/lib/data_config.dart

import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import 'domain/entities.dart';
import 'support/parity_report.dart';
import 'support/workshop_database_client.dart';
import 'support/workshop_sql_dialect.dart';

/// Infrastructure pods for the workshop driver application.
@Configuration()
class DataConfig {
  /// A deterministic file the whole container shares. The pool opens several
  /// connections, and SQLite only shares data between connections through a
  /// file (or a shared-cache URI), so an in-memory database would not do here.
  static final String databasePath = _resolvePath();

  static String _resolvePath() {
    final directory = Directory('${Directory.current.path}/.jetleaf');
    if (!directory.existsSync()) directory.createSync(recursive: true);
    return '${directory.path}/workshop.sqlite';
  }

  /// The application-defined dialect. It is what the repositories render with.
  ///
  /// [DataConfigurer] is taken as a parameter on purpose: the repository
  /// context resolves configurers with `allowEagerInit: false`, so a configurer
  /// that nothing depends on would never be instantiated and its hooks would
  /// silently never run. Depending on it from an early infrastructure pod makes
  /// sure it exists before the hooks are collected.
  @Pod()
  DatabaseDialect databaseDialect(DataConfigurer configurer) => const WorkshopSqlDialect();

  /// A pool of the application-defined clients.
  @Pod()
  ConnectionPool connectionPool() => DefaultConnectionPool(
        clientFactory: () async => WorkshopDatabaseClient.attach(databasePath),
        configuration: const PoolConfiguration(maxConnections: 4, minIdle: 1),
      );

  /// The raw, unpooled client. It is also what the migration subsystem picks
  /// up, and the parity suite uses it for direct driver inspections.
  @Pod()
  DatabaseClient databaseClient() => WorkshopDatabaseClient.attach(databasePath);

  @Pod()
  AuditorAware<String> auditorAware() => const _AppAuditor();

  @Pod()
  ParityReport parityReport() => ParityReport();

  /// Registers the app-defined dialect in the shared registry and installs the
  /// app-defined type converter.
  @Pod()
  DataConfigurer dataConfigurer() => const _WorkshopDataConfigurer();
}

final class _WorkshopDataConfigurer extends DataConfigurer {
  const _WorkshopDataConfigurer();

  @override
  void configureDialects(ConfigurableDialectRegistry registry) {
    registry.registerDialect(const WorkshopSqlDialect(), aliases: ['workshop-sql', 'ws']);
  }

  @override
  void configureTypeConverters(TypeConverterRegistry registry) {
    registry.register(const MoneyConverter());
  }
}

final class _AppAuditor implements AuditorAware<String> {
  const _AppAuditor();

  @override
  String? getCurrentAuditor() => 'workshop-user';
}
