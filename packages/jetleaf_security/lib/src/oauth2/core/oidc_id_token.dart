import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../jwt/token/jwt_claims_set.dart';
import '../../jwt/token/jwt_validator.dart';

/// {@template oidc_id_token}
/// A verified OpenID Connect ID token: its raw compact string plus decoded
/// [claims].
///
/// The claims have already passed signature verification and claim validation
/// by the time this object is built. Accessors expose the registered OIDC
/// claims and common profile fields; absent or wrongly typed values yield
/// `null`, and [obtainEmailVerified] defaults to `false` so a missing claim is never
/// interpreted as a verified email.
///
/// - [nonce] is exposed so a caller can compare it against the value stored at
///   authorization-request time for replay protection.
/// - [authorizedParty] is the `azp` claim: the client that the token was issued
///   to. It is consulted when the audience contains more than one value.
/// - [tokenValue] is a credential and should be erased when no longer needed.
///
/// ### See also
/// - [JwtClaimsSet] — the underlying verified claims.
/// - [OidcIdTokenValidator] — the policy that checks nonce and `azp`.
/// - [OAuth2AuthenticationToken] — carries this token in an authentication.
///
/// ### Example
/// ```dart
/// final idToken = OidcIdToken(tokenValue: compactJwt, claims: claims);
/// if (idToken.nonce != storedNonce) {
///   throw BadCredentialsException('OIDC nonce mismatch');
/// }
/// print(idToken.subject);
/// ```
/// {@endtemplate}
class OidcIdToken with EqualsAndHashCode {
  /// The raw compact ID-token string.
  final String tokenValue;

  /// Verified claims extracted from the ID token.
  final JwtClaimsSet claims;

  /// {@macro oidc_id_token}
  ///
  /// ### Parameters
  /// - [tokenValue] — the original compact JWT string.
  /// - [claims] — claims from a token that has already been verified.
  const OidcIdToken({
    required this.tokenValue,
    required this.claims,
  });

  /// The `sub` (subject) claim.
  String? obtainSubject() => claims.obtainSubject();

  /// The `iss` (issuer) claim.
  String? obtainIssuer() => claims.obtainIssuer();

  /// The `email` claim, when present.
  String? obtainEmail() => claims.getClaim<String>('email');

  /// The `email_verified` claim, defaulting to `false` when absent.
  ///
  /// Providers disagree on the representation: some send a JSON boolean
  /// (`true`) and others send the string `"true"`. Both are treated as
  /// verified; every other shape, including a missing claim, is unverified.
  bool obtainEmailVerified() {
    final raw = claims.claims['email_verified'];
    return raw == true || raw == 'true';
  }

  /// The `name` claim, when present.
  String? obtainFullName() => claims.getClaim<String>('name');

  /// The `nonce` claim used for replay protection.
  String? obtainNonce() => claims.getClaim<String>('nonce');

  /// The `azp` (authorized party) claim, when present.
  String? obtainAuthorizedParty() => claims.getClaim<String>('azp');

  /// Contributes the runtime type and [claims] to equality and hashing.
  ///
  /// [tokenValue] is excluded because it is a credential.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, claims];
}

/// {@template oidc_id_token_validator}
/// Policy contract for the claims an OIDC ID token must satisfy after its
/// signature has been verified.
///
/// A validator is the extension seam for replay and client-binding checks: the
/// provider passes the nonce it stored at authorization-request time and its
/// own client id, and the validator reports every failure instead of throwing.
/// Supplying a different implementation lets an application tighten or relax
/// the policy without changing the provider.
///
/// ### Contract and invariants
/// - A token that carries a `nonce` is never accepted without an expected
///   nonce: the caller must compare it.
/// - A token without a `nonce` is rejected when an expected nonce is supplied.
/// - `azp`, when present, must equal the expected authorized party.
/// - When `aud` has more than one value, `azp` must be present and match.
///
/// ### See also
/// - [DefaultOidcIdTokenValidator] — the built-in implementation.
/// - [OidcIdToken] — the token being validated.
/// {@endtemplate}
abstract interface class OidcIdTokenValidator {
  /// {@template oidc_id_token_validator.validate}
  /// Validates [token] against the expected nonce and authorized party.
  ///
  /// ### Parameters
  /// - [token] — a token whose signature has already been verified.
  /// - [expectedNonce] — the nonce stored at authorization-request time, or
  ///   `null` when the request carried none.
  /// - [expectedAuthorizedParty] — the client id that must own the token.
  ///
  /// ### Returns
  /// A success result, or a failure carrying one error per failed check.
  /// {@endtemplate}
  OAuth2TokenValidatorResult validate(
    OidcIdToken token, {
    String? expectedNonce,
    String? expectedAuthorizedParty,
  });
}

