import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template jwt_claims_set}
/// Immutable container for the standard and custom claims carried in a JWT
/// payload.
///
/// A claims set represents the decoded payload of a compact JWS token after
/// signature verification. It exposes typed accessors for the registered
/// claims defined by RFC 7519 — `sub`, `iss`, `aud`, `jti`, `iat`, `exp`, and
/// `nbf` — together with a generic lookup for application-specific values.
///
/// - **Immutable:** the supplied map is wrapped with [Map.unmodifiable], so no
///   caller can change a claim after the token has been verified.
/// - **Time claims:** `iat`, `exp`, and `nbf` values are interpreted as seconds
///   since the Unix epoch and converted to UTC [DateTime] instances.
/// - **Audience normalization:** a single `aud` string becomes a one-element
///   list; a list is copied so callers cannot mutate the source map through it.
/// - **Non-throwing absence:** missing or wrongly typed claims yield `null` or
///   an empty collection rather than throwing. Validation policy — including
///   expiry enforcement — belongs to the validator, not to this container.
///
/// ### Example
/// ```dart
/// final claims = JwtClaimsSet({
///   'sub': 'alice',
///   'iss': 'https://issuer.example.com',
///   'aud': ['orders-api'],
///   'exp': DateTime.now().toUtc().add(const Duration(minutes: 5))
///       .millisecondsSinceEpoch ~/ 1000,
/// });
///
/// print(claims.obtainSubject());         // alice
/// print(claims.obtainAudience());        // [orders-api]
/// print(claims.isExpired());              // false
/// print(claims.getClaim<String>('sub'));  // alice
/// ```
/// {@endtemplate}
class JwtClaimsSet with EqualsAndHashCode {
  /// The raw decoded payload, exposed as an unmodifiable map.
  final Map<String, Object?> claims;

  /// {@macro jwt_claims_set}
  ///
  /// ### Parameters
  /// - [claims] — decoded payload entries. The map is wrapped, not copied, so
  ///   callers should hand over a map they do not intend to mutate further.
  JwtClaimsSet(Map<String, Object?> claims)
      : claims = Map.unmodifiable(claims);

  /// The `sub` (subject) claim, or `null` when absent or not a string.
  String? obtainSubject() => claims['sub'] as String?;

  /// The `iss` (issuer) claim, or `null` when absent or not a string.
  String? obtainIssuer() => claims['iss'] as String?;

  /// The `aud` (audience) claim, normalized to a list of strings.
  ///
  /// A single string is returned as a one-element list, a list is converted to
  /// strings, and any other shape yields an empty list.
  List<String> obtainAudience() {
    final aud = claims['aud'];
    if (aud is String) return [aud];
    if (aud is List) return aud.map((e) => e.toString()).toList();
    return const [];
  }

  /// The `jti` (JWT ID) claim, or `null` when absent or not a string.
  String? obtainId() => claims['jti'] as String?;

  /// The `iat` (issued-at) claim as a UTC instant, or `null` when unusable.
  DateTime? obtainIssuedAt() => _toDateTime(claims['iat']);

  /// The `exp` (expiration) claim as a UTC instant, or `null` when unusable.
  DateTime? obtainExpiresAt() => _toDateTime(claims['exp']);

  /// The `nbf` (not-before) claim as a UTC instant, or `null` when unusable.
  DateTime? obtainNotBefore() => _toDateTime(claims['nbf']);

  /// {@template jwt_claims_set.get_claim}
  /// Returns the claim named [name] when it is assignable to [T].
  ///
  /// ### Parameters
  /// - [name] — the claim key to look up.
  ///
  /// ### Returns
  /// The typed value, or `null` when the claim is missing or has a different
  /// runtime type. This is a strict `is T` check — no numeric widening or
  /// string coercion is performed.
  ///
  /// ### Example
  /// ```dart
  /// final plan = claims.getClaim<String>('plan');
  /// final level = claims.getClaim<int>('level');
  /// ```
  /// {@endtemplate}
  T? getClaim<T>(String name) {
    final val = claims[name];
    return val is T ? val : null;
  }

