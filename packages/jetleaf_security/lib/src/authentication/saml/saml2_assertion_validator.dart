import '../../core/shared/exceptions.dart';
import './saml2_assertion.dart';
import './saml2_relying_party_registration.dart';

/// {@template saml2_authentication_exception}
/// A SAML 2.0 response could not be accepted.
///
/// [code] is a stable, local reason such as `invalid_response`,
/// `invalid_signature`, `invalid_assertion`, `audience_mismatch`,
/// `registration_not_found` or `replay`. [statusCode] carries the SAML status
/// URI when the response itself reported a failure.
///
/// ### See Also
/// - [AuthenticationException] — the parent category.
/// {@endtemplate}
class Saml2AuthenticationException extends AuthenticationException {
  /// Stable local reason code.
  final String code;

  /// SAML status code from the response, when present.
  final String? statusCode;

  /// {@macro saml2_authentication_exception}
  ///
  /// ### Parameters
  /// - [code] — the local reason.
  /// - [message] — optional human-readable detail.
  /// - [statusCode] — optional SAML status URI.
  /// - [cause] — optional underlying error.
  Saml2AuthenticationException(
    this.code, {
    String? message,
    this.statusCode,
    Object? cause,
  }) : super(message ?? code, cause);
}

/// {@template saml2_assertion_validator}
/// Validates a SAML 2.0 response and extracts its assertion.
///
/// This package has no XML parser dependency, so the contract is the whole of
/// the XML-facing work: an implementation must parse the response, verify the
/// XML signature against the registration certificates, check the status,
/// issuer, audience, destination and time conditions, and return the
/// [Saml2Assertion] model. Everything after that - replay detection, authority
/// mapping, token creation - is implemented in this package.
///
/// ### Documented gap
/// No default validator is provided. Parsing XML safely needs a real XML
/// parser (not a regular expression), and XML signature verification needs
/// canonicalization plus the registered algorithms. Adding either by hand would
/// be insecure. Supply an implementation backed by an XML library; the rest of
/// the SAML flow works unchanged.
///
/// ### Contract and invariants
/// - A rejected response throws [Saml2AuthenticationException].
/// - A returned assertion is already signature-checked and inside its time
///   window as decided by the implementation.
/// - The validator never returns `null`.
///
/// ### See Also
/// - [Saml2Assertion] — the model this validator extracts.
/// - [Saml2RelyingPartyRegistration] — the trust configuration.
/// {@endtemplate}
abstract interface class Saml2AssertionValidator {
  /// {@template saml2_assertion_validator.validate}
  /// Validates [samlResponse] for [registration] and returns its assertion.
  ///
  /// ### Parameters
  /// - [samlResponse] — the base64 `SAMLResponse` value received from the
  ///   identity provider.
  /// - [registration] — the relying-party configuration that decides trust.
  ///
  /// ### Returns
  /// The validated assertion.
  ///
  /// ### Throws
  /// [Saml2AuthenticationException] when the response is malformed, unsigned,
  /// signed by an untrusted key, for another audience or outside its validity
  /// window.
  /// {@endtemplate}
  Future<Saml2Assertion> validate({
    required String samlResponse,
    required Saml2RelyingPartyRegistration registration,
  });
}
