import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

final class _RememberMeToken extends UsernamePasswordAuthenticationToken
    implements RememberMeAuthentication {
  _RememberMeToken()
      : super.authenticated(
          principal: 'remembered',
          authorities: {const SimpleGrantedAuthority('ROLE_USER')},
        );
}

/// A request whose route variables are already resolved, as the router would
/// leave them on a real request.
final class _VariableRequest extends MockServerHttpRequest {
  _VariableRequest({super.path, this.pathVariables = const {}});

  final Map<String, String> pathVariables;

  @override
  Map<String, String> getPathVariables() => pathVariables;
}

final class _VariablesRecordingManager
    implements AuthorizationManager<RequestAuthorizationContext> {
  Map<String, String>? observed;

  @override
  AuthorizationDecision check(
    AuthenticationSupplier authentication,
    RequestAuthorizationContext context,
  ) {
    observed = context.obtainVariables();
    return AuthorizationDecision.GRANTED;
  }
}

Future<void> _runWithAuthentication(
  Authentication? authentication,
  Future<void> Function() body,
) =>
    SecurityContextHolder.runWithContext(
      body,
      SecurityContext(authentication),
    );

void main() {
  group('AuthorizationFilter', () {
    test('occupies the authorization slot of the filter order table', () {
      expect(AuthorizationFilter().order, SecurityFilterOrders.AUTHORIZATION);
    });

    test('a denied remember-me caller gets an access-denied error, not a challenge', () async {
      final request = MockServerHttpRequest(path: '/api/orders');
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await _runWithAuthentication(
        _RememberMeToken(),
        () => expectLater(
          AuthorizationFilter().doFilter(request, response, chain),
          throwsA(isA<AccessDeniedException>()),
        ),
      );

      expect(chain.called, isFalse);
    });

    test('a denied anonymous caller gets an authentication challenge', () async {
      final request = MockServerHttpRequest(path: '/api/orders');

      await _runWithAuthentication(
        AnonymousAuthenticationToken(),
        () => expectLater(
          AuthorizationFilter().doFilter(
            request,
            MockServerHttpResponse(),
            RecordingFilterChain(),
          ),
          throwsA(isA<InsufficientAuthenticationException>()),
        ),
      );
    });

    test('a missing authentication gets an authentication challenge', () async {
      await expectLater(
        AuthorizationFilter().doFilter(
          MockServerHttpRequest(path: '/api/orders'),
          MockServerHttpResponse(),
          RecordingFilterChain(),
        ),
        throwsA(isA<InsufficientAuthenticationException>()),
      );
    });

    test('rule managers receive the request URI template variables', () async {
      final recorder = _VariablesRecordingManager();
      final filter = AuthorizationFilter(
        rules: [
          AuthorizationRule(matcher: const AnyRequestMatcher(), manager: recorder),
        ],
      );
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _VariableRequest(path: '/api/users/42', pathVariables: {'id': '42'}),
        MockServerHttpResponse(),
        chain,
      );

      expect(chain.called, isTrue);
      expect(recorder.observed, equals({'id': '42'}));
      expect(
        () => recorder.observed!['id'] = 'changed',
        throwsA(isA<UnsupportedError>()),
        reason: 'variables are exposed as an unmodifiable view',
      );
    });

    test('defaultPermit requires a terminal anyRequest rule', () {
      expect(
        () => AuthorizationFilter(defaultPermit: true),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => AuthorizationFilter(
          defaultPermit: true,
          rules: [
            AuthorizationRule(
              matcher: const AnyRequestMatcher(),
              manager: const PermitAllAuthorizationManager(),
            ),
          ],
        ),
        returnsNormally,
      );
    });

    test('anyRequest must be the terminal rule', () {
      expect(
        () => AuthorizationFilter(
          rules: [
            AuthorizationRule(
              matcher: const AnyRequestMatcher(),
              manager: const PermitAllAuthorizationManager(),
            ),
            AuthorizationRule(
              matcher: PathPatternMatcher('/admin/**'),
              manager: const DenyAllAuthorizationManager(),
            ),
          ],
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('RequestMatcherDelegatingAuthorizationManager', () {
    test('entries are held as an unmodifiable list', () {
      final entries = <RequestAuthorizationEntry>[
        RequestAuthorizationEntry(
          matches: (_) => true,
          manager: const PermitAllAuthorizationManager(),
        ),
      ];
      final manager = RequestMatcherDelegatingAuthorizationManager(entries);

      expect(
        () => manager.entries.add(entries.first),
        throwsA(isA<UnsupportedError>()),
      );
    });

    test('delegated managers receive the request path variables', () {
      final recorder = _VariablesRecordingManager();
      final manager = RequestMatcherDelegatingAuthorizationManager([
        RequestAuthorizationEntry(matches: (_) => true, manager: recorder),
      ]);

      final decision = manager.check(
        () => null,
        _VariableRequest(path: '/books/7', pathVariables: {'bookId': '7'}),
      );

      expect(decision.isGranted(), isTrue);
      expect(recorder.observed, equals({'bookId': '7'}));
    });

    test('no matching entry fails closed', () {
      final manager = RequestMatcherDelegatingAuthorizationManager([
        RequestAuthorizationEntry(
          matches: (_) => false,
          manager: const PermitAllAuthorizationManager(),
        ),
      ]);

      expect(
        manager.check(() => null, MockServerHttpRequest()).isGranted(),
        isFalse,
      );
    });
  });
}
