import '../../core/shared/exceptions.dart';
import '../../core/identity/simple_granted_authority.dart';
import '../../jwt/keys/jwk_set_source.dart';
import '../../jwt/codec/jwt_decoder.dart';
import '../../jwt/token/jwt_validator.dart';
import '../core/oauth2_authentication_token.dart';
import '../core/oauth2_user.dart';
import '../core/oidc_id_token.dart';

/// {@template apple_oauth2_provider}
/// OIDC ID-token verifier and [OAuth2AuthenticationToken] builder for Apple's
/// identity provider (`https://appleid.apple.com`).
///
/// The provider configures a [DartJwtDecoder] with Apple's public JWKS and a
/// [JwtValidator] that requires the fixed issuer and the configured [clientId]
/// as audience. Signature, algorithm, key filtering, issuer, audience, expiry,
/// nonce and `azp` checks therefore all run before a user is constructed.
///
/// - **Nonce:** Apple echoes the SHA-256 hex digest of the nonce supplied to it,
///   so [authenticateIdToken] accepts either the raw expected nonce or its
///   digest. A token carrying a nonce is rejected when the caller supplies none,
///   and a token without one is rejected when the caller expects one.
/// - **Authorized party:** `azp`, when present, must equal [clientId]; when the
///   token has more than one audience, `azp` is required.
/// - **Email verification:** `email_verified` is accepted from a boolean or the
///   string `'true'`; any other shape is treated as not verified.
/// - **Fail-closed:** a missing subject becomes an empty id, and every token
///   check failure surfaces as an [AuthenticationException].
///
/// ### See also
/// - [RemoteJwkSetSource] — the default key source.
/// - [OidcIdToken] — the verified token exposed on the result.
/// - [OidcIdTokenValidator] — the nonce and `azp` policy.
///
/// ### Example
/// ```dart
/// final provider = AppleOAuth2Provider(clientId: 'com.example.services.id');
/// final authentication = await provider.authenticateIdToken(
///   idTokenString,
///   expectedNonce: storedNonce,
/// );
/// ```
/// {@endtemplate}
class AppleOAuth2Provider implements OidcIdTokenVerifier {
  /// Apple's OIDC issuer identifier.
  static const String ISSUER = 'https://appleid.apple.com';

  /// Apple's public JWKS URI.
  static final Uri DEFAULT_JWKS_URI = Uri.parse('https://appleid.apple.com/auth/keys');

  /// Apple Services ID or Bundle ID, verified against the `aud` claim.
  final String clientId;

  final JwtDecoder _decoder;

  final OidcIdTokenValidator _idTokenValidator;

  /// {@macro apple_oauth2_provider}
  ///
  /// ### Parameters
  /// - [clientId] — the expected audience for incoming ID tokens.
  /// - [jwkSetSource] — optional custom key source; defaults to Apple's public
  ///   JWKS endpoint.
  /// - [allowedAlgorithms] — optional signature allowlist; defaults to the
  ///   asymmetric families, so an HMAC token is never accepted.
  /// - [idTokenValidator] — optional nonce and `azp` policy; defaults to
  ///   [DefaultOidcIdTokenValidator] accepting Apple's hashed nonce.
  AppleOAuth2Provider({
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
        _idTokenValidator = idTokenValidator ??
            const DefaultOidcIdTokenValidator(acceptHashedNonce: true);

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
      name: idToken.obtainEmail() ?? claims.obtainSubject() ?? '',
      email: idToken.obtainEmail(),
      emailVerified: idToken.obtainEmailVerified(),
      attributes: claims.claims,
      authorities: {SimpleGrantedAuthority('ROLE_USER')},
    );
    return OAuth2AuthenticationToken(
      user: user,
      authorizedClientRegistrationId: 'apple',
      idToken: idToken,
      details: details,
    );
  }
}
