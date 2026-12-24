// ignore_for_file: avoid_print

import 'package:jetleaf/jetleaf.dart' show ApplicationRunner;
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/env.dart' show ApplicationArguments;
import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/jetleaf_security.dart';

/// Runs the example checks after the container has started.
///
/// Each check exercises one security subsystem and records a line of a parity
/// summary. A failing check throws an [IllegalStateException] so the process
/// exits non-zero instead of printing a misleading success line.
@Service()
final class SecurityDemoRunner implements ApplicationRunner {
  /// Creates the runner from the Pods declared by the configuration.
  SecurityDemoRunner({
    required this.passwordEncoder,
    required this.authenticationManager,
    required this.jwtTokenProvider,
    required this.aclService,
    required this.sessionRegistry,
  });

  /// Encoder used for the password-hashing check.
  final PasswordEncoder passwordEncoder;

  /// Manager used for the authentication check.
  final AuthenticationManager authenticationManager;

  /// JWT service used for the token check.
  final JwtTokenProvider jwtTokenProvider;

  /// ACL source used for the grant/check.
  final AclService aclService;

  /// Registry used for the session check.
  final SessionRegistry sessionRegistry;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(ApplicationArguments args) async {
    final results = <String, bool>{};

    final hash = passwordEncoder.encode('correct horse');
    results['password hash matches'] =
        passwordEncoder.matches('correct horse', hash) && !passwordEncoder.matches('wrong', hash);

    final authentication = await authenticationManager.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: 'alice',
        credentials: 's3cret',
      ),
    );
    results['provider manager authenticates alice'] =
        authentication.isAuthenticated() && authentication.obtainName() == 'alice';

    final accessToken = jwtTokenProvider.generateAccessToken(subject: 'alice', roles: ['USER']);
    final claims = await jwtTokenProvider.verifyToken(accessToken);
    results['jwt round trip'] = claims.obtainSubject() == 'alice';

    const parser = SecurityExpressionParser();
    final expressionContext = SecurityExpressionContext(authentication: authentication);
    results['expression evaluation'] =
        parser.evaluate("hasRole('USER')", expressionContext) &&
        !parser.evaluate("hasRole('ADMIN')", expressionContext);

    final identity = const SimpleObjectIdentity(type: 'report', identifier: 7);
    aclService.createAcl(identity, const PrincipalSid('alice'));
    aclService.insertEntry(
      identity,
      AclEntry.grant(
        sid: const AuthoritySid('ROLE_USER'),
        permission: const BasicPermission('read'),
      ),
    );
    final evaluator = AclPermissionEvaluator(aclService: aclService);
    final other = await authenticationManager.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: 'admin',
        credentials: 'admin-pass',
      ),
    );
    results['acl grant and check'] =
        evaluator.hasPermission(authentication, identity, 'read') &&
        !evaluator.hasPermission(other, identity, 'write');

    sessionRegistry.registerNewSession('session-1', 'alice');
    sessionRegistry.registerNewSession('session-2', 'alice');
    final sessions = sessionRegistry.obtainAllSessions('alice');
    sessionRegistry.removeSessionInformation('session-1');
    results['session registry tracks two then one'] =
        sessions.length == 2 && sessionRegistry.obtainAllSessions('alice').length == 1;

    print('--- security example parity ---');
    results.forEach((name, passed) => print('${passed ? 'PASS' : 'FAIL'}  $name'));

    final failed = results.entries.where((entry) => !entry.value).map((entry) => entry.key).toList();
    if (failed.isNotEmpty) {
      throw IllegalStateException('Security example checks failed: ${failed.join(', ')}');
    }
    print('All ${results.length} security checks passed.');
  }
}
