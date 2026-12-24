import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/shared/exceptions.dart';
import './jwk.dart';

/// {@template jwk_source}
/// Supplies candidate verification [Jwk] keys to a JWT decoder.
///
/// ### Contract
/// - [resolveKeys] returns every key registered for the requested `kid`, in
///   document order, or every key when [keyId] is `null`. Returning several
///   candidates lets a decoder survive a rotation window in which an old and a
///   new key share one identifier; the decoder tries each and accepts the
///   token only if one verifies.
/// - An empty list means "no suitable key is available"; the caller must treat
///   it as a failed verification rather than a reason to skip signature
///   checking. Implementations fail closed on fetch or parse errors by
///   throwing an authentication exception.
/// - Returned keys are untrusted until the decoder applies [Jwk.canVerify()] for
///   the token's algorithm. A source does not relax algorithm or key-type
///   filtering on the decoder's behalf.
///
/// ### Implementer guidance
/// - Keep lookups bounded and cache remote documents to avoid an HTTP request
///   per token.
/// - Never fall back to a key from an unverified or unrelated document when a
///   specific `kid` cannot be found.
/// - Use [BadCredentialsException] (or another [AuthenticationException]) for
///   transport and document errors so callers can handle them uniformly.
///
/// ### See Also
/// - [JwkSetSource] — the compatibility contract that also exposes a single-key lookup.
/// - [RemoteJwkSetSource] and [StaticJwkSetSource] — the built-in sources.
/// {@endtemplate}
abstract interface class JwkSource {
  /// {@template jwk_source.resolve_keys}
  /// Resolves every candidate key matching [keyId], or the default keys when
  /// `null`.
  ///
  /// ### Parameters
  /// - [keyId] — the token header's `kid`, or `null` when the token omits it.
  ///
  /// ### Returns
  /// A list of candidates, possibly empty. The decoder must reject the token
  /// when it is empty; a missing key is never a license to accept a signature.
  /// {@endtemplate}
  Future<List<Jwk>> resolveKeys(String? keyId);
}

/// {@template jwk_set_source}
/// A [JwkSource] that also offers the original single-key lookup.
///
/// This is the compatibility contract retained for callers written against
/// `resolveKey`. New code should depend on [JwkSource] and use
/// [JwkSource.resolveKeys] so multiple candidates are not silently discarded.
///
/// ### See Also
/// - [JwkSource] — the primary contract.
/// {@endtemplate}
abstract interface class JwkSetSource implements JwkSource {
  /// {@template jwk_set_source.resolve_key}
  /// Resolves the first key matching [keyId], or a default signing key when
  /// `null`.
  ///
  /// ### Parameters
  /// - [keyId] — the token header's `kid`, or `null` when the token omits it.
  ///
  /// ### Returns
  /// The first matching [Jwk], or `null` when no key is available. The decoder
  /// must reject the token when `null` is returned.
  /// {@endtemplate}
  Future<Jwk?> resolveKey(String? keyId);
}

/// {@template remote_jwk_set_source}
/// Fetches and caches a remote JWKS document.
///
/// The source keeps a single in-flight refresh so concurrent token
/// verifications share one HTTP request, applies a cooldown to refreshes
/// triggered by unknown `kid` values so an attacker cannot force a request
/// flood, and backs off after a failed fetch instead of retrying on every call.
///
/// - **Caching:** a successful fetch is reused for [cacheTtl], shortened when
///   the response carries `Cache-Control: max-age`. An `ETag` is replayed as
///   `If-None-Match`; a `304 Not Modified` keeps the cached keys and renews
///   their freshness. Every usable key is retained, not just one per `kid`.
/// - **Key filtering:** entries are ignored unless they have a `kid`, an
///   accepted `use` (`sig` or absent), a supported `kty` (`RSA`, `EC`, `OKP`,
///   or `oct`), and decodable required members. Every key for a `kid` is
///   retained.
/// - **Fail-closed:** transport errors, timeouts, non-200 responses, and
///   malformed documents throw [BadCredentialsException]. Cached keys are
///   served after a failed refresh only while they are younger than
///   [maxStaleness]; beyond that the call fails.
///
/// ### Example
/// ```dart
/// final source = RemoteJwkSetSource(
///   Uri.parse('https://issuer.example.com/.well-known/jwks.json'),
///   cacheTtl: const Duration(minutes: 15),
/// );
/// final keys = await source.resolveKeys('key-2026-01');
/// ```
/// {@endtemplate}
final class RemoteJwkSetSource implements JwkSetSource {
  /// The JWKS endpoint consulted on refresh.
  final Uri jwksUri;

