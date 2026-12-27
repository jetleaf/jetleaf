import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_security/oauth2.dart';

/// {@template oauth2_authorization_request_repository}
/// Storage for the authorization request that is pending while the user is at
/// the provider.
///
/// The authorization-code flow is two requests: one that redirects the user
/// agent to the provider and one that receives the callback carrying `code` and
/// `state`. The request built for the first must survive until the second, so
/// this repository is the short-lived memory of the flow.
///
/// The `state` value is the key. It is an opaque anti-CSRF value that the
/// provider echoes back, so the callback looks up exactly the request it
/// started and nothing else. A repository must remove an entry when it is read
/// for the callback: a state that can be replayed is a state that no longer
/// protects against a forged callback.
///
/// ### Contract and invariants
/// - [save] replaces any entry with the same [OAuth2AuthorizationRequest.state].
/// - [load] returns `null` for an unknown state and never removes the entry.
/// - [remove] returns the entry and deletes it in one step, so a second call
///   with the same state returns `null`.
/// - Implementations shared by several users must key by the opaque state only
///   and must not leak one user's entry to another.
///
/// ### See also
/// - [HttpSessionOAuth2AuthorizationRequestRepository] - the default.
/// {@endtemplate}
abstract interface class OAuth2AuthorizationRequestRepository {
  /// {@template oauth2_authorization_request_repository.save}
  /// Stores [authorizationRequest] for the callback that carries its state.
  ///
  /// ### Parameters
  /// - [authorizationRequest] - the request built before the redirect.
  /// - [request] - the current HTTP request, used to reach request-scoped
  ///   storage such as the session.
  /// {@endtemplate}
  Future<void> save(OAuth2AuthorizationRequest authorizationRequest, ServerHttpRequest request);

  /// {@template oauth2_authorization_request_repository.load}
  /// Reads the request stored for [state] without removing it.
  ///
  /// ### Parameters
  /// - [state] - the `state` value echoed by the provider.
  /// - [request] - the current HTTP request.
  ///
  /// ### Returns
  /// The stored request, or `null` when the state is unknown.
  /// {@endtemplate}
  Future<OAuth2AuthorizationRequest?> load(String state, ServerHttpRequest request);

  /// {@template oauth2_authorization_request_repository.remove}
  /// Reads and removes the request stored for [state].
  ///
  /// The callback filter uses this method instead of [load] so a replayed
  /// `state` is rejected the second time.
  ///
  /// ### Parameters
  /// - [state] - the `state` value echoed by the provider.
  /// - [request] - the current HTTP request.
  ///
  /// ### Returns
  /// The stored request, or `null` when the state is unknown or already used.
  /// {@endtemplate}
  Future<OAuth2AuthorizationRequest?> remove(String state, ServerHttpRequest request);
}

/// {@template http_session_oauth2_authorization_request_repository}
/// [OAuth2AuthorizationRequestRepository] backed by the HTTP session.
///
/// Pending requests are kept in one map under [sessionAttributeName], keyed by
/// their `state`. The map is replaced, not mutated, on every write so a session
/// implementation that shares the stored object between requests still
/// observes the latest value.
///
/// ### Behavior
/// - [save] asks for a session with `create` enabled when
///   [allowSessionCreation] is `true`.
/// - [load] and [remove] never create a session; without one they answer
///   `null`.
/// - Removing the last pending request removes the session attribute instead of
///   leaving an empty map behind.
///
/// ### Notes
/// The session is in-process object storage: the values are kept as live Dart
/// objects and are not serialized. A deployment with several processes needs a
/// shared implementation of the contract instead.
///
/// ### See also
/// - [OAuth2AuthorizationRequestRepository] - the contract.
/// {@endtemplate}
final class HttpSessionOAuth2AuthorizationRequestRepository implements OAuth2AuthorizationRequestRepository {
  /// Default session attribute holding the pending requests.
  static const String DEFAULT_SESSION_ATTRIBUTE_NAME = 'JETLEAF_OAUTH2_AUTHORIZATION_REQUEST';

  /// Session attribute holding the pending requests.
  final String sessionAttributeName;

  /// Whether [save] may create a session when the request has none.
  final bool allowSessionCreation;

  /// {@macro http_session_oauth2_authorization_request_repository}
  ///
  /// ### Parameters
  /// - [sessionAttributeName] - the attribute key; defaults to
  ///   [DEFAULT_SESSION_ATTRIBUTE_NAME].
  /// - [allowSessionCreation] - whether saving may create a session; defaults
  ///   to `true`.
  const HttpSessionOAuth2AuthorizationRequestRepository({
    this.sessionAttributeName = DEFAULT_SESSION_ATTRIBUTE_NAME,
    this.allowSessionCreation = true,
  });

  /// Reads the pending map from [request], treating any other value as empty.
  Map<String, OAuth2AuthorizationRequest> _read(ServerHttpRequest request) {
    final stored = request.getSession(false)?.getAttribute(sessionAttributeName);
    if (stored is Map<String, OAuth2AuthorizationRequest>) return stored;
    return const {};
  }

  /// Writes [pending] to [request]'s session, or clears the attribute when it
  /// is empty.
  void _write(
    ServerHttpRequest request,
    Map<String, OAuth2AuthorizationRequest> pending, {
    required bool create,
  }) {
    final session = request.getSession(create);
    if (session == null) return;
    if (pending.isEmpty) {
      session.removeAttribute(sessionAttributeName);
    } else {
      session.setAttribute(
        sessionAttributeName,
        Map<String, OAuth2AuthorizationRequest>.unmodifiable(pending),
      );
    }
  }

  @override
  Future<void> save(OAuth2AuthorizationRequest authorizationRequest, ServerHttpRequest request) async {
    final pending = {..._read(request), authorizationRequest.state: authorizationRequest};
    _write(request, pending, create: allowSessionCreation);
  }

  @override
  Future<OAuth2AuthorizationRequest?> load(String state, ServerHttpRequest request) async => _read(request)[state];

  @override
  Future<OAuth2AuthorizationRequest?> remove(String state, ServerHttpRequest request) async {
    final pending = _read(request);
    final removed = pending[state];
    if (removed == null) return null;
    final remaining = {...pending}..remove(state);
    _write(request, remaining, create: false);
    return removed;
  }
}
