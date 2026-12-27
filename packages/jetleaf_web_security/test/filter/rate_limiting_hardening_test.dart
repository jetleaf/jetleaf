import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_web_security/filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

/// A request whose transport exposes a real peer address.
class _PeerRequest extends MockServerHttpRequest implements ClientAddressAware {
  final String? peer;

  _PeerRequest({
    required this.peer,
    super.headers,
  });

  @override
  String? getClientAddress() => peer;
}

Future<(MockServerHttpResponse, RecordingFilterChain)> _send(
  RateLimitingFilter filter, {
  required String? peer,
  Map<String, String> headers = const {},
}) async {
  final response = MockServerHttpResponse();
  final chain = RecordingFilterChain();
  await filter.doFilter(
    _PeerRequest(peer: peer, headers: headers),
    response,
    chain,
  );
  return (response, chain);
}

void main() {
  group('RateLimitingFilter hardening', () {
    test('a client-supplied X-Forwarded-For cannot choose its own bucket',
        () async {
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(capacity: 1, refillTokens: 1),
      );

      final (_, first) = await _send(
        filter,
        peer: '203.0.113.7',
        headers: {'X-Forwarded-For': '10.0.0.1'},
      );
      final (blocked, second) = await _send(
        filter,
        peer: '203.0.113.7',
        headers: {'X-Forwarded-For': '10.0.0.2'},
      );

      expect(first.called, isTrue);
      expect(second.called, isFalse);
      expect(blocked.status, equals(HttpStatus.TOO_MANY_REQUESTS));
    });

    test('trusted proxies may delegate the client key to X-Forwarded-For',
        () async {
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(
          capacity: 1,
          refillTokens: 1,
          trustedProxies: {'127.0.0.1'},
        ),
      );

      final (_, first) = await _send(
        filter,
        peer: '127.0.0.1',
        headers: {'X-Forwarded-For': '10.0.0.1'},
      );
      final (_, second) = await _send(
        filter,
        peer: '127.0.0.1',
        headers: {'X-Forwarded-For': '10.0.0.2'},
      );

      expect(first.called, isTrue);
      expect(second.called, isTrue);
    });

    test('idle buckets are evicted in least-recently-used order', () async {
      final store = InMemoryRateLimitStore(maxBuckets: 2);
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(capacity: 1, refillTokens: 1),
        store: store,
      );

      await _send(filter, peer: '10.0.0.1');
      await _send(filter, peer: '10.0.0.2');
      // Touch the first key so the second becomes least recently used.
      await _send(filter, peer: '10.0.0.1');
      await _send(filter, peer: '10.0.0.3');

      expect(await store.obtainSize(), equals(2));

      // The recently touched client still has its exhausted bucket.
      final (blocked, retained) = await _send(filter, peer: '10.0.0.1');
      expect(retained.called, isFalse);
      expect(blocked.status, equals(HttpStatus.TOO_MANY_REQUESTS));

      // The least recently used client was evicted, so it starts fresh.
      final (_, evicted) = await _send(filter, peer: '10.0.0.2');
      expect(evicted.called, isTrue);
    });

    test('requests without a peer capability share the unknown bucket',
        () async {
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(capacity: 1, refillTokens: 1),
      );

      // MockServerHttpRequest does not implement ClientAddressAware.
      final first = RecordingFilterChain();
      await filter.doFilter(
        MockServerHttpRequest(headers: {'X-Forwarded-For': '10.0.0.1'}),
        MockServerHttpResponse(),
        first,
      );
      final second = RecordingFilterChain();
      await filter.doFilter(
        MockServerHttpRequest(headers: {'X-Forwarded-For': '10.0.0.2'}),
        MockServerHttpResponse(),
        second,
      );

      expect(first.called, isTrue);
      expect(second.called, isFalse);
    });

    group('configuration validation', () {
      test('refillTokens below one is rejected', () {
        expect(
          () => RateLimitingFilter(
            config: const RateLimitConfig(refillTokens: 0),
          ),
          throwsA(isA<IllegalArgumentException>()),
        );
      });

      test('a zero refill period is rejected', () {
        expect(
          () => RateLimitingFilter(
            config: const RateLimitConfig(refillPeriod: Duration.zero),
          ),
          throwsA(isA<IllegalArgumentException>()),
        );
      });

      test('capacity below one is rejected', () {
        expect(
          () => RateLimitingFilter(config: const RateLimitConfig(capacity: 0)),
          throwsA(isA<IllegalArgumentException>()),
        );
      });

      test('maxBuckets below one is rejected', () {
        expect(
          () => RateLimitingFilter(config: const RateLimitConfig(maxBuckets: 0)),
          throwsA(isA<IllegalArgumentException>()),
        );
      });

      test('a malformed trusted proxy is rejected', () {
        expect(
          () => RateLimitingFilter(
            config: const RateLimitConfig(trustedProxies: {'not-an-ip'}),
          ),
          throwsA(isA<IllegalArgumentException>()),
        );
      });
    });
  });
}
