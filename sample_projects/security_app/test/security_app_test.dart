import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:security_app/_jetleaf/main.dart';
import 'package:security_app/security_app.dart';
import 'package:security_app/src/config/custom_security_components.dart';
import 'package:security_app/src/config/wiring_probe.dart';
import 'package:security_app/src/coverage/coverage_manifest.dart';
import 'package:security_app/src/domain/document.dart';
import 'package:security_app/src/runner/security_verification_runner.dart';
import 'package:security_app/src/service/document_service.dart';
import 'package:test/test.dart';

void main() {
  group('SecurityApp', () {
    late ConfigurableApplicationContext context;

    tearDown(() async {
      await JetleafApplication.exit(context, []);
    });

    test('the default boot runs every check and the document flows behave', () async {
      context = await _boot();
      final runner = await context.getPod<SecurityVerificationRunner>('securityVerificationRunner');
      final documents = await context.getPod<DocumentService>('documentService');
      final probe = await context.getPod<WiringProbe>('wiringProbe');

      final passed = await runner.runChecks();
      final failures = runner
          .obtainResults()
          .where((result) => !result.passed)
          .map((result) => result.toString())
          .join('\n');
      expect(runner.obtainFailedCount(), 0, reason: 'failed checks:\n$failures');
      expect(passed, isTrue);

      // Behavior, not just the runner's verdict.
      expect(probe.obtainMode(), 'default');
      expect(probe.obtainComponents()['PasswordEncoder'], isA<DelegatingPasswordEncoder>());
      expect(COVERAGE.every((entry) => entry.status == 'covered' || entry.status == 'not-applicable'), isTrue);

      final alice = UsernamePasswordAuthenticationToken.authenticated(
        principal: SecurityUser.withRoles(username: 'alice', roles: ['USER', 'EDITOR']),
        authorities: {const SimpleGrantedAuthority('ROLE_USER'), const SimpleGrantedAuthority('ROLE_EDITOR')},
      );
      late Document document;
      await _as(alice, () async {
        document = await documents.createDocument('contract');
      });
      expect(document.owner, 'alice');

      await _as(alice, () async {
        expect((await documents.readDocument(document.id, 'alice')).title, 'contract');
        expect((await documents.loadOwned(document.id)).id, document.id);
      });

      await expectLater(
        _as(alice, () => documents.archive(document.id)),
        throwsA(isA<AccessDeniedException>()),
      );
    });

    test('the custom boot injects the user implementations', () async {
      context = await _boot(['--jetleaf.profiles.active=custom']);
      final runner = await context.getPod<SecurityVerificationRunner>('securityVerificationRunner');
      final probe = await context.getPod<WiringProbe>('wiringProbe');

      final passed = await runner.runConfigurabilityChecks();
      final failures = runner
          .obtainResults()
          .where((result) => !result.passed)
          .map((result) => result.toString())
          .join('\n');
      expect(runner.obtainFailedCount(), 0, reason: 'failed checks:\n$failures');
      expect(passed, isTrue);

      expect(probe.obtainMode(), 'custom');
      expect(probe.obtainComponents()['PasswordEncoder'], isA<CustomPasswordEncoder>());
      expect(probe.obtainProviderManager().providers.any((p) => p is CustomAuthenticationProvider), isTrue);
    });
  });
}

Future<ConfigurableApplicationContext> _boot([List<String> args = const []]) async {
  final app = JetleafApplication(SecurityApp);
  app.setApplicationType(ApplicationType.NONE);
  app.setAotRegistrar(registerGeneratedArtifacts);
  final context = await app.create(args, null);
  if (context == null) throw IllegalStateException('context did not start');
  return context;
}

Future<T> _as<T>(Authentication authentication, Future<T> Function() body) {
  return SecurityContextHolder.runWithContext(() {
    SecurityContextHolder.updateContext(SecurityContext(authentication));
    return body();
  });
}
