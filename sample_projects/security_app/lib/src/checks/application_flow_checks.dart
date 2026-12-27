import 'package:jetleaf_security/authentication.dart';

import '../listener/security_audit_listener.dart';
import 'check.dart';

/// Checks container-level wiring that only exists in a running application.
class ApplicationFlowChecks implements CheckGroup {
  final SecurityAuditListener _listener;
  final AuthenticationEventPublisher _eventPublisher;

  ApplicationFlowChecks(this._listener, this._eventPublisher);

  @override
  String obtainName() => 'Application event flow';

  @override
  Future<void> run(CheckRunner runner) async {
    await runner.check('an @EventListener component receives authentication events from the bus', () async {
      final publisher = _eventPublisher;
      if (publisher is! BusAuthenticationEventPublisher) {
        // A custom publisher does not necessarily reach the bus.
        return;
      }
      final before = _listener.signIns.length;
      publisher.publishAuthenticationSuccess(
        UsernamePasswordAuthenticationToken.authenticated(principal: 'alice'),
      );
      await Future<void>.delayed(Duration.zero);
      runner.ensureEquals(_listener.signIns.length, before + 1, 'listener invocations');
      runner.ensure(
        _listener.signIns.last.authentication.obtainName() == 'alice',
        'the delivered event carries the authentication',
      );
    });
  }
}
