// sample_projects/data_app_mongo/lib/data_application.dart

import 'package:jetleaf/jetleaf.dart';

import 'parity/parity_suite.dart';

/// The application starter: the container injects the parity suite, which
/// exercises the full jetleaf_data surface against the MongoDB document
/// dialect and prints a parity summary.
@JetleafApplicationStarter()
class DataApplication implements CommandLineRunner {
  final ParitySuite _suite;

  DataApplication(this._suite);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) => _suite.run();
}
