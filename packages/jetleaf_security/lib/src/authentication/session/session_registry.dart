import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template session_information}
/// A record describing one session belonging to a principal.
///
/// SessionInformation holds the identifier, owner, last-request timestamp, and
/// expiry state needed for session tracking and concurrency control.
///
/// ### Contract and invariants
/// - [sessionId] and [principal] are fixed at construction.
/// - [lastRequest] starts at the current UTC time and is updated by [touch].
/// - Expiry is one-way: once [expire] is called, [isExpired] remains `true`.
///
/// ### Example
/// ```dart
/// final info = SessionInformation('abc123', 'alice');
/// info.touch();
/// print(info.isExpired()); // false
/// info.expire();
/// print(info.isExpired()); // true
/// ```
///
/// ### See also
/// - [SessionRegistry]
/// {@endtemplate}
final class SessionInformation with EqualsAndHashCode {
  /// Session id.
  final String sessionId;

  /// Principal the session belongs to.
  final Object principal;

  /// Time of the most recent request using this session.
  DateTime lastRequest;

  /// {@template session_information._expired}
  /// Backing flag for [isExpired].
  ///
  /// It is initialised to `false` and can only ever transition to `true`.
  /// {@endtemplate}
  bool _expired = false;

  /// {@macro session_information}
  SessionInformation(this.sessionId, this.principal)
    : lastRequest = DateTime.now().toUtc();

  /// Whether this session has been explicitly expired.
  bool isExpired() => _expired;

  /// Marks the session as expired.
  ///
  /// This operation is irreversible for the instance.
  void expire() => _expired = true;

  /// Refreshes the last-request timestamp to the current UTC time.
  void touch() => lastRequest = DateTime.now().toUtc();

  @override
  String toString() => 'SessionInformation(sessionId: $sessionId, expired: $_expired)';

  /// Contributes the stable session identity to equality and hashing.
  ///
  /// The mutable [lastRequest] timestamp is excluded.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, sessionId, principal, isExpired()];
}

/// {@template session_registry}
/// Contract for tracking the sessions that belong to each principal.
///
/// The registry is the hook through which concurrency control, maximum-session
/// limits, and forced logout are added without changing the public
/// authentication API. Implementations store [SessionInformation] records keyed
/// by session identifier and support lookup by identifier or by owner.
///
/// ### Contract and invariants
/// - Registering the same session id again replaces its previous record.
/// - Lookup by an unknown session id returns `null`.
/// - Expired records are pruned opportunistically on [registerNewSession],
///   [obtainSessionInformation] and [obtainAllSessions] (unless expired records were
///   explicitly requested); [pruneExpired] does it on demand.
/// - When [maxSessions] is set, registering beyond the limit evicts the record
///   with the oldest [SessionInformation.lastRequest].
/// - Implementations are mutable and intended to be shared by the components
///   that create and destroy sessions.
///
/// ### Thread safety
/// This contract is not thread-safe. Dart runs each isolate on one event loop,
/// so operations are atomic with respect to each other within an isolate as
/// long as callers do not interleave an operation with an `await`; the
/// implementations here have no asynchronous gaps. Multiple isolates, or
/// external threads embedding the VM, do not share an instance's memory, and
/// callers coordinating across them must provide their own synchronisation.
///
/// ### Example
/// ```dart
/// final registry = SessionRegistry();
/// registry.registerNewSession('abc123', 'alice');
///
/// final sessions = registry.obtainAllSessions('alice');
/// print(sessions.single.sessionId); // abc123
/// ```
///
/// ### See also
/// - [SessionInformation]
/// - [InMemorySessionRegistry]
/// - `RegisterSessionAuthenticationStrategy`
/// - `ConcurrentSessionControlAuthenticationStrategy`
/// {@endtemplate}
abstract interface class SessionRegistry {
  /// Creates the default in-memory registry.
  ///
  /// ### Parameters
  /// - [maxSessions]: maximum number of records to keep, or `null` for no
  ///   limit. A value of zero or less is treated as no limit.
  ///
  /// ### Returns
  /// An [InMemorySessionRegistry] with the supplied limit.
  factory SessionRegistry({int? maxSessions}) = InMemorySessionRegistry;

  /// Optional cap on tracked sessions; `null` means no limit.
  ///
  /// When the cap is reached, [registerNewSession] evicts the record whose
  /// [SessionInformation.lastRequest] is oldest.
  int? obtainMaxSessions();

