import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

Authentication auth(String name) => UsernamePasswordAuthenticationToken.authenticated(
      principal: name,
    );

/// Repository that hands out [context] and records the exact instance saved.
final class _CapturingRepository implements SecurityContextRepository {
  final SecurityContext context;

  SecurityContext? saved;

  _CapturingRepository(this.context);

  @override
  DeferredSecurityContext loadDeferredContext(ServerHttpRequest request) =>
      DeferredSecurityContext(() async => context);

  @override
  Future<void> saveContext(
    SecurityContext context,
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    saved = context;
  }
}

void main() {
  group('SecurityContextHolderFilter', () {
    test('the saved context keeps its authentication after the filter clears', () async {
      final token = auth('alice');
      final loaded = SecurityContext(token);
      final repository = _CapturingRepository(loaded);
      final filter = SecurityContextHolderFilter(contextRepository: repository);
      final chain = RecordingFilterChain();

      await filter.doFilter(MockServerHttpRequest(path: '/api/orders'), MockServerHttpResponse(), chain);

      expect(chain.called, isTrue);
      expect(identical(repository.saved, loaded), isTrue);
      expect(repository.saved!.authentication, same(token));
    });

    test('the saved context keeps its authentication when the chain throws', () async {
      final token = auth('bob');
      final loaded = SecurityContext(token);
      final repository = _CapturingRepository(loaded);
      final filter = SecurityContextHolderFilter(contextRepository: repository);
      final chain = RecordingFilterChain(
        onNext: (request, response) => throw IllegalStateException('chain failed'),
      );

      await expectLater(
        filter.doFilter(MockServerHttpRequest(path: '/api/orders'), MockServerHttpResponse(), chain),
        throwsA(isA<IllegalStateException>()),
      );

      expect(repository.saved, isNotNull);
      expect(repository.saved!.authentication, same(token));
    });

    test('a session-backed context keeps its authentication after the filter completes', () async {
      final session = HttpSession.create();
      final request = MockServerHttpRequest(
        path: '/api/orders',
        session: session,
        cookies: [HttpCookie(HttpSession.JSESSIONID, 'test-session')],
      );
      final response = MockServerHttpResponse();
      const repository = HttpSessionSecurityContextRepository();
      await repository.saveContext(SecurityContext(auth('alice')), request, response);

      final filter = SecurityContextHolderFilter(contextRepository: repository);
      await filter.doFilter(request, response, RecordingFilterChain());

      final stored = session.getAttribute(HttpSessionSecurityContextRepository.SECURITY_CONTEXT_KEY);
      expect(stored, isA<SecurityContext>());
      expect((stored as SecurityContext).authentication?.obtainName(), 'alice');
    });

    test('a later request does not observe the previous context', () async {
      final firstRepository = _CapturingRepository(SecurityContext(auth('alice')));
      await SecurityContextHolderFilter(contextRepository: firstRepository).doFilter(
        MockServerHttpRequest(path: '/api/orders'),
        MockServerHttpResponse(),
        RecordingFilterChain(),
      );

      final observed = <Authentication?>[];
      final secondRepository = _CapturingRepository(SecurityContext());
      final secondFilter = SecurityContextHolderFilter(contextRepository: secondRepository);
      await secondFilter.doFilter(
        MockServerHttpRequest(path: '/api/orders'),
        MockServerHttpResponse(),
        RecordingFilterChain(onNext: (request, response) {
          observed.add(SecurityContextHolder.obtainContext().authentication);
        }),
      );

      expect(observed, [null]);
      expect(SecurityContextHolder.obtainContext().authentication, isNull);
    });
  });
}
