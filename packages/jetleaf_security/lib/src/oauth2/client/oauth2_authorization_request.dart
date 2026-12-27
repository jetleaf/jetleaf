import 'dart:convert';
import 'dart:math';

import 'package:jetleaf_core/lang.dart'
    show EqualsAndHashCode, IllegalStateException;

import './oauth2_client_registration.dart';
import './pkce.dart';

/// {@template oauth2_authorization_state}
/// The server-side record kept between an authorization request and its
/// callback.
///
/// The `state` parameter is an opaque anti-CSRF value echoed by the provider.
/// To validate the callback, the application looks the echoed value up in an
/// [OAuth2AuthorizationStateStore] and compares the stored fields with the
/// request: the registration must match, the redirect URI must be the one that
/// was sent, and the PKCE verifier and OIDC nonce must be reused for the token
/// exchange and ID-token validation.
///
/// - [codeVerifier] and [nonce] are credentials: they are excluded from
///   equality and hashing and must not be logged.
/// - [isExpired] uses [timeToLive] when supplied; a state without a lifetime
///   never expires on its own, so the store must still bound its size.
///
/// ### See also
/// - [OAuth2AuthorizationStateStore] — where states are kept.
/// - [OAuth2AuthorizationRequestBuilder] — creates states.
/// {@endtemplate}
final class OAuth2AuthorizationState with EqualsAndHashCode {
  /// The opaque `state` value echoed by the provider.
  final String state;

  /// Registration the request was built for.
  final String registrationId;

  /// Redirect URI sent with the request.
  final Uri redirectUri;

  /// PKCE verifier, when the request used PKCE.
  final String? codeVerifier;

  /// OIDC nonce, when the request asked for one.
  final String? nonce;

  /// Instant the state was created, in UTC.
  final DateTime createdAt;

  /// How long the state stays valid, or `null` for no limit.
  final Duration? timeToLive;

  /// {@macro oauth2_authorization_state}
  ///
  /// ### Parameters
  /// - [state] — the opaque value.
  /// - [registrationId] and [redirectUri] — request identity.
  /// - [codeVerifier] and [nonce] — optional secrets to reuse on callback.
  /// - [createdAt] — creation instant; defaults to now in UTC.
  /// - [timeToLive] — optional validity window.
  OAuth2AuthorizationState({
    required this.state,
    required this.registrationId,
    required this.redirectUri,
    this.codeVerifier,
    this.nonce,
    DateTime? createdAt,
    this.timeToLive,
  }) : createdAt = createdAt ?? DateTime.now().toUtc();

  /// {@template oauth2_authorization_state.is_expired}
  /// Whether the state is past [timeToLive] at [now].
  ///
  /// ### Parameters
  /// - [now] — reference instant; defaults to the current UTC time.
  ///
  /// ### Returns
  /// `false` when [timeToLive] is `null`, otherwise whether
  /// `createdAt + timeToLive` is not after [now].
  /// {@endtemplate}
  bool isExpired({DateTime? now}) {
    final ttl = timeToLive;
    if (ttl == null) return false;
    return !createdAt.add(ttl).isAfter(now ?? DateTime.now().toUtc());
  }

  /// Contributes the non-secret request identity to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        state,
        registrationId,
        redirectUri,
        createdAt,
        timeToLive,
      ];
}

/// {@template oauth2_authorization_state_store}
/// Short-lived storage for [OAuth2AuthorizationState] values.
///
/// The store is the anti-CSRF and PKCE memory of the authorization flow:
/// [save] happens before the redirect, and [consume] happens exactly once on
/// the callback so a replayed `state` can never succeed.
///
/// ### Contract and invariants
/// - [consume] removes the entry even when it is expired, and returns `null`
///   for an unknown or expired state.
/// - An implementation shared by several users must not leak one user's state
///   to another; key by the opaque value only.
///
/// ### See also
/// - [InMemoryOAuth2AuthorizationStateStore] — the default.
/// {@endtemplate}
abstract interface class OAuth2AuthorizationStateStore {
  /// {@template oauth2_authorization_state_store.save}
  /// Stores [state], replacing any entry with the same value.
  /// {@endtemplate}
  Future<void> save(OAuth2AuthorizationState state);

  /// {@template oauth2_authorization_state_store.consume}
  /// Returns and removes the state with [stateValue].
  ///
  /// ### Parameters
  /// - [stateValue] — the `state` echoed by the provider.
  ///
  /// ### Returns
  /// The stored state, or `null` when it is unknown or expired.
  /// {@endtemplate}
  Future<OAuth2AuthorizationState?> consume(String stateValue);
}