/// {@template default_oidc_id_token_validator}
/// Built-in [OidcIdTokenValidator] enforcing nonce replay protection and
/// authorized-party binding.
///
/// The nonce comparison is fail-closed in both directions: a token that has a
/// `nonce` is rejected when the caller expected none, and a token without one
/// is rejected when the caller expected a value. A mismatch is always rejected.
///
/// Apple hashes the nonce it echoes in the ID token with SHA-256, while Google
/// echoes it verbatim. [acceptHashedNonce] controls whether the SHA-256 hex
/// digest of the expected nonce is also accepted; enable it only for a provider
/// that documents the hashed form.
///
/// ### See also
/// - [OidcIdTokenValidator] — the contract.
/// {@endtemplate}
final class DefaultOidcIdTokenValidator implements OidcIdTokenValidator {
  /// Whether the SHA-256 hex digest of the expected nonce is accepted.
  final bool acceptHashedNonce;

  /// Whether a multi-valued `aud` requires an `azp` claim.
  final bool requireAuthorizedPartyForMultipleAudiences;

  /// {@macro default_oidc_id_token_validator}
  ///
  /// ### Parameters
  /// - [acceptHashedNonce] — accept the SHA-256 hex digest of the expected
  ///   nonce as well as the raw value. Defaults to `false`.
  /// - [requireAuthorizedPartyForMultipleAudiences] — reject a token whose
  ///   `aud` lists several values but has no `azp`. Defaults to `true`.
  const DefaultOidcIdTokenValidator({
    this.acceptHashedNonce = false,
    this.requireAuthorizedPartyForMultipleAudiences = true,
  });

  @override
  OAuth2TokenValidatorResult validate(
    OidcIdToken token, {
    String? expectedNonce,
    String? expectedAuthorizedParty,
  }) {
    final errors = <OAuth2Error>[];
    final nonce = token.obtainNonce();

    if (nonce != null) {
      if (expectedNonce == null) {
        errors.add(
          const OAuth2Error(
            'invalid_token',
            'OIDC ID token carries a nonce but none was expected',
          ),
        );
      } else if (!_nonceMatches(nonce, expectedNonce)) {
        errors.add(const OAuth2Error('invalid_token', 'Invalid OIDC nonce'));
      }
    } else if (expectedNonce != null) {
      errors.add(
        const OAuth2Error('invalid_token', 'OIDC ID token has no nonce'),
      );
    }

    final authorizedParty = token.obtainAuthorizedParty();
    if (expectedAuthorizedParty != null) {
      if (authorizedParty != null) {
        if (authorizedParty != expectedAuthorizedParty) {
          errors.add(
            const OAuth2Error('invalid_token', 'Invalid OIDC authorized party'),
          );
        }
      } else if (requireAuthorizedPartyForMultipleAudiences &&
          token.claims.obtainAudience().length > 1) {
        errors.add(
          const OAuth2Error(
            'invalid_token',
            'OIDC ID token has multiple audiences but no azp',
          ),
        );
      }
    }

    return errors.isEmpty
        ? OAuth2TokenValidatorResult.SUCCESS
        : OAuth2TokenValidatorResult(errors);
  }

  /// Whether [tokenNonce] equals [expected] or, when enabled, its SHA-256 hex
  /// digest.
  bool _nonceMatches(String tokenNonce, String expected) {
    if (tokenNonce == expected) return true;
    if (!acceptHashedNonce) return false;
    final digest = sha256.convert(utf8.encode(expected)).toString();
    return tokenNonce.toLowerCase() == digest;
  }
}

/// {@template oidc_id_token_verifier}
/// Contract for a provider that verifies a signed OIDC ID token and turns it
/// into an authenticated [Authentication].
///
/// Implementations own the issuer, audience and key material for one identity
/// provider. The returned authentication has already passed signature,
/// timestamp, issuer, audience, nonce and client-binding checks, so callers may
/// trust its principal without re-validating the token.
///
/// ### See also
/// - [OidcIdTokenValidator] — the nonce and authorized-party policy.
/// - [OidcIdToken] — the verified token.
/// {@endtemplate}
abstract interface class OidcIdTokenVerifier {
  /// {@template oidc_id_token_verifier.authenticate_id_token}
  /// Verifies [idTokenString] and returns an authenticated principal.
  ///
  /// ### Parameters
  /// - [idTokenString] — the compact ID token received from the client.
  /// - [details] — optional request context preserved on the result.
  /// - [expectedNonce] — the nonce stored at authorization-request time.
  ///
  /// ### Returns
  /// An authenticated token for the provider's registration id.
  ///
  /// ### Throws
  /// An authentication exception when any verification or validation step
  /// fails.
  /// {@endtemplate}
  Future<Authentication> authenticateIdToken(
    String idTokenString, {
    Object? details,
    String? expectedNonce,
  });
}
