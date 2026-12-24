import '../../core/shared/exceptions.dart';
import '../../core/identity/simple_granted_authority.dart';
import '../../jwt/keys/jwk_set_source.dart';
import '../../jwt/codec/jwt_decoder.dart';
import '../../jwt/token/jwt_validator.dart';
import '../core/oauth2_authentication_token.dart';
import '../core/oauth2_user.dart';
import '../core/oidc_id_token.dart';

/// {@template google_oauth2_provider}
/// OIDC ID-token verifier and [OAuth2AuthenticationToken] builder for Google's
/// identity provider (`https://accounts.google.com`).
///
/// The provider configures a [DartJwtDecoder] with Google's public JWKS. The
/// issuer is pinned to the full OIDC issuer URI (a bare hostname is not a valid
/// issuer), and the audience is checked against [clientId]. Signature,
/// algorithm, key filtering, issuer, audience, expiry, nonce and `azp` checks
/// therefore all run before a user is constructed.
///
/// - **Nonce:** when the token carries a `nonce`, it must match the value
///   supplied to [authenticateIdToken]; a token with a nonce is rejected when
///   the caller supplies none, and a token without one is rejected when the
///   caller expects one.
/// - **Authorized party:** `azp`, when present, must equal [clientId]; when the
///   token has more than one audience, `azp` is required.
/// - **Fail-closed:** a missing subject becomes an empty id, and any token
///   check failure surfaces as an [AuthenticationException].
///
/// ### See also
/// - [RemoteJwkSetSource] — the default key source.
/// - [OidcIdToken] — the verified token exposed on the result.
/// - [OidcIdTokenValidator] — the nonce and `azp` policy.
///
/// ### Example
/// ```dart
/// final provider = GoogleOAuth2Provider(clientId: 'my-client.apps.googleusercontent.com');
/// final authentication = await provider.authenticateIdToken(
///   idTokenString,
///   expectedNonce: storedNonce,
/// );
/// ```
/// {@endtemplate}
class GoogleOAuth2Provider implements OidcIdTokenVerifier {
  /// Google's OIDC issuer identifier.
  static const String ISSUER = 'https://accounts.google.com';

  /// Google's public JWKS URI.
  static final Uri DEFAULT_JWKS_URI = Uri.parse('https://www.googleapis.com/oauth2/v3/certs');

  /// Expected OAuth2 client ID, verified against `aud` and `azp`.
  final String clientId;

  final JwtDecoder _decoder;

  final OidcIdTokenValidator _idTokenValidator;

  /// {@macro google_oauth2_provider}
  ///
  /// ### Parameters
  /// - [clientId] — the expected audience for incoming ID tokens.
  /// - [jwkSetSource] — optional custom key source; defaults to Google's public
  ///   JWKS endpoint.
  /// - [allowedAlgorithms] — optional signature allowlist; defaults to the
  ///   asymmetric families, so an HMAC token is never accepted.
  /// - [idTokenValidator] — optional nonce and `azp` policy; defaults to
  ///   [DefaultOidcIdTokenValidator] in its raw-nonce mode.
  GoogleOAuth2Provider({
    required this.clientId,
    JwkSetSource? jwkSetSource,
    Set<String>? allowedAlgorithms,
    OidcIdTokenValidator? idTokenValidator,
  })  : _decoder = DartJwtDecoder.withJwkSet(
          jwkSetSource ?? RemoteJwkSetSource(DEFAULT_JWKS_URI),
          allowedAlgorithms: allowedAlgorithms,
          validator: JwtValidator(
            expectedIssuer: ISSUER,
            expectedAudience: clientId,
            requireIssuer: true,
            requireAudience: true,
          ),
        ),
        _idTokenValidator = idTokenValidator ?? const DefaultOidcIdTokenValidator();

  @override
  Future<OAuth2AuthenticationToken> authenticateIdToken(String idTokenString, {
    Object? details,
    String? expectedNonce,
  }) async {
    final claims = await _decoder.decode(idTokenString);
    final idToken = OidcIdToken(tokenValue: idTokenString, claims: claims);

    final result = _idTokenValidator.validate(
      idToken,
      expectedNonce: expectedNonce,
      expectedAuthorizedParty: clientId,
    );
    if (result.hasErrors()) {
      throw BadCredentialsException(result.errors.first.description);
    }

    final user = OAuth2User(
      id: claims.obtainSubject() ?? '',
      name: idToken.obtainFullName() ?? idToken.obtainEmail() ?? claims.obtainSubject() ?? '',
      email: idToken.obtainEmail(),
      emailVerified: idToken.obtainEmailVerified(),
      attributes: claims.claims,
      authorities: {SimpleGrantedAuthority('ROLE_USER')},
    );
    return OAuth2AuthenticationToken(
      user: user,
      authorizedClientRegistrationId: 'google',
      idToken: idToken,
      details: details,
    );
  }
}
