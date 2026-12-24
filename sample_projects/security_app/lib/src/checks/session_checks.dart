import 'package:jetleaf_security/authentication.dart';

import 'check.dart';

/// Checks the session registry used for concurrency control.
class SessionChecks implements CheckGroup {
  @override
  String obtainName() => 'Session registry';

  @override
  Future<void> run(CheckRunner runner) async {
    await runner.check('SessionInformation expires irreversibly and ignores lastRequest in equality', () {
      final information = SessionInformation('s1', 'alice');
      runner.ensure(!information.isExpired(), 'starts live');
      final before = information.lastRequest;
      information.touch();
      runner.ensure(!information.lastRequest.isBefore(before), 'touch moves the timestamp forward');
      information.expire();
      runner.ensure(information.isExpired(), 'expire is final');
      runner.ensure(
        SessionInformation('s1', 'alice') == SessionInformation('s1', 'alice'),
        'equality ignores the mutable timestamp',
      );
      runner.ensure(information != SessionInformation('s1', 'alice'), 'the expiry flag is part of equality');
    });

    await runner.check('SessionRegistry registers and enumerates sessions', () {
      final registry = InMemorySessionRegistry();
      registry.registerNewSession('s1', 'alice');
      registry.registerNewSession('s2', 'alice');
      registry.registerNewSession('s3', 'bob');
      runner.ensure(registry.obtainAllSessions('alice').length == 2, 'two sessions for alice');
      runner.ensure(registry.obtainAllSessions('bob').length == 1, 'one session for bob');
      runner.ensure(registry.obtainSessionInformation('s1') != null, 'lookup by id');
      runner.ensure(registry.obtainSessionInformation('missing') == null, 'unknown id is null');
    });

    await runner.check('SessionRegistry replaces a re-registered id', () {
      final registry = InMemorySessionRegistry();
      registry.registerNewSession('s1', 'alice');
      registry.registerNewSession('s1', 'bob');
      runner.ensure(registry.obtainAllSessions('alice').isEmpty, 'old owner no longer owns it');
      runner.ensure(registry.obtainAllSessions('bob').length == 1, 'new owner owns it');
    });

    await runner.check('SessionRegistry expires and prunes sessions', () {
      final registry = InMemorySessionRegistry();
      final first = registry.registerNewSession('s1', 'alice');
      registry.registerNewSession('s2', 'alice');
      first.expire();
      runner.ensure(registry.obtainSessionInformation('s1') == null, 'expired session is reported absent');
      final second = registry.registerNewSession('s3', 'alice');
      second.expire();
      runner.ensure(registry.pruneExpired() == 1, 'prune removes the expired record');
    });

    await runner.check('SessionRegistry can include expired sessions on request', () {
      final registry = InMemorySessionRegistry();
      registry.registerNewSession('s1', 'alice').expire();
      runner.ensure(
        registry.obtainAllSessions('alice', includeExpired: true).length == 1,
        'visible when requested',
      );
      runner.ensure(registry.obtainAllSessions('alice').isEmpty, 'hidden by default');
    });

    await runner.check('SessionRegistry enforces maxSessions by evicting the oldest', () {
      final registry = InMemorySessionRegistry(maxSessions: 2);
      registry.registerNewSession('s1', 'alice');
      registry.registerNewSession('s2', 'alice');
      registry.registerNewSession('s3', 'alice');
      runner.ensure(registry.obtainMaxSessions() == 2, 'limit exposed');
      runner.ensure(registry.obtainSessionInformation('s1') == null, 'oldest evicted');
      runner.ensure(registry.obtainAllSessions('alice').length == 2, 'limit respected');
    });

    await runner.check('SessionRegistry factory creates the in-memory default', () {
      final registry = SessionRegistry(maxSessions: 5);
      runner.ensure(registry is InMemorySessionRegistry, 'factory returns the default');
      runner.ensure(registry.obtainMaxSessions() == 5, 'limit forwarded');
      registry.registerNewSession('s1', 'alice');
      registry.removeSessionInformation('s1');
      runner.ensure(registry.obtainSessionInformation('s1') == null, 'remove stops tracking');
    });
  }
}
