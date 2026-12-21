// sample_projects/data_app_mysql/lib/main.dart

import 'package:jetleaf/jetleaf.dart';

import './data_application.dart';

/// Entry point for the MySQL parity app.
///
/// `dart run lib/main.dart` boots the container and runs every parity check;
/// the process exits non-zero when a check fails.
Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    DataApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