  /// How long a fetched document is considered fresh.
  final Duration cacheTtl;

  /// Minimum interval between refreshes triggered by unknown key ids.
  final Duration unknownKidCooldown;

  /// Maximum time one HTTP request may take before it is abandoned.
  final Duration fetchTimeout;

  /// Delay before another refresh is attempted after a failure.
  final Duration refreshBackoff;

  /// How long stale keys may still be served while refreshes fail.
  ///
  /// Defaults to four times [cacheTtl] when `null`.
  final Duration? maxStaleness;

  final http.Client _httpClient;
  List<Jwk> _cachedKeys = const [];
  Map<String, List<Jwk>> _keysByKid = const {};
  DateTime? _lastFetched;
  DateTime? _lastUnknownKidRefresh;
  DateTime? _nextRefreshAttempt;
  Duration? _maxAge;
  String? _etag;
  Future<void>? _inFlight;

  /// {@macro remote_jwk_set_source}
  RemoteJwkSetSource(
    this.jwksUri, {
    this.cacheTtl = const Duration(minutes: 15),
    this.unknownKidCooldown = const Duration(seconds: 30),
    this.fetchTimeout = const Duration(seconds: 10),
    this.refreshBackoff = const Duration(seconds: 30),
    this.maxStaleness,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  /// The effective freshness window, honouring a server `max-age`.
  Duration _obtainFreshFor() => _maxAge ?? cacheTtl;

  /// The effective staleness bound for serving cached keys after failures.
  Duration _obtainStaleFor() => maxStaleness ?? cacheTtl * 4;

  @override
  Future<List<Jwk>> resolveKeys(String? keyId) async {
    final now = DateTime.now();
    final stale = _lastFetched == null || now.difference(_lastFetched!) >= _obtainFreshFor();
    final unknown = keyId != null && !_keysByKid.containsKey(keyId);

    if (stale) {
      if (_mayAttemptRefresh(now)) {
        try {
          await _refreshOnce();
        } on AuthenticationException {
          if (!_cacheUsable(now)) rethrow;
        }
      } else if (!_cacheUsable(now)) {
        throw BadCredentialsException('JWKS cache is stale and refresh is backing off');
      }
    } else if (unknown && _canRefreshForUnknownKid(now)) {
      try {
        await _refreshOnce();
      } on AuthenticationException {
        if (_cachedKeys.isEmpty) rethrow;
      }
    }

    return _select(keyId);
  }

  @override
  Future<Jwk?> resolveKey(String? keyId) async {
    final keys = await resolveKeys(keyId);
    return keys.isEmpty ? null : keys.first;
  }

  /// Returns whether the cache may still answer after a failed refresh.
  bool _cacheUsable(DateTime now) =>
      _cachedKeys.isNotEmpty &&
      _lastFetched != null &&
      now.difference(_lastFetched!) < _obtainStaleFor();

  /// Returns `true` when the backoff window has elapsed.
  bool _mayAttemptRefresh(DateTime now) {
    final next = _nextRefreshAttempt;
    return next == null || !now.isBefore(next);
  }

  /// Returns `true` (and records [now]) when an unknown-`kid` refresh is due.
  ///
  /// The cooldown bounds how often an unseen identifier may trigger network
  /// traffic, limiting an attacker's ability to amplify requests.
  bool _canRefreshForUnknownKid(DateTime now) {
    final last = _lastUnknownKidRefresh;
    if (last == null || now.difference(last) >= unknownKidCooldown) {
      _lastUnknownKidRefresh = now;
      return true;
    }
    return false;
  }

  /// Coalesces concurrent refreshes into a single in-flight HTTP fetch.
  Future<void> _refreshOnce() {
    final existing = _inFlight;
    if (existing != null) return existing;
    final future = _refresh();
    _inFlight = future;
    return future.whenComplete(() => _inFlight = null);
  }

  /// Fetches, validates, and installs a new JWKS snapshot.
  ///
  /// Throws [BadCredentialsException] on transport failure, timeout, non-200
  /// status, malformed structure, or a document containing no signing keys.
  /// The existing cache is left untouched on failure, and callers fail closed.
  Future<void> _refresh() async {
    final http.Response response;
    try {
      response = await _httpClient
          .get(jwksUri, headers: {'If-None-Match': ?_etag})
          .timeout(fetchTimeout);
    } on TimeoutException catch (error) {
      _nextRefreshAttempt = DateTime.now().add(refreshBackoff);
      throw BadCredentialsException('Timed out fetching JWKS document', error);
    } catch (error) {
      _nextRefreshAttempt = DateTime.now().add(refreshBackoff);
      throw BadCredentialsException('Failed to fetch JWKS document', error);
    }

    if (response.statusCode == 304) {
      _lastFetched = DateTime.now();
      _nextRefreshAttempt = null;
      return;
    }
    if (response.statusCode != 200) {
      _nextRefreshAttempt = DateTime.now().add(refreshBackoff);
      throw BadCredentialsException('JWKS endpoint returned ${response.statusCode}');
    }

    final List<Jwk> keys;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['keys'] is! List) {
        throw BadCredentialsException('Malformed JWKS document');
      }
      keys = _usableKeys(decoded);
    } on BadCredentialsException {
      _nextRefreshAttempt = DateTime.now().add(refreshBackoff);
      rethrow;
    } catch (error) {
      _nextRefreshAttempt = DateTime.now().add(refreshBackoff);
      throw BadCredentialsException('Malformed JWKS document', error);
    }

    if (keys.isEmpty) {
      _nextRefreshAttempt = DateTime.now().add(refreshBackoff);
      throw BadCredentialsException('JWKS document has no signing keys');
    }

    final byKid = <String, List<Jwk>>{};
    for (final key in keys) {
      byKid.putIfAbsent(key.obtainKid()!, () => []).add(key);
    }
    _cachedKeys = List.unmodifiable(keys);
    _keysByKid = {
      for (final entry in byKid.entries) entry.key: List.unmodifiable(entry.value),
    };
    _etag = response.headers['etag'];
    _maxAge = _parseMaxAge(response.headers['cache-control']);
    _lastFetched = DateTime.now();
    _nextRefreshAttempt = null;
  }