/// {@template in_memory_oauth2_authorization_state_store}
/// [OAuth2AuthorizationStateStore] backed by a map in this process.
///
/// Entries are removed when consumed, and expired entries are discarded on
/// every [save] so a long-running process does not accumulate dead states.
/// The map is not synchronized; use a shared store when callbacks may be
/// handled by another process.
///
/// ### See also
/// - [OAuth2AuthorizationStateStore] — the contract.
/// {@endtemplate}
final class InMemoryOAuth2AuthorizationStateStore
    implements OAuth2AuthorizationStateStore {
  final Map<String, OAuth2AuthorizationState> _states = {};

  @override
  Future<void> save(OAuth2AuthorizationState state) async {
    final now = DateTime.now().toUtc();
    _states.removeWhere((_, value) => value.isExpired(now: now));
    _states[state.state] = state;
  }

  @override
  Future<OAuth2AuthorizationState?> consume(String stateValue) async {
    final state = _states.remove(stateValue);
    if (state == null || state.isExpired()) return null;
    return state;
  }
}

/// {@template oauth2_authorization_request}
/// A fully built authorization-code redirect.
///
/// [authorizationUri] is the URL the user agent is sent to; [state] is the
/// anti-CSRF value that must be stored and later consumed; [codeChallenge] is
/// the PKCE challenge to present at redemption. [nonce] is the OIDC replay
/// value, included when the request asked for one.
///
/// ### See also
/// - [OAuth2AuthorizationRequestBuilder] — builds instances.
/// - [OAuth2AuthorizationState] — what the store keeps for the callback.
/// {@endtemplate}
final class OAuth2AuthorizationRequest with EqualsAndHashCode {
  /// The complete authorization URL.
  final Uri authorizationUri;

  /// Registration the request belongs to.
  final String registrationId;

  /// The opaque `state` value.
  final String state;

  /// PKCE challenge, when PKCE was used.
  final String? codeChallenge;

  /// PKCE challenge method; [PkceCode.s256] when [codeChallenge] is set.
  final String? codeChallengeMethod;

  /// OIDC nonce, when one was requested.
  final String? nonce;

  /// Scopes sent in the request.
  final Set<String> scopes;

  /// {@macro oauth2_authorization_request}
  ///
  /// ### Parameters
  /// - [authorizationUri] and [state] — required.
  /// - [registrationId] and [scopes] — request identity.
  /// - [codeChallenge], [codeChallengeMethod] and [nonce] — optional values.
  OAuth2AuthorizationRequest({
    required this.authorizationUri,
    required this.registrationId,
    required this.state,
    this.codeChallenge,
    this.codeChallengeMethod,
    this.nonce,
    Set<String> scopes = const {},
  }) : scopes = Set.unmodifiable(scopes);

  /// Contributes the request identity to equality and hashing.
  ///
  /// [authorizationUri] is included because it captures every query parameter.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        authorizationUri,
        registrationId,
        state,
        codeChallenge,
        codeChallengeMethod,
        nonce,
        scopes,
      ];
}

/// {@template oauth2_authorization_request_builder}
/// Builds an authorization-code redirect with state, PKCE and optional OIDC
/// nonce.
///
/// The builder performs the security-critical bookkeeping of the redirect:
///
/// 1. Generates a fresh `state`, a PKCE verifier/challenge and, on request, a
///    nonce.
/// 2. Stores an [OAuth2AuthorizationState] carrying the PKCE verifier and nonce
///    in the [stateStore].
/// 3. Composes the authorization URL, letting provider and caller parameters
///    through but never overriding the reserved OAuth2 parameters.
///
/// Reserved parameters (`response_type`, `client_id`, `redirect_uri`, `scope`,
/// `state`, `code_challenge`, `code_challenge_method`, `nonce`) always win over
/// [additionalParameters] and the provider's configured parameters, so a
/// misconfiguration cannot weaken the request.
///
/// ### Contract and invariants
/// - The registration's grant must be
///   [AuthorizationGrantType.authorizationCode].
/// - Every call stores a new state; callbacks must call
///   [OAuth2AuthorizationStateStore.consume] exactly once.
///
/// ### See also
/// - [OAuth2AuthorizationStateStore] — callback validation.
/// - [PkceGenerator] — verifier generation.
///
/// ### Example
/// ```dart
/// final builder = OAuth2AuthorizationRequestBuilder(
///   registration: registration,
///   stateStore: InMemoryOAuth2AuthorizationStateStore(),
/// );
/// final request = await builder.build();
/// redirectTo(request.authorizationUri);
/// ```
/// {@endtemplate}
final class OAuth2AuthorizationRequestBuilder {
  /// Registration whose endpoints and client id are used.
  final OAuth2ClientRegistration registration;

