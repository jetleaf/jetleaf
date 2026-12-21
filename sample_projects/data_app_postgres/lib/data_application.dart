// sample_projects/data_app_postgres/lib/data_application.dart

import 'package:jetleaf/jetleaf.dart';

import 'services/parity_service.dart';

/// The parity application: a command-line runner that exercises the
/// PostgreSQL-dialect jetleaf_data surface through the real container.
@JetleafApplicationStarter()
class PgDataApplication implements CommandLineRunner {
  final ParityService _parity;

  PgDataApplication(this._parity);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async => _parity.runAll();
}
