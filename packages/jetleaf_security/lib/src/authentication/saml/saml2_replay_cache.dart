/// {@template saml2_replay_cache}
/// Remembers assertion ids that have already been accepted.
///
/// A SAML assertion is a bearer credential and stays valid until its
/// `NotOnOrAfter`. Without replay detection the same signed response could be
/// replayed for that whole window. The cache is the seam for that check: an
/// implementation records an id together with the instant after which it can
/// be forgotten.
///
/// ### Contract and invariants
/// - [contains] returns `true` for an id that was added and has not expired.
/// - [add] is idempotent for the same id.
/// - An entry may be dropped once its expiry has passed.
/// - Implementations must decide atomically in a single isolate; for multiple
///   isolates or processes use a shared store.
///
/// ### See Also
/// - [InMemorySaml2ReplayCache] — the default in-memory implementation.
/// {@endtemplate}
abstract interface class Saml2ReplayCache {
  /// {@template saml2_replay_cache.contains}
  /// Whether [assertionId] was seen and has not expired.
  /// {@endtemplate}
  bool contains(String assertionId);

  /// {@template saml2_replay_cache.add}
  /// Records [assertionId] until [expiresAt].
  ///
  /// ### Parameters
  /// - [assertionId] — the assertion id.
  /// - [expiresAt] — the instant after which the entry may be removed.
  /// {@endtemplate}
  void add(String assertionId, DateTime expiresAt);

  /// {@template saml2_replay_cache.remove_expired}
  /// Drops every entry whose expiry is at or before the current instant.
  /// {@endtemplate}
  void removeExpired();
}

/// {@template in_memory_saml2_replay_cache}
/// [Saml2ReplayCache] kept in a map for the lifetime of the process.
///
/// It is correct for a single-isolate server. A deployment with several
/// isolates, instances or a restart between the two uses of one assertion needs
/// a shared store such as a database or cache server.
///
/// ### Example
/// ```dart
/// final cache = InMemorySaml2ReplayCache();
/// if (cache.contains(assertion.id)) {
///   throw Saml2AuthenticationException('replay');
/// }
/// cache.add(assertion.id, assertion.notOnOrAfter ?? DateTime.now().toUtc());
/// ```
///
/// ### See Also
/// - [Saml2ReplayCache] — the contract.
/// {@endtemplate}
final class InMemorySaml2ReplayCache implements Saml2ReplayCache {
  final Map<String, DateTime> _entries = {};
  final DateTime Function() _clock;

  /// {@macro in_memory_saml2_replay_cache}
  ///
  /// ### Parameters
  /// - [clock] — time source, for tests; defaults to [DateTime.now].
  InMemorySaml2ReplayCache({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  @override
  bool contains(String assertionId) {
    final expiry = _entries[assertionId];
    if (expiry == null) return false;
    if (!_clock().toUtc().isBefore(expiry)) {
      _entries.remove(assertionId);
      return false;
    }
    return true;
  }

  @override
  void add(String assertionId, DateTime expiresAt) {
    _entries[assertionId] = expiresAt.toUtc();
  }

  @override
  void removeExpired() {
    final now = _clock().toUtc();
    _entries.removeWhere((_, expiry) => !now.isBefore(expiry));
  }
}
