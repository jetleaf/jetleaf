import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/shared/exceptions.dart';
import './jwt_claims_set.dart';
import '../crypto/typedefs.dart';

/// {@template jwt_validation_exception}
/// Thrown when a decoded JWT fails claim validation.
///
/// This signal is distinct from a signature failure: it means the token was
/// cryptographically valid but one or more of its claims did not satisfy the
/// configured policy.
///
/// - Carries a generic description of the failing check for diagnosis; it
///   never repeats the expected issuer or audience.
/// - Is thrown only after signature verification, never instead of it.
/// - Extends [AuthenticationException] so callers can handle all token
///   rejections through one hierarchy.
/// {@endtemplate}
class JwtValidationException extends AuthenticationException {
  /// {@macro jwt_validation_exception}
  JwtValidationException(super.message, [super.cause]);
}

/// {@template oauth2_error}
/// One machine-readable validation failure attached to a
/// [OAuth2TokenValidatorResult].
///
/// [code] is the OAuth2 error code (`invalid_token`, `insufficient_scope`, and
/// so on) and [description] is a human-readable explanation that must not
/// disclose configured secrets such as expected issuers or audiences.
///
/// ### See Also
/// - [OAuth2TokenValidatorResult] — collects these errors.
/// {@endtemplate}
final class OAuth2Error with EqualsAndHashCode {
  /// The OAuth2 error code.
  final String code;

  /// A non-sensitive explanation of the failure.
  final String description;

  /// {@macro oauth2_error}
  const OAuth2Error(this.code, this.description);

  /// Contributes the runtime type, [code] and [description] to equality.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, code, description];
}

/// {@template oauth2_token_validator_result}
/// The outcome of one or more token validators.
///
/// A result is either successful (no errors) or failed (one or more
/// [OAuth2Error] values). Validators never throw for an invalid token; they
/// report the failure so a caller can decide how to surface it.
///
/// ### See Also
/// - [OAuth2TokenValidator] — produces results.
/// - [OAuth2Error] — one failure.
/// {@endtemplate}
final class OAuth2TokenValidatorResult with EqualsAndHashCode {
  /// The collected errors, empty on success, exposed as an unmodifiable list.
  final List<OAuth2Error> errors;

  /// {@macro oauth2_token_validator_result}
  OAuth2TokenValidatorResult(Iterable<OAuth2Error> errors)
      : errors = List.unmodifiable(errors);

  /// A shared successful result.
  static final OAuth2TokenValidatorResult SUCCESS =
      OAuth2TokenValidatorResult(const []);

  /// Whether at least one validator reported an error.
  bool hasErrors() => errors.isNotEmpty;

  /// Returns a failed result carrying one [error].
  ///
  /// ### Parameters
  /// - [error] — the failure to report.
  ///
  /// ### Returns
  /// A result whose [errors] contains only [error].
  static OAuth2TokenValidatorResult failure(OAuth2Error error) =>
      OAuth2TokenValidatorResult([error]);

  /// Contributes the runtime type and [errors] to equality.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, errors];
}

/// {@template oauth2_token_validator}
/// A composable check over a decoded token.
///
/// Implementations inspect one token and return a
/// [OAuth2TokenValidatorResult]; they do not throw for policy violations. The
/// type parameter is the token model, [JwtClaimsSet] for JWT validators.
///
/// This is the extension seam: pass a custom implementation to
/// `DartJwtDecoder` to add policy that the built-in validators do not cover.
///
/// ### See Also
/// - [JwtTimestampValidator], [JwtIssuerValidator], [JwtAudienceValidator] and
///   [JwtNonceValidator] — the built-in checks.
/// - [JwtValidators] — composes the defaults.
/// - [JwtValidator] — the all-in-one default implementation.
/// {@endtemplate}
abstract interface class OAuth2TokenValidator<T> {
  /// {@template oauth2_token_validator.validate}
  /// Validates [token] and reports every failed check.
  ///
  /// ### Parameters
  /// - [token] — the decoded token; its signature must already be verified.
  ///
  /// ### Returns
  /// A success result, or a failure result carrying one error per failed
  /// check.
  /// {@endtemplate}
  OAuth2TokenValidatorResult validate(T token);
}

