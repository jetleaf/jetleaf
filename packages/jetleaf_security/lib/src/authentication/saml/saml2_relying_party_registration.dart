import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template saml2_relying_party_registration}
/// The static configuration of one service provider (relying party) and the
/// identity provider it trusts.
///
/// A SAML response is only meaningful relative to a registration: it decides
/// which assertion consumer endpoint is expected, which entity ids are valid
/// and which certificates may have signed the response. The object is
/// immutable and value-comparable so it can be cached per deployment.
///
/// ### Contract and invariants
/// - [registrationId] identifies the registration inside this application.
/// - [entityId] is the service provider entity id and normally appears as an
///   assertion audience.
/// - [assertingPartyEntityId] is the expected assertion issuer.
/// - [verificationCertificatePems] holds the identity provider signing
///   certificates as PEM text; the set may be empty only when signature
///   verification is handled elsewhere.
/// - [assertionValidityTolerance] is the clock skew allowed around assertion
///   time conditions.
///
/// ### Example
/// ```dart
/// final registration = Saml2RelyingPartyRegistration(
///   registrationId: 'okta',
///   entityId: 'https://app.example.com/saml/metadata',
///   assertionConsumerServiceUrl: Uri.parse('https://app.example.com/saml/acs'),
///   assertingPartyEntityId: 'http://www.okta.com/exk123',
///   verificationCertificatePems: {idpCertificatePem},
/// );
/// ```
///
/// ### See Also
/// - [Saml2RelyingPartyRegistrationRepository] — lookup by id or entity id.
/// {@endtemplate}
final class Saml2RelyingPartyRegistration with EqualsAndHashCode {
  /// Application-local registration identifier.
  final String registrationId;

  /// Service provider entity id.
  final String entityId;

  /// Endpoint that receives the SAML response.
  final Uri assertionConsumerServiceUrl;

  /// Identity provider entity id expected as the assertion issuer.
  final String assertingPartyEntityId;

  /// Optional single logout endpoint.
  final Uri? singleLogoutServiceUrl;

  /// Identity provider signing certificates as PEM text.
  final Set<String> verificationCertificatePems;

  /// Whether the assertion itself must be signed.
  final bool wantAssertionsSigned;

  /// Whether the surrounding response must be signed.
  final bool wantResponseSigned;

  /// Clock skew tolerated around assertion time conditions.
  final Duration assertionValidityTolerance;

  /// Expected `NameID` format, when one is required.
  final String? nameIdFormat;

  /// {@macro saml2_relying_party_registration}
  ///
  /// ### Parameters
  /// - [registrationId], [entityId], [assertionConsumerServiceUrl] and
  ///   [assertingPartyEntityId] — required identity.
  /// - [singleLogoutServiceUrl], [nameIdFormat] — optional endpoints and format.
  /// - [verificationCertificatePems] — trusted certificates; copied
  ///   unmodifiable.
  /// - [wantAssertionsSigned] and [wantResponseSigned] — defaults to `true`.
  /// - [assertionValidityTolerance] — defaults to two minutes.
  Saml2RelyingPartyRegistration({
    required this.registrationId,
    required this.entityId,
    required this.assertionConsumerServiceUrl,
    required this.assertingPartyEntityId,
    this.singleLogoutServiceUrl,
    Set<String> verificationCertificatePems = const {},
    this.wantAssertionsSigned = true,
    this.wantResponseSigned = true,
    this.assertionValidityTolerance = const Duration(minutes: 2),
    this.nameIdFormat,
  }) : verificationCertificatePems = Set.unmodifiable(
         verificationCertificatePems,
       );

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    registrationId,
    entityId,
    assertionConsumerServiceUrl,
    assertingPartyEntityId,
    singleLogoutServiceUrl,
    verificationCertificatePems,
    wantAssertionsSigned,
    wantResponseSigned,
    assertionValidityTolerance,
    nameIdFormat,
  ];
}

/// {@template saml2_relying_party_registration_repository}
/// Looks up [Saml2RelyingPartyRegistration]s.
///
/// An application that trusts several identity providers keeps one
/// registration per provider and resolves the right one from the request path
/// or a relay state. The repository is the seam for that lookup.
///
/// ### See Also
/// - [InMemorySaml2RelyingPartyRegistrationRepository] — a map-backed default.
/// {@endtemplate}
abstract interface class Saml2RelyingPartyRegistrationRepository {
  /// {@template saml2_relying_party_registration_repository.find_by_registration_id}
  /// Returns the registration with [registrationId], or `null`.
  /// {@endtemplate}
  Saml2RelyingPartyRegistration? findByRegistrationId(String registrationId);

  /// {@template saml2_relying_party_registration_repository.find_by_entity_id}
  /// Returns the first registration whose service provider entity id is
  /// [entityId], or `null`.
  /// {@endtemplate}
  Saml2RelyingPartyRegistration? findByEntityId(String entityId);

  /// {@template saml2_relying_party_registration_repository.find_all}
  /// Returns every registration.
  /// {@endtemplate}
  Iterable<Saml2RelyingPartyRegistration> findAll();
}

/// {@template in_memory_saml2_relying_party_registration_repository}
/// [Saml2RelyingPartyRegistrationRepository] backed by an in-memory map.
///
/// Registrations are indexed by both [Saml2RelyingPartyRegistration.registrationId]
/// and service provider entity id. Duplicate ids replace the earlier value, so
/// the last registration supplied wins.
///
/// ### Example
/// ```dart
/// final repository = InMemorySaml2RelyingPartyRegistrationRepository([
///   registration,
/// ]);
/// ```
///
/// ### See Also
/// - [Saml2RelyingPartyRegistrationRepository] — the contract.
/// {@endtemplate}
final class InMemorySaml2RelyingPartyRegistrationRepository
    implements Saml2RelyingPartyRegistrationRepository {
  final Map<String, Saml2RelyingPartyRegistration> _byRegistrationId;
  final Map<String, Saml2RelyingPartyRegistration> _byEntityId;

  /// {@macro in_memory_saml2_relying_party_registration_repository}
  ///
  /// ### Parameters
  /// - [registrations] — the initial registrations; later duplicates replace
  ///   earlier ones.
  InMemorySaml2RelyingPartyRegistrationRepository(
    Iterable<Saml2RelyingPartyRegistration> registrations,
  ) : _byRegistrationId = {},
      _byEntityId = {} {
    for (final registration in registrations) {
      _byRegistrationId[registration.registrationId] = registration;
      _byEntityId[registration.entityId] = registration;
    }
  }

  @override
  Saml2RelyingPartyRegistration? findByRegistrationId(String registrationId) =>
      _byRegistrationId[registrationId];

  @override
  Saml2RelyingPartyRegistration? findByEntityId(String entityId) =>
      _byEntityId[entityId];

  @override
  Iterable<Saml2RelyingPartyRegistration> findAll() => _byRegistrationId.values;
}
