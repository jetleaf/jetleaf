// sample_projects/data_app_custom_driver/lib/main.dart

import 'dart:io';

import 'package:jetleaf/jetleaf.dart';

import 'data_application.dart';
import 'data_config.dart';
import 'support/parity_report.dart';

/// Boots the application and turns collected parity failures into an exit code.
Future<void> main(List<String> args) async {
  // A fresh database for every run: the parity suite asserts on exact counts.
  final database = File(DataConfig.databasePath);
  if (database.existsSync()) database.deleteSync();

  final context = await JetleafApplication.run(
    DataApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();

  if (ParityReport.last?.hasFailures ?? false) {
    exitCode = 1;
  }
}
