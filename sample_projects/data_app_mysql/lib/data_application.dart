// sample_projects/data_app_mysql/lib/data_application.dart

import 'dart:io';

import 'package:jetleaf/jetleaf.dart';

import './parity/parity_service.dart';

/// A normal Jetleaf application: one starter class with its dependencies
/// injected by the container.
@JetleafApplicationStarter()
class DataApplication implements CommandLineRunner {
  final ParityService _parity;

  DataApplication(this._parity);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    exitCode = await _parity.run();
  }
}
