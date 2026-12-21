// sample_projects/data_app_custom_driver/lib/data_application.dart

import 'package:jetleaf/jetleaf.dart';

import 'services/parity_service.dart';
import 'support/parity_report.dart';

/// One starter class; the container injects the parity service.
@JetleafApplicationStarter()
class DataApplication implements CommandLineRunner {
  final ParityService _parity;
  final ParityReport _report;

  DataApplication(this._parity, this._report);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    try {
      await _parity.run();
    } on Object catch (error) {
      _report.expect(false, 'parity suite crashed', actual: error);
    } finally {
      _report.finish();
    }
  }
}
