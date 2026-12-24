import 'package:jetleaf_web_security/filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

/// A request whose transport exposes a real peer address.
///
/// [origin] stays client-controlled, so tests can prove the filter never uses
/// it as the bucket key.
class _PeerRequest extends MockServerHttpRequest implements ClientAddressAware {
  final String? peer;

  _PeerRequest({
    required this.peer,
    super.headers,
    super.origin,
    super.method,
  });

  @override
  String? getClientAddress() => peer;
}

Future<(MockServerHttpResponse, RecordingFilterChain)> _send(
  RateLimitingFilter filter, {
  required String? peer,
  Map<String, String> headers = const {},
  String origin = 'https://spoofed.example',
  HttpMethod? method,
}) async {
  final response = MockServerHttpResponse();
  final chain = RecordingFilterChain();
  await filter.doFilter(
    _PeerRequest(
      peer: peer,
      headers: headers,
      origin: origin,
      method: method,
    ),
    response,
    chain,
  );
  return (response, chain);
}

void main() {
  group('RateLimitingFilter', () {
    test('enforces capacity and refills tokens over time', () async {
      var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(
          capacity: 2,
          refillTokens: 2,
          refillPeriod: Duration(seconds: 10),
        ),
        clock: () => now,
      );

      final (res1, next1) = await _send(filter, peer: '203.0.113.7');
      expect(next1.called, isTrue);
      expect(res1.getHeaders().getFirst('X-RateLimit-Remaining'), equals('1'));

      final (res2, next2) = await _send(filter, peer: '203.0.113.7');
      expect(next2.called, isTrue);
      expect(res2.getHeaders().getFirst('X-RateLimit-Remaining'), equals('0'));

      final (res3, next3) = await _send(filter, peer: '203.0.113.7');
      expect(next3.called, isFalse);
      expect(res3.status, equals(HttpStatus.TOO_MANY_REQUESTS));
      expect(res3.getHeaders().getFirst('Retry-After'), isNotNull);

      now = now.add(const Duration(seconds: 5));
      final (_, next4) = await _send(filter, peer: '203.0.113.7');
      expect(next4.called, isTrue);
    });

    test('different peer addresses use separate buckets', () async {
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(capacity: 1, refillTokens: 1),
      );

      final (_, first) = await _send(filter, peer: '203.0.113.7');
      final (blocked, second) = await _send(filter, peer: '203.0.113.7');
      final (_, other) = await _send(filter, peer: '203.0.113.8');

      expect(first.called, isTrue);
      expect(second.called, isFalse);
      expect(blocked.status, equals(HttpStatus.TOO_MANY_REQUESTS));
      expect(other.called, isTrue);
    });

    test('a spoofed X-Forwarded-For cannot choose a bucket', () async {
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

    test('a spoofed Origin cannot choose a bucket', () async {
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(capacity: 1, refillTokens: 1),
      );

      final (_, first) = await _send(
        filter,
        peer: '203.0.113.7',
        origin: 'https://one.example',
      );
      final (blocked, second) = await _send(
        filter,
        peer: '203.0.113.7',
        origin: 'https://two.example',
      );

      expect(first.called, isTrue);
      expect(second.called, isFalse);
      expect(blocked.status, equals(HttpStatus.TOO_MANY_REQUESTS));
    });

    test('trusted proxies use the rightmost untrusted forwarded hop', () async {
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
        headers: {'X-Forwarded-For': '1.1.1.1, 10.0.0.5'},
      );
      // Same real client, different client-prepended value: same bucket.
      final (blocked, second) = await _send(
        filter,
        peer: '127.0.0.1',
        headers: {'X-Forwarded-For': '2.2.2.2, 10.0.0.5'},
      );
      final (_, otherClient) = await _send(
        filter,
        peer: '127.0.0.1',
        headers: {'X-Forwarded-For': '3.3.3.3, 10.0.0.6'},
      );

      expect(first.called, isTrue);
      expect(second.called, isFalse);
      expect(blocked.status, equals(HttpStatus.TOO_MANY_REQUESTS));
      expect(otherClient.called, isTrue);
    });

    test('trusted proxy chains skip every trusted hop', () async {
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(
          capacity: 1,
          refillTokens: 1,
          trustedProxies: {'127.0.0.1', '10.0.0.1'},
        ),
      );

      final (_, first) = await _send(
        filter,
        peer: '127.0.0.1',
        headers: {'X-Forwarded-For': '203.0.113.9, 10.0.0.1'},
      );
      final (blocked, second) = await _send(
        filter,
        peer: '127.0.0.1',
        headers: {'X-Forwarded-For': '203.0.113.9, 10.0.0.1'},
      );

      expect(first.called, isTrue);
      expect(second.called, isFalse);
      expect(blocked.status, equals(HttpStatus.TOO_MANY_REQUESTS));
    });

    test('malformed forwarded values fall back to the direct peer', () async {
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
        headers: {'X-Forwarded-For': 'not-an-ip'},
      );
      final (blocked, second) = await _send(
        filter,
        peer: '127.0.0.1',
        headers: {'X-Forwarded-For': 'also bad'},
      );

      expect(first.called, isTrue);
      expect(second.called, isFalse);
      expect(blocked.status, equals(HttpStatus.TOO_MANY_REQUESTS));
    });

    test('Retry-After follows the bucket level instead of a fixed clamp', () async {
      var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(
          capacity: 2,
          refillTokens: 1,
          refillPeriod: Duration(seconds: 10),
        ),
        clock: () => now,
      );

      await _send(filter, peer: '203.0.113.7');
      await _send(filter, peer: '203.0.113.7');

      final (empty, blockedEmpty) = await _send(filter, peer: '203.0.113.7');
      expect(blockedEmpty.called, isFalse);
      expect(empty.getHeaders().getFirst('Retry-After'), equals('10'));

      now = now.add(const Duration(seconds: 5));
      final (half, blockedHalf) = await _send(filter, peer: '203.0.113.7');
      expect(blockedHalf.called, isFalse);
      expect(half.getHeaders().getFirst('Retry-After'), equals('5'));

      now = now.add(const Duration(seconds: 5));
      final (_, refilled) = await _send(filter, peer: '203.0.113.7');
      expect(refilled.called, isTrue);
    });

    test('Retry-After is not clamped to one hour', () async {
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(
          capacity: 1,
          refillTokens: 1,
          refillPeriod: Duration(hours: 2),
        ),
      );

      await _send(filter, peer: '203.0.113.7');
      final (blocked, chain) = await _send(filter, peer: '203.0.113.7');

      expect(chain.called, isFalse);
      expect(blocked.getHeaders().getFirst('Retry-After'), equals('7200'));
    });

    test('an injected store drives the decision', () async {
      final store = _FixedDecisionStore(
        const RateLimitDecision(allowed: true, remainingTokens: 41),
      );
      final filter = RateLimitingFilter(store: store);

      final (response, chain) = await _send(filter, peer: '203.0.113.7');

      expect(chain.called, isTrue);
      expect(store.consumedKeys, ['203.0.113.7']);
      expect(response.getHeaders().getFirst('X-RateLimit-Remaining'), equals('41'));
    });

    test('preflight requests are deliberately exempt', () async {
      final filter = RateLimitingFilter(
        config: const RateLimitConfig(capacity: 1, refillTokens: 1),
      );

      await _send(filter, peer: '203.0.113.7');
      final (blocked, limited) = await _send(filter, peer: '203.0.113.7');
      final (_, preflight) = await _send(
        filter,
        peer: '203.0.113.7',
        method: HttpMethod.OPTIONS,
        headers: {'Access-Control-Request-Method': 'GET'},
      );

      expect(limited.called, isFalse);
      expect(blocked.status, equals(HttpStatus.TOO_MANY_REQUESTS));
      expect(preflight.called, isTrue);
    });
  });
}

/// Store that records keys and returns a fixed decision.
class _FixedDecisionStore implements RateLimitStore {
  final RateLimitDecision decision;
  final List<String> consumedKeys = [];

  _FixedDecisionStore(this.decision);

  @override
  Future<RateLimitDecision> consume({
    required String key,
    required RateLimitPolicy policy,
    required DateTime now,
  }) async {
    consumedKeys.add(key);
    return decision;
  }

  @override
  Future<void> clear() async {}

  @override
  Future<int> obtainSize() async => consumedKeys.length;
}
