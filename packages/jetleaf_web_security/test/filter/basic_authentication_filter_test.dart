import 'dart:convert';

import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import './authentication_test_support.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

void main() {
  group('BasicAuthenticationFilter', () {
    String header(String credentials) => 'Basic ${base64Encode(utf8.encode(credentials))}';

    test('authenticates a valid header and continues the chain', () async {
      final manager = AcceptingAuthenticationManager();
      final filter = BasicAuthenticationFilter(authenticationManager: manager);
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(() async {
        await filter.doFilter(
          MockServerHttpRequest(headers: {'Authorization': header('alice:secret')}),
          RedirectingResponse(),
          chain,
        );
        expect(SecurityContextHolder.obtainContext().authentication, isNotNull);
      });

      expect(manager.calls, 1);
      expect((manager.lastToken as UsernamePasswordAuthenticationToken).principal, 'alice');
      expect(chain.called, isTrue);
    });

    test('writes a Basic challenge when the credentials are rejected', () async {
      final entryPoint = RecordingEntryPoint();
      final filter = BasicAuthenticationFilter(
        authenticationManager: RejectingAuthenticationManager(),
        authenticationEntryPoint: entryPoint,
      );
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          MockServerHttpRequest(headers: {'Authorization': header('alice:wrong')}),
          RedirectingResponse(),
          chain,
        ),
      );

      expect(entryPoint.calls, 1);
      expect(chain.called, isFalse);
      expect(SecurityContextHolder.obtainContext().authentication, isNull);
    });

    test('writes a challenge for undecodable credentials', () async {
      final entryPoint = RecordingEntryPoint();
      final filter = BasicAuthenticationFilter(
        authenticationManager: AcceptingAuthenticationManager(),
        authenticationEntryPoint: entryPoint,
      );
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          MockServerHttpRequest(headers: {'Authorization': 'Basic not-base64!!'}),
          RedirectingResponse(),
          chain,
        ),
      );

      expect(entryPoint.calls, 1);
      expect(chain.called, isFalse);
    });

    test('ignores requests without a Basic header', () async {
      final manager = AcceptingAuthenticationManager();
      final filter = BasicAuthenticationFilter(authenticationManager: manager);
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          MockServerHttpRequest(headers: {'Authorization': 'Bearer token'}),
          RedirectingResponse(),
          chain,
        ),
      );

      expect(manager.calls, 0);
      expect(chain.called, isTrue);
    });

    test('does not replace an already authenticated context', () async {
      final manager = AcceptingAuthenticationManager();
      final filter = BasicAuthenticationFilter(authenticationManager: manager);
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(() async {
        SecurityContextHolder.obtainContext().authentication =
            UsernamePasswordAuthenticationToken.authenticated(principal: 'previous', authorities: const {});
        await filter.doFilter(
          MockServerHttpRequest(headers: {'Authorization': header('alice:secret')}),
          RedirectingResponse(),
          chain,
        );
        expect(SecurityContextHolder.obtainContext().authentication?.obtainPrincipal(), 'previous');
      });

      expect(manager.calls, 0);
      expect(chain.called, isTrue);
    });

    test('Basic entry point writes a 401 challenge', () async {
      final response = RedirectingResponse();
      await const BasicAuthenticationEntryPoint(realm: 'Admin').commence(
        MockServerHttpRequest(),
        response,
        AuthenticationException('nope'),
      );

      expect(response.status, HttpStatus.UNAUTHORIZED);
      expect(response.getHeaders().getFirst('WWW-Authenticate'), contains('Basic realm="Admin"'));
    });
  });
}