  /// Filters a decoded JWKS document down to usable signing keys.
  List<Jwk> _usableKeys(Map<String, dynamic> document) {
    final keys = <Jwk>[];
    for (final entry in document['keys'] as List) {
      if (entry is! Map) continue;
      final use = entry['use'];
      if (use != null && use != 'sig') continue;
      final kty = entry['kty'];
      if (kty != 'RSA' && kty != 'EC' && kty != 'oct' && kty != 'OKP') continue;
      final kid = entry['kid'];
      if (kid is! String || kid.isEmpty) continue;
      final jwk = Jwk.fromJson(Map<String, Object?>.from(entry));
      if (!jwk.isUsable()) continue;
      keys.add(jwk);
    }
    return keys;
  }

  /// Parses `max-age` seconds from a `Cache-Control` header.
  Duration? _parseMaxAge(String? header) {
    if (header == null) return null;
    final match = RegExp(r'max-age\s*=\s*(\d+)', caseSensitive: false).firstMatch(header);
    final seconds = match == null ? null : int.tryParse(match.group(1)!);
    return seconds == null ? null : Duration(seconds: seconds);
  }

  /// Selects candidates for [keyId], or every cached key when it is `null`.
  ///
  /// Returning every candidate for a token without a `kid` lets a rotation
  /// overlap succeed without guessing which key is current; each candidate is
  /// still filtered by the decoder before use.
  List<Jwk> _select(String? keyId) {
    if (keyId != null) return _keysByKid[keyId] ?? const [];
    return _cachedKeys;
  }
}

/// {@template static_jwk_set_source}
/// In-memory [JwkSetSource] backed by a fixed map of `kid` to [Jwk].
///
/// Useful for pinned keys, local development, and deterministic tests. There
/// is no refresh path: a missing `kid` yields an empty list, which the decoder
/// treats as a failed verification.
///
/// ### Example
/// ```dart
/// final source = StaticJwkSetSource({
///   'key-1': Jwk.fromJson(rsaJwkJson),
/// });
/// ```
/// {@endtemplate}
final class StaticJwkSetSource implements JwkSetSource {
  final Map<String, Jwk> _keys;

  /// {@macro static_jwk_set_source}
  StaticJwkSetSource(Map<String, Jwk> keys) : _keys = Map.unmodifiable(keys);

  @override
  Future<List<Jwk>> resolveKeys(String? keyId) async {
    if (keyId == null) return List.unmodifiable(_keys.values);
    return List.unmodifiable(_keys.entries.where((entry) => entry.key == keyId).map((entry) => entry.value));
  }

  @override
  Future<Jwk?> resolveKey(String? keyId) async {
    if (keyId != null) return _keys[keyId];
    return _keys.values.isEmpty ? null : _keys.values.first;
  }
}
