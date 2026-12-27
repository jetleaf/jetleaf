import 'dart:collection';
import 'dart:convert';
import 'dart:io' show InternetAddress;

import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode, IllegalArgumentException;
import 'package:jetleaf_web/jetleaf_web.dart';

import '../chain/filter_orders.dart';
import '../chain/security_filter.dart';
import '../chain/typedefs.dart';

/// {@template rate_limit_config}
/// Configuration for [RateLimitingFilter] controlling token bucket capacity
/// and refill rate per client key.
///
/// Each client identified by a key owns one bucket. A request consumes one
/// token; tokens accrue continuously at [refillTokens] per [refillPeriod] up to
/// [capacity].
///
/// ### Contract and invariants
/// - [capacity] is the maximum burst size and the bucket's upper bound.
/// - [refillTokens] must be greater than zero for clients to recover quota.
/// - [keyExtractor] overrides the built-in client-key resolution when supplied.
/// - [trustedProxies] is empty by default so a client-supplied
///   `X-Forwarded-For` header can never choose its own bucket.
/// - [maxBuckets] bounds memory use for the default [InMemoryRateLimitStore] by
///   evicting the least recently used bucket.
///
/// ### Example
/// ```dart
/// const config = RateLimitConfig(
///   capacity: 100,
///   refillTokens: 100,
///   refillPeriod: Duration(minutes: 1),
/// );
/// ```
/// {@endtemplate}
class RateLimitConfig with EqualsAndHashCode {
  /// Maximum burst capacity of tokens per bucket.
  final int capacity;

  /// Number of tokens refilled per [refillPeriod].
  final int refillTokens;

  /// Interval at which [refillTokens] are added back to the bucket.
  final Duration refillPeriod;

  /// Optional custom key extractor. When omitted, the trusted-proxy-aware
  /// default is used.
  final ClientKeyExtractor? keyExtractor;

  /// Client addresses allowed to set `X-Forwarded-For`. Empty by default, so
  /// a client-supplied header can never choose its own rate-limit bucket.
  ///
  /// Entries must be IP literals (IPv4 or IPv6). A malformed entry is rejected
  /// when the owning [RateLimitingFilter] is constructed.
  final Set<String> trustedProxies;

  /// Maximum number of tracked buckets before idle ones are evicted.
  ///
  /// This bounds the default [InMemoryRateLimitStore] created by
  /// [RateLimitingFilter]. When you inject your own [RateLimitStore], that
  /// store owns its capacity policy and this value is not consulted.
  final int maxBuckets;

  /// {@macro rate_limit_config}
  const RateLimitConfig({
    this.capacity = 60,
    this.refillTokens = 60,
    this.refillPeriod = const Duration(minutes: 1),
    this.keyExtractor,
    this.trustedProxies = const {},
    this.maxBuckets = 10000,
  });

  /// Validates the numeric fields before they are used in refill arithmetic.
  ///
  /// [RateLimitingFilter] calls this when it is constructed, so an invalid
  /// configuration fails early instead of producing infinite refill rates or
  /// a failing `.ceil()` on the first rejected request.
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when [capacity] or [maxBuckets] is below
  ///   one, when [refillTokens] is below one, or when [refillPeriod] is not
  ///   positive.
  void validate() {
    if (capacity < 1) {
      throw IllegalArgumentException('RateLimitConfig.capacity must be at least 1, was $capacity');
    }
    if (refillTokens < 1) {
      throw IllegalArgumentException('RateLimitConfig.refillTokens must be at least 1, was $refillTokens');
    }
    if (refillPeriod.inMicroseconds <= 0) {
      throw IllegalArgumentException('RateLimitConfig.refillPeriod must be positive, was $refillPeriod');
    }
    if (maxBuckets < 1) {
      throw IllegalArgumentException('RateLimitConfig.maxBuckets must be at least 1, was $maxBuckets');
    }
  }

  /// Contributes the runtime type and every config field to equality and
  /// hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    capacity,
    refillTokens,
    refillPeriod,
    keyExtractor,
    trustedProxies,
    maxBuckets,
  ];
}

/// {@template rate_limit_bucket}
/// Immutable snapshot of one client's token bucket.
///
/// [tokens] is fractional between refills so quota accrues smoothly, and
/// [lastRefill] anchors the next refill calculation. Stores persist this value
/// and replace it atomically instead of mutating it in place, which keeps a
/// distributed implementation possible.
/// {@endtemplate}
class RateLimitBucket with EqualsAndHashCode {
  /// Currently available tokens; may be fractional between refills.
  final double tokens;

