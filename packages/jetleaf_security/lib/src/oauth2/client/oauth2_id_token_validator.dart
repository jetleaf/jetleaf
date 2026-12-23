import 'dart:convert';

import '../core/oidc_id_token.dart';
import '../../jwt/crypto/jwt_base64_url.dart';
import '../../jwt/token/jwt_claims_set.dart';
import '../../jwt/codec/jwt_decoder.dart';
import '../../jwt/token/jwt_validator.dart';
import './oauth2_authorization_exception.dart';
import './oauth2_client_registration.dart';

/// {@template oauth2_id_token_validator}
/// Contract for validating the OIDC `id_token` returned by a token endpoint.
///
/// The token arrives over the TLS-protected back channel, but it is still
/// validated before its claims are trusted: issuer, audience and expiry are
/// checked by a [JwtValidator], and replay/client-binding by an
/// [OidcIdTokenValidator]. Implementations report every failure as an
/// [OAuth2Error] rather than throwing for a merely invalid token.
///
/// ### See also
/// - [DefaultOAuth2IdTokenValidator] — the built-in composition.
/// - [OidcIdToken] — the decoded token.
/// {@endtemplate}
abstract interface class OAuth2IdTokenValidator {
  /// {@template oauth2_id_token_validator.validate}
  /// Validates [idToken].
  ///
  /// ### Parameters
  /// - [idToken] — the compact ID token from the token response.
  /// - [expectedNonce] — the nonce stored with the authorization request.
  /// - [expectedAuthorizedParty] — the client id the token must belong to.
  ///
  /// ### Returns
  /// A success result, or a failure carrying one error per failed check.
  /// {@endtemplate}
  Future<OAuth2TokenValidatorResult> validate(
    String idToken, {
    String? expectedNonce,
    String? expectedAuthorizedParty,
  });
}

/// {@template default_oauth2_id_token_validator}
/// [OAuth2IdTokenValidator] composing the existing JWT and OIDC validators.
///
/// The class deliberately reuses the rest of the package instead of
/// re-implementing OIDC policy:
///
/// - [JwtValidator] checks `exp` (and `nbf`/`iat` when present), the expected
///   `iss` and the expected `aud`.
/// - [OidcIdTokenValidator] checks the `nonce` and `azp` rules, including the
///   multi-audience `azp` requirement.
///
/// When a [JwtDecoder] is supplied, its signature, algorithm and key checks run
/// first and the decoded claims are used. Without one, only the payload is
/// decoded for the policy checks; that is sufficient for a token received
/// directly from the token endpoint over TLS, but a decoder is required when
/// the token could have been relayed by an untrusted party.
///
/// ### See also
/// - [OidcIdTokenValidator] — the nonce and authorized-party policy.
/// - [JwtValidator] — the issuer, audience and timestamp policy.
/// {@endtemplate}
final class DefaultOAuth2IdTokenValidator implements OAuth2IdTokenValidator {
  /// Claim policy for `iss`, `aud`, `exp` and friends.
  final JwtValidator jwtValidator;

  /// OIDC replay and client-binding policy.
  final OidcIdTokenValidator oidcIdTokenValidator;

  /// Optional signature verifier; when `null` only the payload is decoded.
  final JwtDecoder? jwtDecoder;

  /// {@macro default_oauth2_id_token_validator}
  ///
  /// ### Parameters
  /// - [jwtValidator] — issuer, audience and timestamp policy.
  /// - [oidcIdTokenValidator] — nonce and `azp` policy; defaults to
  ///   [DefaultOidcIdTokenValidator].
  /// - [jwtDecoder] — optional signature verifier.
  const DefaultOAuth2IdTokenValidator({
    required this.jwtValidator,
    this.oidcIdTokenValidator = const DefaultOidcIdTokenValidator(),
    this.jwtDecoder,
  });

  /// Builds the policy for [registration].
  ///
  /// The provider's issuer becomes the expected `iss` (required only when the
  /// provider publishes one), the registration's client id becomes the
  /// expected `aud`, and expiry is required.
  ///
  /// ### Parameters
  /// - [registration] — supplies the issuer, client id and scopes.
  /// - [jwtDecoder] and [oidcIdTokenValidator] — optional overrides.
  ///
  /// ### Returns
  /// A validator ready for that registration.
  factory DefaultOAuth2IdTokenValidator.forRegistration(
    OAuth2ClientRegistration registration, {
    JwtDecoder? jwtDecoder,
    OidcIdTokenValidator? oidcIdTokenValidator,
  }) {
    final issuer = registration.provider.issuerUri;
    return DefaultOAuth2IdTokenValidator(
      jwtValidator: JwtValidator(
        expectedIssuer: issuer,
        expectedAudience: registration.clientId,
        requireIssuer: issuer != null,
        requireAudience: true,
      ),
      oidcIdTokenValidator:
          oidcIdTokenValidator ?? const DefaultOidcIdTokenValidator(),
      jwtDecoder: jwtDecoder,
    );
  }

  @override
  Future<OAuth2TokenValidatorResult> validate(
    String idToken, {
    String? expectedNonce,
    String? expectedAuthorizedParty,
  }) async {
    final JwtClaimsSet claims;
    final decoder = jwtDecoder;
    if (decoder != null) {
      claims = await decoder.decode(idToken);
    } else {
      try {
        claims = _decodePayload(idToken);
      } on OAuth2AuthorizationException catch (error) {
        return OAuth2TokenValidatorResult.failure(
          OAuth2Error('invalid_token', error.message),
        );
      }
    }

    final token = OidcIdToken(tokenValue: idToken, claims: claims);
    final errors = <OAuth2Error>[
      ...jwtValidator.validate(claims).errors,
      ...oidcIdTokenValidator
          .validate(
            token,
            expectedNonce: expectedNonce,
            expectedAuthorizedParty: expectedAuthorizedParty,
          )
          .errors,
    ];

    return errors.isEmpty
        ? OAuth2TokenValidatorResult.success
        : OAuth2TokenValidatorResult(errors);
  }

  /// Decodes the payload segment without verifying the signature.
  ///
  /// The segment count, base64url encoding and JSON object shape are
  /// validated; every failure is an [OAuth2AuthorizationException] with the
  /// `invalid_id_token` code.
  static JwtClaimsSet _decodePayload(String idToken) {
    final segments = idToken.split('.');
    if (segments.length != 3) {
      throw OAuth2AuthorizationException(
        'invalid_id_token',
        description: 'ID token is not a compact JWS',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(JwtBase64Url.decode(segments[1])));
    } on OAuth2AuthorizationException {
      rethrow;
    } on Object catch (error) {
      throw OAuth2AuthorizationException(
        'invalid_id_token',
        description: 'ID token payload is not valid JSON',
        cause: error,
      );
    }

    if (decoded is! Map) {
      throw OAuth2AuthorizationException(
        'invalid_id_token',
        description: 'ID token payload is not a JSON object',
      );
    }
    return JwtClaimsSet(
      decoded.map((key, value) => MapEntry(key.toString(), value)),
    );
  }
}
