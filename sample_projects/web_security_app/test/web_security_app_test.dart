import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/context.dart';
import 'package:test/test.dart';
import 'package:web_security_app/_jetleaf/test.dart';
import 'package:web_security_app/src/runner/portal_verification_runner.dart';
import 'package:web_security_app/src/support/fake_servers.dart';
import 'package:web_security_app/web_security_app.dart';

void main() {
  group('WebSecurityApp', () {
    late ConfigurableApplicationContext context;
    late Uri base;
    late PortalFakeSecurityServer fakeServer;
    late int appPort;

    setUpAll(() async {
      fakeServer = PortalFakeSecurityServer();
      await fakeServer.start();
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      appPort = socket.port;
      await socket.close();
      FakeServerHolder.appPort = appPort;

      final app = JetleafApplication(WebSecurityApp)
        ..setBannerMode(BannerMode.OFF)
        ..setApplicationType(ApplicationType.WEB)
        ..setAotRegistrar(registerTestGeneratedArtifacts);

      context = (await app.create(['--server.host=127.0.0.1', '--server.port=$appPort', '--jetleaf.profiles.active=default']))!;
      base = (context as ServerWebApplicationContext).getWebServer().getUri()!;
    });

    tearDownAll(() async {
      await context.close();
      await fakeServer.stop();
    });

    test('every portal security check passes over real HTTP (default mode)', () async {
      final runner = await context.getPod<PortalVerificationRunner>(PortalVerificationRunner.NAME);
      final passed = await runner.run(base);

      final failures = runner
          .obtainReport()
          .obtainResults()
          .where((result) => !result.passed)
          .map((result) => result.toString())
          .join('\n');

      expect(runner.obtainFailedCount(), 0, reason: 'failed checks:\n$failures');
      expect(passed, isTrue);
      expect(runner.obtainReport().obtainResults(), isNotEmpty);
    });
  });
}
