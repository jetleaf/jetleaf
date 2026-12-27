import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web/context.dart';
import 'package:jetleaf_web_security/annotation.dart';

import './_jetleaf/main.dart';
import './src/runner/portal_verification_runner.dart';
import './src/support/fake_servers.dart';

/// Entry application of the secure document portal sample.
@EnableWebSecurity()
@EnableMethodSecurity(
  prePostEnabled: true,
  securedEnabled: true,
  jsr250Enabled: true,
  filterEnabled: true,
  authorizeReturnObjectEnabled: true,
)
@JetleafApplicationStarter()
class WebSecurityApp {}

/// Boots the portal, verifies it over real HTTP and exits non-zero on failure.
Future<void> runWebSecurityApp(List<String> args) async {
  final fakeServer = PortalFakeSecurityServer();
  await fakeServer.start();

  // pick a stable app port for both boots
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final appPort = socket.port;
  await socket.close();
  FakeServerHolder.appPort = appPort;

  final defaultPassed = await _runOnce(['--server.port=$appPort', '--jetleaf.profiles.active=default', ...args], fakeServer: false);
  final customPassed = await _runOnce(['--server.port=$appPort', '--jetleaf.profiles.active=custom', ...args], fakeServer: false);

  await fakeServer.stop();
  final passed = defaultPassed && customPassed;
  stdout.writeln('OVERALL RESULT: ${passed ? 'PASS' : 'FAIL'}');
  exit(passed ? 0 : 1);
}

Future<bool> _runOnce(List<String> args, {bool fakeServer = false}) async {
  final app = JetleafApplication(WebSecurityApp)
    ..setApplicationType(ApplicationType.WEB)
    ..setBannerMode(BannerMode.OFF)
    ..setAotRegistrar(registerGeneratedArtifacts);

  final context = await app.create(args, null);
  if (context == null) {
    stderr.writeln('Failed to start the application context');
    return false;
  }

  final server = (context as ServerWebApplicationContext).getWebServer();
  final base = server.getUri();
  if (base == null) {
    stderr.writeln('The web server did not expose a URI');
    await JetleafApplication.exit(context, []);
    return false;
  }

  stdout.writeln('Secure document portal listening on $base (args: $args)');
  final runner = await context.getPod<PortalVerificationRunner>(PortalVerificationRunner.NAME);
  final passed = await runner.run(base);
  stdout.write(runner.obtainReport().render());

  await JetleafApplication.exit(context, []);
  return passed;
}
