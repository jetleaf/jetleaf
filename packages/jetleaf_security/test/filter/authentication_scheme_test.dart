import 'dart:convert';

import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import './authentication_test_support.dart';

void main() {
  group('case-insensitive authentication schemes', () {
    for (final scheme in ['Bearer', 'bearer', 'BEARER', 'bEaReR']) {
      test('bearer accepts "$scheme"', () async {
        final request = MockServerHttpRequest(headers: {'Authorization': '$scheme abc.def'});
        final token = await const BearerTokenAuthenticationConverter().convert(request);
        expect(token, isNotNull);
        expect(token!.credentials, 'abc.def');
      });
    }

    final encoded = base64Encode(utf8.encode('alice:secret'));
    for (final scheme in ['Basic', 'basic', 'BASIC', 'bAsIc']) {
      test('basic accepts "$scheme"', () async {
        final request = MockServerHttpRequest(headers: {'Authorization': '$scheme $encoded'});
        final token = await const BasicAuthenticationConverter().convert(request);
        expect(token, isNotNull);
        expect(token!.principal, 'alice');
        expect(token.credentials, 'secret');
      });
    }

    test('a different scheme is ignored', () async {
      final request = MockServerHttpRequest(headers: {'Authorization': 'Digest abc'});
      expect(await const BearerTokenAuthenticationConverter().convert(request), isNull);
      expect(await const BasicAuthenticationConverter().convert(request), isNull);
    });

    test('a scheme without credentials is ignored', () async {
      final request = MockServerHttpRequest(headers: {'Authorization': 'Bearer '});
      expect(await const BearerTokenAuthenticationConverter().convert(request), isNull);
    });
  });

  group('per-scheme entry point selection', () {
    test('AuthenticationFilter chooses the challenge for the request scheme', () async {
      final basic = RecordingEntryPoint();
      final bearer = RecordingEntryPoint();
      final resolver = DelegatingAuthenticationEntryPoint(
        defaultEntryPoint: bearer,
        entryPoints: {
          (request) => request.getHeaders().getFirst('Authorization')?.toLowerCase().startsWith('basic ') ?? false: basic,
        },
      );
      final filter = AuthenticationFilter(
        authenticationManager: RejectingAuthenticationManager(),
        entryPointResolver: resolver,
      );
      final chain = RecordingFilterChain();
      final request = MockServerHttpRequest(
        headers: {'Authorization': 'Basic ${base64Encode(utf8.encode('alice:wrong'))}'},
      );

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(request, RedirectingResponse(), chain),
      );

      expect(basic.calls, 1);
      expect(bearer.calls, 0);
      expect(chain.called, isFalse);
    });

    test('the default challenge is used when no rule matches', () async {
      final bearer = RecordingEntryPoint();
      final resolver = DelegatingAuthenticationEntryPoint(defaultEntryPoint: bearer);
      final filter = AuthenticationFilter(
        authenticationManager: RejectingAuthenticationManager(),
        entryPointResolver: resolver,
      );
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          MockServerHttpRequest(headers: {'Authorization': 'Bearer token'}),
          RedirectingResponse(),
          chain,
        ),
      );

      expect(bearer.calls, 1);
      expect(chain.called, isFalse);
    });
  });
}
