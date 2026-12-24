import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

class _RecordingPublisher implements AuthenticationEventPublisher {
  final List<AuthenticationEvent> events = [];

  @override
  void publishAuthenticationSuccess(Authentication authentication) =>
      events.add(AuthenticationSuccessEvent(authentication));

  @override
  void publishAuthenticationFailure(
    Authentication authentication,
    AuthenticationException exception,
  ) =>
      events.add(AuthenticationFailureEvent(authentication, exception));
}

class _ThrowingPublisher implements AuthenticationEventPublisher {
  @override
  void publishAuthenticationSuccess(Authentication authentication) =>
      throw IllegalStateException('publisher failed');

  @override
  void publishAuthenticationFailure(
    Authentication authentication,
    AuthenticationException exception,
  ) =>
      throw IllegalStateException('publisher failed');
}

class _StubProvider implements AuthenticationProvider {
  _StubProvider({this.supported = true, this.result, this.error});

  final bool supported;
  final Authentication? result;
  final AuthenticationException? error;
  int calls = 0;

  @override
  bool supports(Authentication authentication) => supported;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    calls++;
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return result;
  }
}

Authentication _trusted(String name) =>
    UsernamePasswordAuthenticationToken.authenticated(principal: name);

void main() {
  group('ProviderManager', () {
    test('publishes exactly one success event', () async {
      final publisher = _RecordingPublisher();
      final manager = ProviderManager(
        [_StubProvider(result: _trusted('alice'))],
        eventPublisher: publisher,
      );

      final result = await manager.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: 'alice',
          credentials: 'secret',
        ),
      );

      expect(result.obtainName(), 'alice');
      expect(publisher.events, hasLength(1));
      expect(publisher.events.single, isA<AuthenticationSuccessEvent>());
    });

    test('publishes a failure event carrying the exception', () async {
      final publisher = _RecordingPublisher();
      final manager = ProviderManager(
        [_StubProvider(error: BadCredentialsException())],
        eventPublisher: publisher,
      );

      await expectLater(
        manager.authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(
            principal: 'alice',
            credentials: 'secret',
          ),
        ),
        throwsA(isA<AuthenticationException>()),
      );
      expect(publisher.events.single, isA<AuthenticationFailureEvent>());
      expect(
        (publisher.events.single as AuthenticationFailureEvent).exception,
        isA<BadCredentialsException>(),
      );
    });

    test('a failing publisher does not change the outcome', () async {
      final manager = ProviderManager(
        [_StubProvider(result: _trusted('alice'))],
        eventPublisher: _ThrowingPublisher(),
      );

      final result = await manager.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: 'alice',
          credentials: 'secret',
        ),
      );

      expect(result.isAuthenticated(), isTrue);
    });

    test('erases credentials on the returned token', () async {
      final manager = ProviderManager([_StubProvider(result: _trusted('alice'))]);

      final result = await manager.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: 'alice',
          credentials: 'secret',
        ),
      );

      expect(result.obtainCredentials(), isNull);
    });

    test('rejects a provider result that is not authenticated', () async {
      final manager = ProviderManager([
        _StubProvider(
          result: UsernamePasswordAuthenticationToken.unauthenticated(
            principal: 'attacker',
            credentials: 'secret',
          ),
        ),
      ]);

      await expectLater(
        manager.authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(
            principal: 'alice',
            credentials: 'secret',
          ),
        ),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('account status failure is rethrown and not masked', () async {
      final later = _StubProvider(result: _trusted('alice'));
      final manager = ProviderManager([
        _StubProvider(error: LockedException()),
        later,
      ]);

      await expectLater(
        manager.authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(
            principal: 'alice',
            credentials: 'secret',
          ),
        ),
        throwsA(isA<LockedException>()),
      );
      expect(later.calls, 0);
    });

    test('falls back to the parent manager', () async {
      final parent = ProviderManager([_StubProvider(result: _trusted('parent'))]);
      final manager = ProviderManager(
        [_StubProvider(supported: false)],
        parent: parent,
      );

      final result = await manager.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: 'alice',
          credentials: 'secret',
        ),
      );

      expect(result.obtainName(), 'parent');
    });

    test('does not publish a second success event for a parent result', () async {
      final publisher = _RecordingPublisher();
      final parent = ProviderManager(
        [_StubProvider(result: _trusted('parent'))],
        eventPublisher: publisher,
      );
      final manager = ProviderManager(
        [_StubProvider(supported: false)],
        parent: parent,
        eventPublisher: publisher,
      );

      await manager.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: 'alice',
          credentials: 'secret',
        ),
      );

      expect(publisher.events.whereType<AuthenticationSuccessEvent>(), hasLength(1));
    });

    test('parent account status exception is rethrown', () async {
      final parent = ProviderManager([_StubProvider(error: LockedException())]);
      final manager = ProviderManager(
        [_StubProvider(supported: false)],
        parent: parent,
      );

      await expectLater(
        manager.authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(
            principal: 'alice',
            credentials: 'secret',
          ),
        ),
        throwsA(isA<LockedException>()),
      );
    });

    test('erases the attempted token credentials on failure', () async {
      final manager = ProviderManager([_StubProvider(error: BadCredentialsException())]);
      final attempt = UsernamePasswordAuthenticationToken.unauthenticated(
        principal: 'alice',
        credentials: 'secret',
      );

      await expectLater(
        manager.authenticate(attempt),
        throwsA(isA<BadCredentialsException>()),
      );

      expect(attempt.credentials, isNull);
    });

    test('erases the attempted token credentials on success', () async {
      final manager = ProviderManager([_StubProvider(result: _trusted('alice'))]);
      final attempt = UsernamePasswordAuthenticationToken.unauthenticated(
        principal: 'alice',
        credentials: 'secret',
      );

      await manager.authenticate(attempt);

      expect(attempt.credentials, isNull);
    });
  });
}
