import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './oauth2_client_registration.dart';

/// {@template oauth2_access_token}
/// A bearer access token obtained from a token endpoint.
///
/// The token is a credential: [tokenValue] is excluded from equality and
/// hashing, while its non-secret metadata ([tokenType], [issuedAt],
/// [expiresAt] and [scopes]) is compared. [expiresAt] is `null` when the
/// authorization server omitted `expires_in`, which means the token has no
/// advertised lifetime and [isExpired] can never prove it stale.
///
/// ### See also
/// - [OAuth2AuthorizedClient] — bundles this token with its registration.
/// - [OAuth2TokenResponse] — the wire response this is built from.
/// {@endtemplate}
final class OAuth2AccessToken with EqualsAndHashCode {
  /// The raw token string sent as the bearer credential.
  final String tokenValue;

  /// Token type from the response, normally `Bearer`.
  final String tokenType;

  /// Instant the token was issued, in UTC.
  final DateTime issuedAt;

  /// Expiry instant derived from `expires_in`, or `null` when not advertised.
  final DateTime? expiresAt;

  /// Scopes granted with the token, stored unmodifiable.
  final Set<String> scopes;

  /// {@macro oauth2_access_token}
  ///
  /// ### Parameters
  /// - [tokenValue] — the raw token.
  /// - [tokenType] — the token type; defaults to `Bearer`.
  /// - [issuedAt] — issue instant; defaults to the current UTC time.
  /// - [expiresAt] — advertised expiry, if any.
  /// - [scopes] — granted scopes; stored unmodifiable.
  OAuth2AccessToken({
    required this.tokenValue,
    this.tokenType = 'Bearer',
    DateTime? issuedAt,
    this.expiresAt,
    Set<String> scopes = const {},
  })  : issuedAt = issuedAt ?? DateTime.now().toUtc(),
        scopes = Set.unmodifiable(scopes);

  /// {@template oauth2_access_token.is_expired}
  /// Whether the token is expired at [now] plus [clockSkew].
  ///
  /// A token without [expiresAt] is never reported expired, because absence of
  /// a lifetime is not proof of expiry; callers that require a lifetime must
  /// check [expiresAt] themselves.
  ///
  /// ### Parameters
  /// - [now] — reference instant; defaults to the current UTC time.
  /// - [clockSkew] — tolerance subtracted from [now], defaulting to zero.
  ///
  /// ### Returns
  /// `true` only when [expiresAt] is not after `now - clockSkew`.
  /// {@endtemplate}
  bool isExpired({DateTime? now, Duration clockSkew = Duration.zero}) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    return !expiry.isAfter((now ?? DateTime.now().toUtc()).subtract(clockSkew));
  }

  /// Whether the token is still usable at [now].
  ///
  /// Negation of [isExpired] with the same [clockSkew].
  bool isValid({DateTime? now, Duration clockSkew = Duration.zero}) =>
      !isExpired(now: now, clockSkew: clockSkew);

  /// Contributes the non-secret metadata to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        tokenType,
        issuedAt,
        expiresAt,
        scopes,
      ];
}

/// {@template oauth2_refresh_token}
/// A refresh token that can redeem a new access token.
///
/// Like [OAuth2AccessToken], the raw [tokenValue] is a credential and is
/// excluded from equality. Refresh tokens are long-lived and rotating: a
/// server may return a new one on each refresh, in which case callers must
/// replace the stored value.
///
/// ### See also
/// - [OAuth2AuthorizedClient] — stores the refresh token beside the access
///   token.
/// {@endtemplate}
final class OAuth2RefreshToken with EqualsAndHashCode {
  /// The raw refresh token string.
  final String tokenValue;

  /// Instant the token was received, in UTC.
  final DateTime issuedAt;

  /// {@macro oauth2_refresh_token}
  ///
  /// ### Parameters
  /// - [tokenValue] — the raw token.
  /// - [issuedAt] — receive instant; defaults to the current UTC time.
  OAuth2RefreshToken({required this.tokenValue, DateTime? issuedAt})
      : issuedAt = issuedAt ?? DateTime.now().toUtc();

  /// Contributes the non-secret metadata to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, issuedAt];
}