  /// Registers a newly created session for [principal].
  ///
  /// Expired records are pruned first. If a session with the same [sessionId]
  /// already exists, its record is replaced with a fresh, unexpired one. When
  /// [maxSessions] is set and the registry is full, the record with the oldest
  /// [SessionInformation.lastRequest] is evicted before the new one is added.
  ///
  /// ### Parameters
  /// - [sessionId] — the identifier of the new session.
  /// - [principal] — the identity the session belongs to.
  ///
  /// ### Returns
  /// The newly created [SessionInformation] record.
  SessionInformation registerNewSession(String sessionId, Object principal);

  /// Returns the information recorded for [sessionId], if it is tracked.
  ///
  /// An expired record is removed and reported as absent.
  ///
  /// ### Parameters
  /// - [sessionId] — the identifier to look up.
  ///
  /// ### Returns
  /// The matching [SessionInformation], or `null` when the session is unknown,
  /// expired or has been removed.
  SessionInformation? obtainSessionInformation(String sessionId);

  /// Stops tracking [sessionId].
  ///
  /// ### Parameters
  /// - [sessionId] — the identifier to forget. Unknown identifiers are ignored.
  void removeSessionInformation(String sessionId);

  /// Removes every expired record from the registry.
  ///
  /// Expiry is explicit ([SessionInformation.expire]); the registry does not
  /// infer it from elapsed time.
  ///
  /// ### Returns
  /// The number of records removed.
  int pruneExpired();

  /// Returns all sessions belonging to [principal].
  ///
  /// ### Parameters
  /// - [principal] — the identity whose sessions should be collected.
  /// - [includeExpired] — whether expired records should be included; defaults
  ///   to `false`. When `false`, expired records are pruned as a side effect.
  ///
  /// ### Returns
  /// A new list of matching [SessionInformation] records.
  List<SessionInformation> obtainAllSessions(Object principal, {bool includeExpired = false});
}

/// {@template in_memory_session_registry}
/// The default [SessionRegistry], keeping every record in one map.
///
/// It is suitable for a single process: records live as long as the instance
/// and are lost on restart. Applications needing shared state across nodes
/// implement [SessionRegistry] over their own store and publish it as a shared
/// object.
///
/// ### Contract and invariants
/// - Registering the same session id again replaces its previous record.
/// - Expired records are pruned lazily, as described by [SessionRegistry].
/// - Instances are mutable and not thread-safe across isolates.
///
/// ### Example
/// ```dart
/// final registry = InMemorySessionRegistry(maxSessions: 2);
/// registry.registerNewSession('abc123', 'alice');
/// ```
///
/// ### See also
/// - [SessionRegistry]
/// {@endtemplate}
final class InMemorySessionRegistry implements SessionRegistry {
  /// {@template in_memory_session_registry._sessions}
  /// Session records keyed by session identifier.
  /// {@endtemplate}
  final Map<String, SessionInformation> _sessions = {};

  final int? maxSessions;
  @override
  int? obtainMaxSessions() => maxSessions;

  /// {@macro in_memory_session_registry}
  ///
  /// ### Parameters
  /// - [maxSessions]: maximum number of records to keep, or `null` for no
  ///   limit. A value of zero or less is treated as no limit.
  InMemorySessionRegistry({this.maxSessions});

  @override
  SessionInformation registerNewSession(String sessionId, Object principal) {
    pruneExpired();

    final limit = maxSessions;
    if (limit != null && limit > 0 && _sessions.length >= limit && !_sessions.containsKey(sessionId)) {
      _evictOldest();
    }

    final information = SessionInformation(sessionId, principal);
    _sessions[sessionId] = information;
    return information;
  }

  @override
  SessionInformation? obtainSessionInformation(String sessionId) {
    final information = _sessions[sessionId];
    if (information != null && information.isExpired()) {
      _sessions.remove(sessionId);
      return null;
    }
    return information;
  }

  @override
  void removeSessionInformation(String sessionId) => _sessions.remove(sessionId);

  @override
  int pruneExpired() {
    final expired = _sessions.entries.where((entry) => entry.value.isExpired()).map((entry) => entry.key).toList();
    for (final id in expired) {
      _sessions.remove(id);
    }
    return expired.length;
  }

  @override
  List<SessionInformation> obtainAllSessions(Object principal, {
    bool includeExpired = false,
  }) {
    if (!includeExpired) pruneExpired();

    return _sessions.values
        .where((info) => info.principal == principal && (includeExpired || !info.isExpired()))
        .toList();
  }

  /// Removes the tracked record with the oldest last-request timestamp.
  void _evictOldest() {
    String? oldestKey;
    DateTime? oldest;
    for (final entry in _sessions.entries) {
      if (oldest == null || entry.value.lastRequest.isBefore(oldest)) {
        oldest = entry.value.lastRequest;
        oldestKey = entry.key;
      }
    }
    if (oldestKey != null) _sessions.remove(oldestKey);
  }
}
