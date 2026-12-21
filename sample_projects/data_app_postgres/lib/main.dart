// sample_projects/data_app_postgres/lib/main.dart
//
// Runs the PostgreSQL-dialect parity app against a deterministic recording
// DatabaseClient (no PostgreSQL server is contacted), prints a parity summary
// and exits non-zero when any assertion fails.

import 'dart:io';

import 'package:jetleaf/jetleaf.dart';

import './data_application.dart';
import './data_config.dart';
import './support/parity.dart';

Future<void> main(List<String> args) async {
  final report = ParityReport.instance;
  try {
    final context = await JetleafApplication.run(
      PgDataApplication,
      [...args, '--jetleaf.application.type=none'],
    );
    await context?.close();
  } catch (error) {
    report.fail('application', 'bootstrap', error);
  }

  stdout.write(report.summary());
  await stdout.flush();
  if (Platform.environment['PG_PARITY_DEBUG'] == '1') {
    final file = File('.jetleaf/recorded.sql')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(DataConfig.recorder.dump());
    stdout.writeln('SQL trace written to ${file.path}');
  }
  exitCode = report.failed || report.checks.isEmpty ? 1 : 0;
}
