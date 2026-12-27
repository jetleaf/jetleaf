// ignore_for_file: avoid_print

import 'package:jetleaf/jetleaf.dart';

/// Entry point of the non-web security example.
///
/// The application class is the only object built by hand: the container reads
/// its annotations, discovers the configuration and the runner, and invokes
/// the runner after startup.
Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(const SecurityExampleApplication(), args);

  if (context != null) {
    print('Security example finished: ${context.getDisplayName()}');
    await context.close();
  }
}

/// Starter type for the example.
///
/// `@JetleafApplicationStarter` marks the type the container boots from, and
/// `@Configuration` makes it a source of Pod definitions. Everything else the
/// example needs is discovered from `lib/`.
@Configuration()
@JetleafApplicationStarter()
final class SecurityExampleApplication {
  /// Creates the starter.
  const SecurityExampleApplication();
}