/// {@template delegating_oauth2_token_validator}
/// Runs an ordered list of [OAuth2TokenValidator]s and merges their results.
///
/// Every validator runs even after an earlier one fails, so the caller sees all
/// problems at once. The list is copied and unmodifiable.
///
/// ### See Also
/// - [JwtValidators] — builds the standard chain.
/// {@endtemplate}
final class DelegatingOAuth2TokenValidator<T> implements OAuth2TokenValidator<T> {
  /// The validators to run, in order, exposed as an unmodifiable list.
  final List<OAuth2TokenValidator<T>> validators;

  /// {@macro delegating_oauth2_token_validator}
  DelegatingOAuth2TokenValidator(Iterable<OAuth2TokenValidator<T>> validators)
      : validators = List.unmodifiable(validators);

  @override
  OAuth2TokenValidatorResult validate(T token) {
    final errors = <OAuth2Error>[];
    for (final validator in validators) {
      errors.addAll(validator.validate(token).errors);
    }
    return errors.isEmpty
        ? OAuth2TokenValidatorResult.SUCCESS
        : OAuth2TokenValidatorResult(errors);
  }
}

/// {@template jwt_timestamp_validator}
/// Validates the time-based claims (`exp`, `nbf`, `iat`) of a JWT.
///
/// One [clockSkew] is shared by all three comparisons, so the token is judged
/// against a single tolerance: `exp` is honoured until `exp + skew`, while
/// `nbf` and `iat` are accepted from `time - skew`.
///
/// ### See Also
/// - [JwtClaimsSet.isExpired()] and the related helpers — the shared comparison
///   logic this validator uses.
/// {@endtemplate}
final class JwtTimestampValidator implements OAuth2TokenValidator<JwtClaimsSet> {
  /// Tolerance applied to every timestamp comparison.
  final Duration clockSkew;

  /// Whether a token without `exp` is rejected.
  final bool requireExpiration;

  /// {@macro jwt_timestamp_validator}
  const JwtTimestampValidator({
    this.clockSkew = const Duration(seconds: 30),
    this.requireExpiration = true,
  });

  @override
  OAuth2TokenValidatorResult validate(JwtClaimsSet token, {DateTime? now}) {
    final reference = now ?? DateTime.now().toUtc();
    final errors = <OAuth2Error>[];

    if (token.obtainExpiresAt() == null) {
      if (requireExpiration) {
        errors.add(const OAuth2Error('invalid_token', 'JWT token is missing the exp claim'));
      }
    } else if (token.isExpired(now: reference, clockSkew: clockSkew)) {
      errors.add(const OAuth2Error('invalid_token', 'JWT token has expired'));
    }

    if (token.isNotYetValid(now: reference, clockSkew: clockSkew)) {
      errors.add(const OAuth2Error('invalid_token', 'JWT token is not yet valid'));
    }

    if (token.isIssuedInFuture(now: reference, clockSkew: clockSkew)) {
      errors.add(const OAuth2Error('invalid_token', 'JWT token has a future iat claim'));
    }

    return errors.isEmpty
        ? OAuth2TokenValidatorResult.SUCCESS
        : OAuth2TokenValidatorResult(errors);
  }
}

/// {@template jwt_issuer_validator}
/// Validates the `iss` claim against an explicit allowlist.
///
/// An empty allowlist with [requireIssuer] `false` accepts any issuer. A token
/// with no `iss` is rejected when the claim is required or an allowlist is
/// configured.
///
/// ### See Also
/// - [JwtAudienceValidator] — the matching audience check.
/// {@endtemplate}
final class JwtIssuerValidator implements OAuth2TokenValidator<JwtClaimsSet> {
  /// Accepted issuer values, exposed as an unmodifiable set.
  final Set<String> allowedIssuers;

  /// Whether the `iss` claim must be present.
  final bool requireIssuer;