  /// Time at which this bucket was last refilled.
  final DateTime lastRefill;

  /// {@macro rate_limit_bucket}
  const RateLimitBucket({required this.tokens, required this.lastRefill});

  /// Returns a copy with the supplied fields replaced.
  ///
  /// ### Parameters
  /// - [tokens]: The new token level; unchanged when omitted.
  /// - [lastRefill]: The new refill anchor; unchanged when omitted.
  ///
  /// ### Returns
  /// A new bucket; this instance is never mutated.
  RateLimitBucket copyWith({double? tokens, DateTime? lastRefill}) => RateLimitBucket(
    tokens: tokens ?? this.tokens,
    lastRefill: lastRefill ?? this.lastRefill,
  );

  /// Contributes [tokens] and [lastRefill] to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [tokens, lastRefill];
}

/// {@template rate_limit_policy}
/// Immutable token-bucket parameters handed to a [RateLimitStore].
///
/// A policy is derived from a [RateLimitConfig] through
/// [RateLimitPolicy.fromConfig], which validates the configuration first. The
/// store needs only these three values, so it never depends on the filter's
/// configuration or on HTTP types.
/// {@endtemplate}
class RateLimitPolicy with EqualsAndHashCode {
  /// Maximum tokens a bucket can hold.
  final int capacity;

  /// Tokens added per [refillPeriod].
  final int refillTokens;

  /// Interval over which [refillTokens] are added.
  final Duration refillPeriod;

  /// {@macro rate_limit_policy}
  const RateLimitPolicy({
    required this.capacity,
    required this.refillTokens,
    required this.refillPeriod,
  });

  /// Builds a policy from [config] after validating it.
  ///
  /// ### Parameters
  /// - [config]: The filter configuration to read.
  ///
  /// ### Returns
  /// A policy carrying the capacity and refill settings of [config].
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when [config] is invalid; see
  ///   [RateLimitConfig.validate].
  factory RateLimitPolicy.fromConfig(RateLimitConfig config) {
    config.validate();
    return RateLimitPolicy(
      capacity: config.capacity,
      refillTokens: config.refillTokens,
      refillPeriod: config.refillPeriod,
    );
  }

  /// Tokens accrued per microsecond, the unit stores use for refill math.
  ///
  /// Microseconds keep sub-millisecond refill periods meaningful and avoid the
  /// integer truncation of a millisecond rate.
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when [refillTokens] or [refillPeriod] is not
  ///   positive, which can only happen if the policy was built without
  ///   [RateLimitPolicy.fromConfig].
  double obtainTokensPerMicrosecond() {
    final micros = refillPeriod.inMicroseconds;
    if (refillTokens < 1 || micros <= 0) {
      throw IllegalArgumentException('RateLimitPolicy requires refillTokens >= 1 and a positive refillPeriod');
    }
    return refillTokens / micros;
  }

  /// Contributes [capacity], [refillTokens] and [refillPeriod] to equality.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [capacity, refillTokens, refillPeriod];
}

/// {@template rate_limit_decision}
/// Immutable outcome of one [RateLimitStore.consume] call.
///
/// [allowed] says whether the request may proceed. [remainingTokens] is the
/// bucket level after the decision and [retryAfter] is the real time needed to
/// accrue one more token when the request was rejected.
/// {@endtemplate}
class RateLimitDecision with EqualsAndHashCode {
  /// Whether the request consumed a token.
  final bool allowed;

  /// Tokens left in the bucket after the decision; fractional when blocked.
  final double remainingTokens;

  /// Time until one token is available again; [Duration.zero] when allowed.
  final Duration retryAfter;

  /// {@macro rate_limit_decision}
  const RateLimitDecision({
    required this.allowed,
    required this.remainingTokens,
    this.retryAfter = Duration.zero,
  });

  /// Contributes every field to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [allowed, remainingTokens, retryAfter];
}

