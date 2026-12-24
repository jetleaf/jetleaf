import 'package:jetleaf_web/jetleaf_web.dart';

import 'package:jetleaf_security/oauth2.dart';

/// {@template http_session_oauth2_authorized_client_repository}
/// [OAuth2AuthorizedClientRepository] backed by the HTTP session of one request.
///
/// After a successful callback the access and refresh tokens of the user are
/// kept as an [OAuth2AuthorizedClient]. The generic repository contract is
/// request-agnostic, so this implementation takes the request at construction
/// and reads and writes that request's session. One instance therefore serves
/// one request; create it inside the filter that handles the callback.
///
/// Entries are keyed by registration id and principal name in one map under
/// [sessionAttributeName]. The tokens are held as live objects, not serialized,
/// so a multi-process deployment needs its own implementation of the contract.
///
/// ### Behavior
/// - [load] and [remove] never create a session.
/// - [save] may create one when [allowSessionCreation] is `true`.
/// - Removing the last entry clears the session attribute.
///
/// ### See also
/// - [OAuth2AuthorizedClientRepository] - the contract.
/// - [InMemoryOAuth2AuthorizedClientRepository] - a process-local alternative.
/// {@endtemplate}
final class HttpSessionOAuth2AuthorizedClientRepository implements OAuth2AuthorizedClientRepository {
  /// Default session attribute holding authorized clients.
  static const String DEFAULT_SESSION_ATTRIBUTE_NAME = 'JETLEAF_OAUTH2_AUTHORIZED_CLIENT';

  /// Request whose session is used for storage.
  final ServerHttpRequest request;

  /// Session attribute holding authorized clients.
  final String sessionAttributeName;

  /// Whether [save] may create a session when the request has none.
  final bool allowSessionCreation;

  /// {@macro http_session_oauth2_authorized_client_repository}
  ///
  /// ### Parameters
  /// - [request] - the request whose session is read and written.
  /// - [sessionAttributeName] - the attribute key; defaults to
  ///   [DEFAULT_SESSION_ATTRIBUTE_NAME].
  /// - [allowSessionCreation] - whether saving may create a session; defaults
  ///   to `true`.
  HttpSessionOAuth2AuthorizedClientRepository(
    this.request, {
    this.sessionAttributeName = DEFAULT_SESSION_ATTRIBUTE_NAME,
    this.allowSessionCreation = true,
  });

  /// Encodes the two-part key without ambiguity between its parts.
  static String _key(String registrationId, String principalName) => '$registrationId\u0000$principalName';

  Map<String, OAuth2AuthorizedClient> _read() {
    final stored = request.getSession(false)?.getAttribute(sessionAttributeName);
    if (stored is Map<String, OAuth2AuthorizedClient>) return stored;
    return const {};
  }

  void _write(Map<String, OAuth2AuthorizedClient> clients, {required bool create}) {
    final session = request.getSession(create);
    if (session == null) return;
    if (clients.isEmpty) {
      session.removeAttribute(sessionAttributeName);
    } else {
      session.setAttribute(
        sessionAttributeName,
        Map<String, OAuth2AuthorizedClient>.unmodifiable(clients),
      );
    }
  }

  @override
  Future<OAuth2AuthorizedClient?> load(
    String registrationId,
    String principalName,
  ) async => _read()[_key(registrationId, principalName)];

  @override
  Future<void> save(OAuth2AuthorizedClient client) async {
    final clients = {
      ..._read(),
      _key(client.registration.registrationId, client.principalName): client,
    };
    _write(clients, create: allowSessionCreation);
  }

  @override
  Future<void> remove(String registrationId, String principalName) async {
    final key = _key(registrationId, principalName);
    final clients = _read();
    if (!clients.containsKey(key)) return;
    _write({...clients}..remove(key), create: false);
  }
}