  /// {@macro jwt_issuer_validator}
  JwtIssuerValidator(Iterable<String> allowedIssuers, {this.requireIssuer = false})
      : allowedIssuers = Set.unmodifiable(allowedIssuers);

  @override
  OAuth2TokenValidatorResult validate(JwtClaimsSet token) {
    final issuer = token.obtainIssuer();
    if (issuer == null) {
      return requireIssuer || allowedIssuers.isNotEmpty
          ? OAuth2TokenValidatorResult.failure(
              const OAuth2Error('invalid_token', 'JWT token has no issuer'))
          : OAuth2TokenValidatorResult.SUCCESS;
    }
    if (allowedIssuers.isNotEmpty && !allowedIssuers.contains(issuer)) {
      return OAuth2TokenValidatorResult.failure(
        const OAuth2Error('invalid_token', 'Invalid JWT issuer'),
      );
    }
    return OAuth2TokenValidatorResult.SUCCESS;
  }
}

/// {@template jwt_audience_validator}
/// Validates the `aud` claim against a set of accepted audiences.
///
/// `aud` may be a single string or a list; the token is accepted when at least
/// one of its audiences is expected. A token with no `aud` is rejected when the
/// claim is required or an expected audience is configured.
///
/// ### See Also
/// - [JwtIssuerValidator] — the matching issuer check.
/// {@endtemplate}
final class JwtAudienceValidator implements OAuth2TokenValidator<JwtClaimsSet> {
  /// Accepted audiences, exposed as an unmodifiable list.
  final List<String> expectedAudiences;

  /// Whether the `aud` claim must be present.
  final bool requireAudience;

  /// {@macro jwt_audience_validator}
  JwtAudienceValidator(Iterable<String> expectedAudiences, {this.requireAudience = false})
      : expectedAudiences = List.unmodifiable(expectedAudiences);

  @override
  OAuth2TokenValidatorResult validate(JwtClaimsSet token) {
    final audiences = token.obtainAudience();
    if (audiences.isEmpty) {
      return requireAudience || expectedAudiences.isNotEmpty
          ? OAuth2TokenValidatorResult.failure(
              const OAuth2Error('invalid_token', 'JWT token has no audience'))
          : OAuth2TokenValidatorResult.SUCCESS;
    }
    if (expectedAudiences.isNotEmpty &&
        !expectedAudiences.any(audiences.contains)) {
      return OAuth2TokenValidatorResult.failure(
        const OAuth2Error('invalid_token', 'Invalid JWT audience'),
      );
    }
    return OAuth2TokenValidatorResult.SUCCESS;
  }
}

/// {@template jwt_nonce_validator}
/// Validates the OIDC `nonce` and `azp` claims.
///
/// A `nonce` is compared only when [expectedNonce] is supplied; a mismatch or a
/// missing claim is rejected. `azp` is compared when [expectedAuthorizedParty]
/// is supplied. [requireNonce] rejects a token with no `nonce` even when no
/// expected value is configured.
///
/// ### See Also
/// - [JwtValidator] — exposes these options in the all-in-one validator.
/// {@endtemplate}
final class JwtNonceValidator implements OAuth2TokenValidator<JwtClaimsSet> {
  /// The nonce associated with the authentication request, if any.
  final String? expectedNonce;

  /// The authorized party (`azp`) expected for this client, if any.
  final String? expectedAuthorizedParty;

  /// Whether a `nonce` claim must be present.
  final bool requireNonce;

  /// {@macro jwt_nonce_validator}
  const JwtNonceValidator({
    this.expectedNonce,
    this.expectedAuthorizedParty,
    this.requireNonce = false,
  });

