// sample_projects/data_app/lib/main.dart

import 'package:jetleaf/jetleaf.dart';

import './data_application.dart';

/// A normal Jetleaf application entry point.
///
/// `dart run lib/main.dart` and `jl run` both boot the same container.
///
/// The application type is passed as a CLI argument
/// (`--jetleaf.application.type=none`) because this is a non-web app in a
/// workspace where `jetleaf_web` is present in the runtime registry.
Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    DataApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
