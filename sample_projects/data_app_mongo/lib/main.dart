// sample_projects/data_app_mongo/lib/main.dart

import 'dart:io';

import 'package:jetleaf/jetleaf.dart';

import './data_application.dart';
import './parity/parity_suite.dart';

/// Application entry point.
///
/// `dart run lib/main.dart` boots the container (through the generated
/// runtime bootstrap), runs the parity suite and exits with the suite's code:
/// 0 when every check passed or was explicitly skipped, 1 otherwise.
Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    DataApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
  exitCode = ParitySuite.exitCode;
}