  @override
  OAuth2TokenValidatorResult validate(JwtClaimsSet token) {
    final errors = <OAuth2Error>[];
    final nonce = token.getClaim<String>('nonce');
    if (nonce == null) {
      if (requireNonce || expectedNonce != null) {
        errors.add(const OAuth2Error('invalid_token', 'JWT token has no nonce'));
      }
    } else if (expectedNonce != null && nonce != expectedNonce) {
      errors.add(const OAuth2Error('invalid_token', 'Invalid JWT nonce'));
    }

    final authorizedParty = token.getClaim<String>('azp');
    if (expectedAuthorizedParty != null && authorizedParty != expectedAuthorizedParty) {
      errors.add(const OAuth2Error('invalid_token', 'Invalid JWT authorized party'));
    }

    return errors.isEmpty
        ? OAuth2TokenValidatorResult.SUCCESS
        : OAuth2TokenValidatorResult(errors);
  }
}

/// {@template jwt_validators}
/// Factories for the standard JWT validator chain.
///
/// ### See Also
/// - [DelegatingOAuth2TokenValidator] — the composite returned here.
/// {@endtemplate}
abstract final class JwtValidators {
  const JwtValidators._();

  /// {@template jwt_validators.create_default}
  /// Builds a chain with timestamp validation plus the configured issuer and
  /// audience checks.
  ///
  /// ### Parameters
  /// - [issuer] — expected issuer; when absent the issuer check is added only
  ///   if [requireIssuer] is `true`.
  /// - [audiences] — accepted audiences; when empty the audience check is
  ///   added only if [requireAudience] is `true`.
  /// - [clockSkew] — shared timestamp tolerance.
  /// - [requireExpiration] — reject tokens without `exp`.
  /// - [requireIssuer] and [requireAudience] — reject tokens missing those
  ///   claims even when no expected value is configured.
  ///
  /// ### Returns
  /// A [DelegatingOAuth2TokenValidator] over the selected checks.
  /// {@endtemplate}
  static OAuth2TokenValidator<JwtClaimsSet> createDefault({
    String? issuer,
    Iterable<String> audiences = const [],
    Duration clockSkew = const Duration(seconds: 30),
    bool requireExpiration = true,
    bool requireIssuer = false,
    bool requireAudience = false,
  }) {
    final audienceList = audiences.toList();
    return DelegatingOAuth2TokenValidator<JwtClaimsSet>([
      JwtTimestampValidator(clockSkew: clockSkew, requireExpiration: requireExpiration),
      if (issuer != null || requireIssuer)
        JwtIssuerValidator(issuer == null ? const [] : [issuer], requireIssuer: requireIssuer),
      if (audienceList.isNotEmpty || requireAudience)
        JwtAudienceValidator(audienceList, requireAudience: requireAudience),
    ]);
  }
}

/// {@template jwt_validator}
/// Validates a decoded [JwtClaimsSet] against an explicit security policy.
///
/// This is the default [OAuth2TokenValidator] and a convenience composition of
/// the focused validators: [JwtTimestampValidator], [JwtIssuerValidator],
/// [JwtAudienceValidator] and [JwtNonceValidator], plus an optional custom
/// predicate. Every timestamp check shares one [clockSkew].
///
/// - **Fail-closed defaults:** a token without `exp` is rejected unless
///   [requireExpiration] is explicitly `false`; a token with no matching
///   audience is rejected whenever an expected audience is configured.
/// - **Required claims:** [requireIssuer] and [requireAudience] reject a token
///   that omits `iss` or `aud` even when no expected value is configured.
/// - **Exact matching:** issuer and audience are compared exactly; a token must
///   carry at least one expected audience.
/// - **Custom policy:** [customValidator] is the last gate and may inspect any
///   claim; returning `false` rejects the token.
///
/// ### See Also
/// - [JwtClaimsSet] — the claims container being validated.
/// - [OAuth2TokenValidator] — the contract users can implement instead.
///
/// ### Example
/// ```dart
/// final validator = JwtValidator(
///   expectedIssuer: 'https://issuer.example.com',
///   expectedAudience: 'orders-api',
///   clockSkew: const Duration(seconds: 30),
/// );
/// final result = validator.validate(claims);
/// if (result.hasErrors()) {
///   throw JwtValidationException(result.errors.first.description);
/// }
/// ```
/// {@endtemplate}
class JwtValidator implements OAuth2TokenValidator<JwtClaimsSet> {
  /// Expected `iss` claim, enforced when non-null.
  final String? expectedIssuer;