  /// Store receiving the state record.
  final OAuth2AuthorizationStateStore stateStore;

  /// PKCE generator, consulted unless a build call disables PKCE.
  final PkceGenerator pkceGenerator;

  /// Extra query parameters merged below the reserved ones.
  final Map<String, String> additionalParameters;

  /// Validity window written into each state.
  final Duration? stateTimeToLive;

  final String Function() _stateGenerator;
  final String Function() _nonceGenerator;
  final DateTime Function() _clock;

  /// {@macro oauth2_authorization_request_builder}
  ///
  /// ### Parameters
  /// - [registration] and [stateStore] — required collaborators.
  /// - [pkceGenerator] — defaults to [DefaultPkceGenerator].
  /// - [additionalParameters] — extra authorization parameters; stored
  ///   unmodifiable.
  /// - [stateTimeToLive] — optional state lifetime; defaults to five minutes.
  /// - [stateGenerator] and [nonceGenerator] — optional value sources;
  ///   default to 32 secure random bytes encoded as base64url. Override only
  ///   in tests.
  /// - [clock] — optional time source; defaults to [DateTime.now] in UTC.
  OAuth2AuthorizationRequestBuilder({
    required this.registration,
    required this.stateStore,
    PkceGenerator? pkceGenerator,
    Map<String, String> additionalParameters = const {},
    this.stateTimeToLive = const Duration(minutes: 5),
    String Function()? stateGenerator,
    String Function()? nonceGenerator,
    DateTime Function()? clock,
  })  : pkceGenerator = pkceGenerator ?? DefaultPkceGenerator(),
        additionalParameters = Map.unmodifiable(additionalParameters),
        _stateGenerator = stateGenerator ?? _secureValue,
        _nonceGenerator = nonceGenerator ?? _secureValue,
        _clock = clock ?? (() => DateTime.now().toUtc());

  /// {@template oauth2_authorization_request_builder.build}
  /// Builds and stores one authorization request.
  ///
  /// ### Parameters
  /// - [usePkce] — include an `S256` challenge; defaults to `true` and should
  ///   only be disabled for a provider that cannot handle PKCE.
  /// - [includeNonce] — include an OIDC `nonce`; required for providers whose
  ///   ID token echoes a nonce.
  ///
  /// ### Returns
  /// The request with its complete [OAuth2AuthorizationRequest.authorizationUri]
  /// and the stored state.
  ///
  /// ### Throws
  /// [IllegalStateException] when the registration's grant is not
  /// [AuthorizationGrantType.authorizationCode].
  /// {@endtemplate}
  Future<OAuth2AuthorizationRequest> build({
    bool usePkce = true,
    bool includeNonce = false,
  }) async {
    if (registration.authorizationGrantType !=
        AuthorizationGrantType.authorizationCode) {
      throw IllegalStateException(
        'Registration ${registration.registrationId} does not use the '
        'authorization_code grant',
      );
    }

    final state = _stateGenerator();
    final pkce = usePkce ? pkceGenerator.generate() : null;
    final nonce = includeNonce ? _nonceGenerator() : null;

    await stateStore.save(
      OAuth2AuthorizationState(
        state: state,
        registrationId: registration.registrationId,
        redirectUri: registration.redirectUri,
        codeVerifier: pkce?.codeVerifier,
        nonce: nonce,
        createdAt: _clock(),
        timeToLive: stateTimeToLive,
      ),
    );

    final parameters = <String, String>{
      ...registration.provider.authorizationRequestParameters,
      ...additionalParameters,
      'response_type': 'code',
      'client_id': registration.clientId,
      'redirect_uri': registration.redirectUri.toString(),
      if (registration.scopes.isNotEmpty) 'scope': registration.scopes.join(' '),
      'state': state,
      'code_challenge': ?pkce?.codeChallenge,
      'code_challenge_method': ?pkce?.codeChallengeMethod,
      'nonce': ?nonce,
    };

    final authorizationUri = registration.provider.authorizationUri.replace(
      queryParameters: {
        ...registration.provider.authorizationUri.queryParameters,
        ...parameters,
      },
    );

    return OAuth2AuthorizationRequest(
      authorizationUri: authorizationUri,
      registrationId: registration.registrationId,
      state: state,
      codeChallenge: pkce?.codeChallenge,
      codeChallengeMethod: pkce?.codeChallengeMethod,
      nonce: nonce,
      scopes: registration.scopes,
    );
  }

  /// 32 secure random bytes as unpadded base64url.
  static String _secureValue() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }
}