/// {@template oauth2_authorized_client}
/// The authorized state of one client registration for one principal.
///
/// [registration] supplies the provider endpoints and client identity,
/// [principalName] identifies the user, and the tokens carry the credentials
/// gained from the authorization server. Instances are immutable; refreshing
/// produces a new one through [withTokens].
///
/// ### See also
/// - [OAuth2AuthorizedClientRepository] — persistence contract.
///
/// ### Example
/// ```dart
/// final authorized = OAuth2AuthorizedClient(
///   registration: registration,
///   principalName: 'alice',
///   accessToken: accessToken,
///   refreshToken: refreshToken,
/// );
/// ```
/// {@endtemplate}
final class OAuth2AuthorizedClient with EqualsAndHashCode {
  /// Registration this state belongs to.
  final OAuth2ClientRegistration registration;

  /// Name of the authenticated principal.
  final String principalName;

  /// The current access token.
  final OAuth2AccessToken accessToken;

  /// The refresh token, when the server issued one.
  final OAuth2RefreshToken? refreshToken;

  /// {@macro oauth2_authorized_client}
  ///
  /// ### Parameters
  /// - [registration] — client registration.
  /// - [principalName] — owning principal.
  /// - [accessToken] — current access token.
  /// - [refreshToken] — optional refresh token.
  const OAuth2AuthorizedClient({
    required this.registration,
    required this.principalName,
    required this.accessToken,
    this.refreshToken,
  });

  /// Returns a copy carrying new tokens.
  ///
  /// ### Parameters
  /// - [accessToken] and [refreshToken] — the replacement tokens.
  ///
  /// ### Returns
  /// A new instance with the same registration and principal.
  OAuth2AuthorizedClient withTokens({
    required OAuth2AccessToken accessToken,
    OAuth2RefreshToken? refreshToken,
  }) =>
      OAuth2AuthorizedClient(
        registration: registration,
        principalName: principalName,
        accessToken: accessToken,
        refreshToken: refreshToken ?? this.refreshToken,
      );

  /// Contributes all identity-defining fields to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        registration,
        principalName,
        accessToken,
        refreshToken,
      ];
}

/// {@template oauth2_authorized_client_repository}
/// Persistence contract for [OAuth2AuthorizedClient] state.
///
/// A repository is keyed by registration id and principal name. Implement it to
/// store authorized clients in an HTTP session, a database or a distributed
/// cache; the in-memory default is only suitable for tests and single-process
/// applications.
///
/// ### Contract and invariants
/// - [load] returns `null` for an unknown pair, never throws.
/// - [save] replaces any existing entry for the same pair.
/// - [remove] is idempotent.
///
/// ### See also
/// - [InMemoryOAuth2AuthorizedClientRepository] — the default.
/// {@endtemplate}
abstract interface class OAuth2AuthorizedClientRepository {
  /// {@template oauth2_authorized_client_repository.load}
  /// Loads the authorized client for [registrationId] and [principalName].
  ///
  /// ### Returns
  /// The stored client, or `null` when none exists.
  /// {@endtemplate}
  Future<OAuth2AuthorizedClient?> load(
    String registrationId,
    String principalName,
  );

  /// {@template oauth2_authorized_client_repository.save}
  /// Stores [client], replacing any previous entry for its keys.
  /// {@endtemplate}
  Future<void> save(OAuth2AuthorizedClient client);

  /// {@template oauth2_authorized_client_repository.remove}
  /// Removes the entry for [registrationId] and [principalName].
  ///
  /// Removing an unknown entry is a no-op.
  /// {@endtemplate}
  Future<void> remove(String registrationId, String principalName);
}

/// {@template in_memory_oauth2_authorized_client_repository}
/// [OAuth2AuthorizedClientRepository] backed by a map in this process.
///
/// The map is not synchronized and does not survive a restart; use it for
/// tests and single-process applications, and provide a session- or
/// database-backed implementation for anything else.
///
/// ### See also
/// - [OAuth2AuthorizedClientRepository] — the contract.
/// {@endtemplate}
final class InMemoryOAuth2AuthorizedClientRepository
    implements OAuth2AuthorizedClientRepository {
  final Map<String, OAuth2AuthorizedClient> _clients = {};

  /// Encodes the two-part key without ambiguity between registration ids and
  /// principal names.
  String _key(String registrationId, String principalName) =>
      '$registrationId\u0000$principalName';

  @override
  Future<OAuth2AuthorizedClient?> load(
    String registrationId,
    String principalName,
  ) async =>
      _clients[_key(registrationId, principalName)];

  @override
  Future<void> save(OAuth2AuthorizedClient client) async {
    _clients[_key(client.registration.registrationId, client.principalName)] =
        client;
  }

  @override
  Future<void> remove(String registrationId, String principalName) async {
    _clients.remove(_key(registrationId, principalName));
  }
}