/// {@template rate_limit_store}
/// Persistence seam for rate-limit bucket state.
///
/// [consume] is the single atomic operation a store must provide: it reads the
/// bucket for a key, refills it, decides whether a token is available and
/// writes the result back. Keeping the whole decision in the store lets a
/// distributed implementation (for example one backed by a shared cache) do
/// the read-modify-write atomically, which a separate `get`/`put` pair cannot
/// guarantee across processes.
///
/// The default [InMemoryRateLimitStore] keeps buckets in the current isolate.
/// Supply another implementation to [RateLimitingFilter] when quotas must be
/// shared across isolates or processes.
/// {@endtemplate}
abstract interface class RateLimitStore {
  /// Attempts to consume one token for [key] at [now] under [policy].
  ///
  /// ### Parameters
  /// - [key]: The client key produced by the key resolver.
  /// - [policy]: The capacity and refill settings to apply.
  /// - [now]: The current time; callers inject it so tests are deterministic.
  ///
  /// ### Returns
  /// A [RateLimitDecision] describing whether the request is allowed, the
  /// remaining tokens and, when blocked, the real wait before the next token.
  Future<RateLimitDecision> consume({
    required String key,
    required RateLimitPolicy policy,
    required DateTime now,
  });

  /// Removes every tracked bucket.
  ///
  /// Used by tests and administrative resets; a distributed store clears only
  /// the keys it owns.
  Future<void> clear();

  /// Number of buckets currently tracked.
  ///
  /// For a remote store this is a best-effort count and may be approximate.
  Future<int> obtainSize();
}

/// {@template in_memory_rate_limit_store}
/// Default [RateLimitStore] backed by a least-recently-used ordered map.
///
/// Each [consume] call removes and reinserts the touched key, so the insertion
/// order is the access order and eviction of the oldest entry is O(1) instead
/// of a scan over every bucket.
///
/// ### Contract and invariants
/// - At most [maxBuckets] entries are retained; the least recently used entry
///   is evicted first.
/// - State is process-local and is not shared across isolates.
/// - Refill and retry math uses microseconds from [RateLimitPolicy].
/// {@endtemplate}
class InMemoryRateLimitStore implements RateLimitStore {
  /// Upper bound on retained buckets.
  final int maxBuckets;

  /// Access-ordered buckets: the first key is the least recently used.
  final LinkedHashMap<String, RateLimitBucket> _buckets = LinkedHashMap();

  /// Creates an in-memory store holding at most [maxBuckets] buckets.
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when [maxBuckets] is below one.
  InMemoryRateLimitStore({this.maxBuckets = 10000}) {
    if (maxBuckets < 1) {
      throw IllegalArgumentException('InMemoryRateLimitStore.maxBuckets must be at least 1, was $maxBuckets');
    }
  }

  @override
  Future<RateLimitDecision> consume({
    required String key,
    required RateLimitPolicy policy,
    required DateTime now,
  }) async {
    final previous = _buckets.remove(key);
    var tokens = previous?.tokens ?? policy.capacity.toDouble();
    var lastRefill = previous?.lastRefill ?? now;

    final elapsedMicros = now.difference(lastRefill).inMicroseconds;
    if (elapsedMicros > 0) {
      tokens = (tokens + elapsedMicros * policy.obtainTokensPerMicrosecond()).clamp(0.0, policy.capacity.toDouble());
      lastRefill = now;
    }

    final allowed = tokens >= 1.0;
    var retryAfter = Duration.zero;
    if (allowed) {
      tokens -= 1.0;
    } else {
      final missing = 1.0 - tokens;
      retryAfter = Duration(microseconds: (missing / policy.obtainTokensPerMicrosecond()).ceil());
    }

    _buckets[key] = RateLimitBucket(tokens: tokens, lastRefill: lastRefill);
    _evictIfNeeded();

    return RateLimitDecision(
      allowed: allowed,
      remainingTokens: tokens,
      retryAfter: retryAfter,
    );
  }

  @override
  Future<void> clear() async {
    _buckets.clear();
  }

  @override
  Future<int> obtainSize() async => _buckets.length;

  /// Drops the least recently used buckets until the map is within capacity.
  void _evictIfNeeded() {
    while (_buckets.length > maxBuckets) {
      _buckets.remove(_buckets.keys.first);
    }
  }
}

/// {@template client_key_resolver}
/// Strategy that derives the rate-limit bucket key from a request.
///
/// A resolver decides which part of a request identifies a client. The
/// built-in [TrustedProxyClientKeyResolver] uses the transport peer address and
/// only consults `X-Forwarded-For` when that peer is a trusted proxy.
/// {@endtemplate}
abstract interface class ClientKeyResolver {
  /// Resolves the bucket key for [request].
  ///
  /// ### Parameters
  /// - [request]: The incoming request.
  ///
  /// ### Returns
  /// A stable, non-empty key identifying the client's bucket.
  String resolve(ServerHttpRequest request);
}

