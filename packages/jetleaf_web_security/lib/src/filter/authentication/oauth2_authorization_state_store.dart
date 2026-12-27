import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_security/oauth2.dart';

/// {@template http_session_oauth2_authorization_state_store}
/// [OAuth2AuthorizationStateStore] backed by the HTTP session of one request.
///
/// The authorization request builder saves an [OAuth2AuthorizationState] before
/// the redirect: it carries the PKCE verifier and the OIDC nonce that must be
/// reused when the callback redeems the code. Keeping that record in the same
/// session as the pending request means the two halves of the flow expire and
/// travel together, and a callback from another browser cannot read them.
///
/// An instance is bound to one [ServerHttpRequest] and is created per request:
/// the redirect filter creates one to save, the callback filter creates another
/// over the callback request to consume. Reusing one instance across requests
/// would read the wrong session.
///
/// ### Behavior
/// - [save] prunes expired entries and then stores the new state.
/// - [consume] removes the entry first and reports `null` for an expired one,
///   so an expired state cannot be retried.
/// - A request without a session reads nothing; [save] creates one only when
///   [allowSessionCreation] is `true`.
///
/// ### See also
/// - [OAuth2AuthorizationStateStore] - the contract.
/// - [InMemoryOAuth2AuthorizationStateStore] - a process-local alternative.
/// {@endtemplate}
final class HttpSessionOAuth2AuthorizationStateStore implements OAuth2AuthorizationStateStore {
  /// Default session attribute holding the pending states.
  static const String DEFAULT_SESSION_ATTRIBUTE_NAME = 'JETLEAF_OAUTH2_AUTHORIZATION_STATE';

  /// Request whose session is used for storage.
  final ServerHttpRequest request;

  /// Session attribute holding the pending states.
  final String sessionAttributeName;

  /// Whether [save] may create a session when the request has none.
  final bool allowSessionCreation;

  /// {@macro http_session_oauth2_authorization_state_store}
  ///
  /// ### Parameters
  /// - [request] - the request whose session is read and written.
  /// - [sessionAttributeName] - the attribute key; defaults to
  ///   [DEFAULT_SESSION_ATTRIBUTE_NAME].
  /// - [allowSessionCreation] - whether saving may create a session; defaults
  ///   to `true`.
  HttpSessionOAuth2AuthorizationStateStore(
    this.request, {
    this.sessionAttributeName = DEFAULT_SESSION_ATTRIBUTE_NAME,
    this.allowSessionCreation = true,
  });

  Map<String, OAuth2AuthorizationState> _read() {
    final stored = request.getSession(false)?.getAttribute(sessionAttributeName);
    if (stored is Map<String, OAuth2AuthorizationState>) return stored;
    return const {};
  }

  void _write(Map<String, OAuth2AuthorizationState> pending, {required bool create}) {
    final session = request.getSession(create);
    if (session == null) return;
    if (pending.isEmpty) {
      session.removeAttribute(sessionAttributeName);
    } else {
      session.setAttribute(
        sessionAttributeName,
        Map<String, OAuth2AuthorizationState>.unmodifiable(pending),
      );
    }
  }

  @override
  Future<void> save(OAuth2AuthorizationState state) async {
    final now = DateTime.now().toUtc();
    final pending = {
      for (final entry in _read().entries)
        if (!entry.value.isExpired(now: now)) entry.key: entry.value,
      state.state: state,
    };
    _write(pending, create: allowSessionCreation);
  }

  @override
  Future<OAuth2AuthorizationState?> consume(String stateValue) async {
    final pending = _read();
    final state = pending[stateValue];
    if (state == null) return null;
    _write({...pending}..remove(stateValue), create: false);
    return state.isExpired() ? null : state;
  }
}
