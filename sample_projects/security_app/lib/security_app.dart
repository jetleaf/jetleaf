import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';

import './_jetleaf/main.dart';
import './src/coverage/coverage_manifest.dart';
import './src/runner/security_verification_runner.dart';

/// Entry application of the security integration sample.
///
/// The container reads this class's annotations and discovers the configuration,
/// the check runner, the document service and the wiring probes under `lib/`.
///
/// `@EnableMethodSecurity` lives here, on the entry application class:
/// expression checks (`@PreAuthorize`, `@PostAuthorize`, filters and
/// `@AuthorizeReturnObject`) are on by default; authority and role lists
/// (`@Secured`, `@RolesAllowed`) must be enabled explicitly.
@JetleafApplicationStarter()
@EnableMethodSecurity(securedEnabled: true, jsr250Enabled: true)
class SecurityApp {
  static final Log logger = LogFactory.getLog(SecurityApp);
}

/// Boots the application twice (default and `custom` wiring), runs the checks,
/// prints both reports and exits non-zero when any check failed.
Future<void> main(List<String> args) async {
  final defaultPassed = await _runBoot(args, title: 'SECURITY APP EXECUTION REPORT');
  final customPassed = await _runBoot(
    ['--jetleaf.profiles.active=custom'],
    title: 'SECURITY APP WIRING REPORT (custom profile)',
    configurabilityOnly: true,
  );
  exit(defaultPassed && customPassed ? 0 : 1);
}

Future<bool> _runBoot(
  List<String> args, {
  required String title,
  bool configurabilityOnly = false,
}) async {
  SecurityApp.logger.info('Starting SecurityApp (${configurabilityOnly ? 'custom wiring' : 'default wiring'})...');
  final app = JetleafApplication(SecurityApp);
  app.setApplicationType(ApplicationType.NONE);
  app.setAotRegistrar(registerGeneratedArtifacts);

  final context = await app.create(args, null);
  if (context == null) {
    print('Failed to start application context');
    return false;
  }

  final runner = await context.getPod<SecurityVerificationRunner>('securityVerificationRunner');
  final passed = configurabilityOnly ? await runner.runConfigurabilityChecks() : await runner.runChecks();

  print('================ $title ================');
  for (final result in runner.obtainResults()) {
    print(result);
  }
  print('--------------------------------------------------------------');
  print('Passed: ${runner.obtainPassedCount()}  Failed: ${runner.obtainFailedCount()}  Total: ${runner.obtainResults().length}');
  if (!configurabilityOnly) {
    _printCoverage();
  }
  print('==============================================================');

  await JetleafApplication.exit(context, []);
  return passed;
}

/// Prints the public-surface coverage table and its summary.
void _printCoverage() {
  print('---------------- PUBLIC SURFACE COVERAGE ----------------');
  for (final entry in COVERAGE) {
    print('${entry.status.padRight(15)} ${entry.type.padRight(52)} ${entry.reference}');
  }
  final covered = COVERAGE.where((entry) => entry.status == 'covered').length;
  final notApplicable = COVERAGE.where((entry) => entry.status == 'not-applicable').length;
  print('Covered: $covered  Not applicable: $notApplicable  Total: ${COVERAGE.length}');
  print('--------------------------------------------------------');
}