/// {@template trusted_proxy_client_key_resolver}
/// Default [ClientKeyResolver] that keys on the direct peer address and
/// honours `X-Forwarded-For` only behind a trusted proxy.
///
/// Without a trusted peer the resolver returns the socket's remote address, so
/// a client cannot pick its bucket with an `Origin` or `X-Forwarded-For`
/// header. When the direct peer is trusted, the forwarded chain is walked from
/// the right (the hop nearest the server) and the first untrusted address is
/// used, which is the real client rather than a value prepended by the client.
///
/// ### Contract and invariants
/// - Every forwarded entry is trimmed and parsed as an IP literal; malformed
///   entries are ignored.
/// - Requests whose transport does not implement [ClientAddressAware] share
///   the `direct-unknown` bucket, because there is no trustworthy identity to
///   distinguish them.
/// - [trustedProxies] must contain IP literals; invalid entries are rejected at
///   construction.
/// {@endtemplate}
class TrustedProxyClientKeyResolver implements ClientKeyResolver {
  /// Configured proxy addresses as supplied.
  final Set<String> trustedProxies;

  /// Normalized proxy addresses used for comparisons.
  final Set<String> _trusted;

  /// Creates a resolver trusting [trustedProxies].
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when an entry is not an IP literal.
  TrustedProxyClientKeyResolver(this.trustedProxies)
    : _trusted = Set.unmodifiable(trustedProxies.map(_requireAddress));

  @override
  String resolve(ServerHttpRequest request) {
    final peer = _normalizeAddress(
      switch (request) {
        ClientAddressAware aware => aware.getClientAddress(),
        _ => null,
      },
    );
    if (peer == null) return 'direct-unknown';
    if (!_trusted.contains(peer)) return peer;

    final forwarded = request.getHeaders().get('X-Forwarded-For') ?? const <String>[];
    for (final hop in forwarded.reversed) {
      final address = _normalizeAddress(hop);
      if (address == null) continue;
      if (!_trusted.contains(address)) return address;
    }
    return peer;
  }

  /// Parses [raw] into a canonical IP literal, or `null` when it is absent or
  /// malformed.
  ///
  /// Accepts a bare IPv4/IPv6 address, a bracketed IPv6 literal and an
  /// IPv4 address with a trailing port, since proxies differ in what they
  /// append to the forwarded chain.
  static String? _normalizeAddress(String? raw) {
    if (raw == null) return null;
    var value = raw.trim();
    if (value.isEmpty) return null;

    if (value.startsWith('[')) {
      final end = value.indexOf(']');
      if (end <= 0) return null;
      value = value.substring(1, end);
    } else if (value.split(':').length == 2) {
      final host = value.substring(0, value.lastIndexOf(':'));
      if (InternetAddress.tryParse(host) != null) value = host;
    }

    return InternetAddress.tryParse(value)?.address;
  }

  /// Normalizes [raw] or throws when it is not an IP literal.
  static String _requireAddress(String raw) {
    final address = _normalizeAddress(raw);
    if (address == null) {
      throw IllegalArgumentException('Trusted proxy "$raw" is not a valid IP address');
    }
    return address;
  }
}

/// {@template rate_limiting_filter}
/// Token-bucket rate-limiting [SecurityFilter] that emits standard
/// `X-RateLimit-Remaining` and `Retry-After` headers and returns HTTP 429 when a
/// client exceeds its quota.
///
/// The filter derives a client key, asks the [RateLimitStore] to consume one
/// token, and either advances the chain or writes a JSON 429 response.
///
/// ### Contract and invariants
/// - Buckets are keyed per client and bounded by the store. The default store
///   is capped by [RateLimitConfig.maxBuckets].
/// - The key comes from the transport peer address, never from `Origin`. Only
///   peers listed in [RateLimitConfig.trustedProxies] may influence it through
///   `X-Forwarded-For`, and then the rightmost untrusted hop is used.
/// - An accepted request always carries `X-RateLimit-Remaining`.
/// - A rejected request sets 429, `Retry-After`, `X-RateLimit-Remaining: 0` and
///   a JSON error body, and does not advance the chain. `Retry-After` is the
///   real time needed to accrue one token from the bucket's current level.
/// - Cross-origin preflight requests are deliberately exempt: `CorsFilter`
///   runs earlier and answers them, so charging them would only matter when no
///   CORS filter is configured.
/// - It occupies the `SecurityFilterOrders.RATE_LIMITING` slot, after CORS and
///   before any credentials work.
///
/// ### Notes
/// The default store is in-memory: counters are per isolate and are not shared
/// across isolates or processes. Inject a distributed [RateLimitStore] when
/// quotas must be global.
///
/// ### Example
/// ```dart
/// final filter = RateLimitingFilter(
///   config: const RateLimitConfig(capacity: 10, refillTokens: 10),
/// );
/// ```
/// {@endtemplate}
class RateLimitingFilter extends SecurityFilter {
  /// Rate limit configuration.
  final RateLimitConfig config;