  /// Expected `aud` values; a token must contain at least one of them.
  final List<String> expectedAudiences;

  /// Tolerance shared by all timestamp comparisons.
  final Duration clockSkew;

  /// Whether a token without `exp` is rejected. Defaults to `true`.
  final bool requireExpiration;

  /// Optional final predicate invoked with the validated claims.
  final ClaimsValidator? customValidator;

  /// Whether a token without `iss` is rejected.
  final bool requireIssuer;

  /// Whether a token without `aud` is rejected.
  final bool requireAudience;

  /// Expected OIDC `nonce`, when the authentication request carried one.
  final String? expectedNonce;

  /// Expected OIDC `azp` (authorized party), when known.
  final String? expectedAuthorizedParty;

  /// Whether a token without `nonce` is rejected.
  final bool requireNonce;

  /// {@macro jwt_validator}
  ///
  /// ### Parameters
  /// - [expectedIssuer] — exact issuer URI to require, or `null` to skip the
  ///   issuer check.
  /// - [expectedAudience] — convenience form for a single required audience.
  /// - [expectedAudiences] — list of accepted audiences; takes precedence over
  ///   [expectedAudience] when supplied.
  /// - [clockSkew] — tolerance for `exp`, `nbf`, and `iat` checks.
  /// - [requireExpiration] — reject tokens that omit `exp` when `true`.
  /// - [customValidator] — final application-specific predicate.
  /// - [requireIssuer] and [requireAudience] — reject tokens missing those
  ///   claims even when no expected value is configured.
  /// - [expectedNonce], [expectedAuthorizedParty], [requireNonce] — OIDC
  ///   replay and party checks.
  JwtValidator({
    this.expectedIssuer,
    String? expectedAudience,
    List<String>? expectedAudiences,
    this.clockSkew = const Duration(seconds: 30),
    this.requireExpiration = true,
    this.customValidator,
    this.requireIssuer = false,
    this.requireAudience = false,
    this.expectedNonce,
    this.expectedAuthorizedParty,
    this.requireNonce = false,
  }) : expectedAudiences = expectedAudiences ?? (expectedAudience == null ? const [] : [expectedAudience]);

  /// The first expected audience, or `null` when no audience is configured.
  ///
  /// Provided for callers that only ever configure a single audience.
  String? obtainExpectedAudience() => expectedAudiences.isEmpty ? null : expectedAudiences.first;

  @override
  OAuth2TokenValidatorResult validate(JwtClaimsSet claims, {DateTime? now}) {
    final errors = <OAuth2Error>[];

    errors.addAll(
      JwtTimestampValidator(
        clockSkew: clockSkew,
        requireExpiration: requireExpiration,
      ).validate(claims, now: now).errors,
    );

    if (expectedIssuer != null || requireIssuer) {
      errors.addAll(
        JwtIssuerValidator(
          expectedIssuer == null ? const [] : [expectedIssuer!],
          requireIssuer: requireIssuer,
        ).validate(claims).errors,
      );
    }

    if (expectedAudiences.isNotEmpty || requireAudience) {
      errors.addAll(
        JwtAudienceValidator(
          expectedAudiences,
          requireAudience: requireAudience,
        ).validate(claims).errors,
      );
    }

    if (expectedNonce != null || expectedAuthorizedParty != null || requireNonce) {
      errors.addAll(
        JwtNonceValidator(
          expectedNonce: expectedNonce,
          expectedAuthorizedParty: expectedAuthorizedParty,
          requireNonce: requireNonce,
        ).validate(claims).errors,
      );
    }

    if (customValidator != null && !customValidator!(claims)) {
      errors.add(const OAuth2Error('invalid_token', 'JWT failed custom validation'));
    }

    return errors.isEmpty
        ? OAuth2TokenValidatorResult.SUCCESS
        : OAuth2TokenValidatorResult(errors);
  }
}