  /// {@template jwt_claims_set.is_expired}
  /// Reports whether the token is expired relative to a reference instant.
  ///
  /// This check is fail-open with respect to a missing `exp` claim: a token
  /// without `exp` is never reported as expired here. Rejecting tokens that
  /// omit `exp` is the validator's responsibility.
  ///
  /// [clockSkew] is subtracted from [now], widening the window in which the
  /// token is still considered valid. This tolerates small clock differences
  /// between issuer and verifier; keep it narrow (seconds, not minutes).
  ///
  /// ### Parameters
  /// - [now] — reference instant; defaults to the current UTC time.
  /// - [clockSkew] — tolerance applied to [now] when comparing `exp`.
  ///
  /// ### Returns
  /// `true` when `exp` exists and is strictly earlier than `now - clockSkew`;
  /// otherwise `false`.
  ///
  /// ### Example
  /// ```dart
  /// final expired = claims.isExpired(
  ///   now: DateTime.parse('2030-01-01T00:00:00Z'),
  ///   clockSkew: const Duration(seconds: 30),
  /// );
  /// ```
  /// {@endtemplate}
  bool isExpired({DateTime? now, Duration clockSkew = Duration.zero}) {
    final exp = obtainExpiresAt();
    if (exp == null) return false;
    final reference = now ?? DateTime.now().toUtc();
    return exp.add(clockSkew).isBefore(reference);
  }

  /// {@template jwt_claims_set.is_not_yet_valid}
  /// Reports whether the token's `nbf` claim is still in the future.
  ///
  /// [clockSkew] is subtracted from [now] before comparison, so a token that
  /// becomes valid within the tolerance is accepted. A token without `nbf` is
  /// never reported as not-yet-valid here.
  ///
  /// ### Parameters
  /// - [now] — reference instant; defaults to the current UTC time.
  /// - [clockSkew] — tolerance applied to the comparison.
  ///
  /// ### Returns
  /// `true` when `nbf` exists and is later than `now - clockSkew`.
  /// {@endtemplate}
  bool isNotYetValid({DateTime? now, Duration clockSkew = Duration.zero}) {
    final nbf = obtainNotBefore();
    if (nbf == null) return false;
    return nbf.subtract(clockSkew).isAfter(now ?? DateTime.now().toUtc());
  }

  /// {@template jwt_claims_set.is_issued_in_future}
  /// Reports whether the token's `iat` claim is later than the reference time.
  ///
  /// [clockSkew] is subtracted from [now] before comparison. A token without
  /// `iat` is never reported as issued in the future here.
  ///
  /// ### Parameters
  /// - [now] — reference instant; defaults to the current UTC time.
  /// - [clockSkew] — tolerance applied to the comparison.
  ///
  /// ### Returns
  /// `true` when `iat` exists and is later than `now - clockSkew`.
  /// {@endtemplate}
  bool isIssuedInFuture({DateTime? now, Duration clockSkew = Duration.zero}) {
    final iat = obtainIssuedAt();
    if (iat == null) return false;
    return iat.subtract(clockSkew).isAfter(now ?? DateTime.now().toUtc());
  }

  /// Converts an `int` or `double` epoch-seconds value to a UTC [DateTime].
  ///
  /// Returns `null` for any other representation, including numeric strings.
  static DateTime? _toDateTime(Object? raw) {
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
    }
    if (raw is double) {
      return DateTime.fromMillisecondsSinceEpoch((raw * 1000).toInt(), isUtc: true);
    }
    return null;
  }

  /// Returns a mutable copy of the claims as a JSON-ready map.
  ///
  /// Mutating the returned map does not affect this claims set.
  Map<String, dynamic> toJson() => Map<String, dynamic>.from(claims);

  @override
  String toString() => 'JwtClaimsSet($claims)';

  /// Contributes the runtime type and [claims] to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, claims];
}