  /// Clock provider (injectable for deterministic testing).
  final ClockSupplier clock;

  /// Bucket storage; defaults to a per-isolate [InMemoryRateLimitStore].
  final RateLimitStore store;

  /// Resolver used when [RateLimitConfig.keyExtractor] is absent.
  final ClientKeyResolver _keyResolver;

  /// Validated policy handed to [store] on every request.
  final RateLimitPolicy _policy;

  /// Execution priority: after CORS but before authentication and other
  /// expensive security work.
  @override
  int get order => SecurityFilterOrders.RATE_LIMITING;

  /// {@macro rate_limiting_filter}
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when [config] is invalid or a trusted proxy
  ///   is not an IP literal.
  RateLimitingFilter({
    this.config = const RateLimitConfig(),
    ClockSupplier? clock,
    RateLimitStore? store,
  }) : clock = clock ?? DateTime.now,
       store = store ?? InMemoryRateLimitStore(maxBuckets: config.maxBuckets),
       _keyResolver = TrustedProxyClientKeyResolver(config.trustedProxies),
       _policy = RateLimitPolicy.fromConfig(config);

  /// Applies quota enforcement to [request] before delegating to [chain].
  ///
  /// [request] supplies the client address or custom key. [response] receives
  /// rate-limit headers and, on rejection, a 429 status and JSON error body.
  /// [chain] is called with `chain.next(request, response)` only when a token
  /// is available.
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest].
  /// - [response]: The outgoing [ServerHttpResponse].
  /// - [chain]: The remaining filter chain to delegate to when allowed.
  ///
  /// ### Returns
  /// A [Future] that completes after the chain finishes or the 429 response is
  /// written.
  ///
  /// ### Throws
  /// Propagates errors raised by downstream filters; quota exhaustion is not an
  /// exception.
  ///
  /// ### Example
  /// ```dart
  /// await filter.doFilter(request, response, chain);
  /// // response.headers['X-RateLimit-Remaining'] reports the leftover quota.
  /// ```
  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    if (_isPreflight(request)) {
      await chain.next(request, response);
      return;
    }

    final key = _extractKey(request);
    final decision = await store.consume(key: key, policy: _policy, now: clock());

    if (decision.allowed) {
      response.getHeaders().set(
        'X-RateLimit-Remaining',
        decision.remainingTokens.floor().toString(),
      );
      await chain.next(request, response);
      return;
    }

    var retryAfterSeconds = (decision.retryAfter.inMicroseconds / Duration.microsecondsPerSecond).ceil();
    if (retryAfterSeconds < 1) retryAfterSeconds = 1;

    response.setStatus(HttpStatus.TOO_MANY_REQUESTS);
    response.getHeaders().set('Retry-After', retryAfterSeconds.toString());
    response.getHeaders().set('X-RateLimit-Remaining', '0');
    response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
    final output = response.getBody();
    await output.writeString(
      jsonEncode({
        'error': 'too_many_requests',
        'message': 'Rate limit exceeded. Try again later.',
      }),
    );
    await output.close();
  }

  /// Whether [request] is a CORS preflight, which is deliberately not charged.
  ///
  /// A preflight is an `OPTIONS` request carrying
  /// `Access-Control-Request-Method`. `CorsFilter` runs before this filter and
  /// answers preflights, so exempting them keeps behavior identical whether or
  /// not a CORS filter is configured.
  bool _isPreflight(ServerHttpRequest request) =>
      request.getMethod().toString().toUpperCase() == 'OPTIONS' &&
      request.getHeaders().getFirst('Access-Control-Request-Method') != null;

  /// {@template rate_limiting_filter.extract_key}
  /// Resolves the bucket key for [request] using the configured extractor or
  /// the trusted-proxy-aware default.
  ///
  /// ### Parameters
  /// - [request]: The incoming request whose peer address is inspected.
  ///
  /// ### Returns
  /// A stable string key identifying the client's bucket.
  /// {@endtemplate}
  String _extractKey(ServerHttpRequest request) {
    final custom = config.keyExtractor;
    if (custom != null) return custom(request);
    return _keyResolver.resolve(request);
  }
}
