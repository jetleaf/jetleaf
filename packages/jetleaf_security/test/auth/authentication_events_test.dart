import 'package:jetleaf_core/context.dart' show ApplicationEvent, ApplicationEventBus;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

class _RecordingBus extends ApplicationEventBus {
  final List<ApplicationEvent> events = [];

  @override
  Future<void> onEvent(ApplicationEvent event) async {
    events.add(event);
  }
}

class _FailingProvider implements AuthenticationProvider {
  _FailingProvider(this.error);

  final AuthenticationException error;

  @override
  bool supports(Authentication authentication) => true;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async => throw error;
}

Authentication _attempt() =>
    UsernamePasswordAuthenticationToken.unauthenticated(
      principal: 'alice',
      credentials: 'secret',
    );

void main() {
  group('Authentication events', () {
    late _RecordingBus bus;
    late BusAuthenticationEventPublisher publisher;

    setUp(() {
      bus = _RecordingBus();
      publisher = BusAuthenticationEventPublisher(eventBus: bus);
    });

    AuthenticationFailureEvent lastFailure() => bus.events.last as AuthenticationFailureEvent;

    test('publishes a success event', () {
      final token = UsernamePasswordAuthenticationToken.authenticated(principal: 'alice');

      publisher.publishAuthenticationSuccess(token);

      expect(bus.events.single, isA<AuthenticationSuccessEvent>());
    });

    test('maps bad credentials to a specific event', () {
      publisher.publishAuthenticationFailure(_attempt(), BadCredentialsException());

      expect(lastFailure(), isA<AuthenticationFailureBadCredentialsEvent>());
    });

    test('maps an unknown username to bad credentials', () {
      publisher.publishAuthenticationFailure(_attempt(), UsernameNotFoundException('missing'));

      expect(lastFailure(), isA<AuthenticationFailureBadCredentialsEvent>());
    });

    test('maps disabled accounts to a specific event', () {
      publisher.publishAuthenticationFailure(_attempt(), DisabledException());

      expect(lastFailure(), isA<AuthenticationFailureDisabledEvent>());
    });

    test('maps locked accounts to a specific event', () {
      publisher.publishAuthenticationFailure(_attempt(), LockedException());

      expect(lastFailure(), isA<AuthenticationFailureLockedEvent>());
    });

    test('maps expired accounts to a specific event', () {
      publisher.publishAuthenticationFailure(_attempt(), AccountExpiredException());

      expect(lastFailure(), isA<AuthenticationFailureExpiredEvent>());
    });

    test('maps expired credentials to a specific event', () {
      publisher.publishAuthenticationFailure(_attempt(), CredentialsExpiredException());

      expect(lastFailure(), isA<AuthenticationFailureCredentialsExpiredEvent>());
    });

    test('falls back to the general event for other exceptions', () {
      publisher.publishAuthenticationFailure(_attempt(), AuthenticationException('other'));

      expect(lastFailure().runtimeType, AuthenticationFailureEvent);
    });

    test('ProviderManager publishes the specialized failure event', () async {
      final manager = ProviderManager(
        [_FailingProvider(BadCredentialsException())],
        eventPublisher: publisher,
      );

      await expectLater(manager.authenticate(_attempt()), throwsA(isA<BadCredentialsException>()));

      expect(lastFailure(), isA<AuthenticationFailureBadCredentialsEvent>());
    });
  });
}
