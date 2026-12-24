import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';
import '../core/authentication_provider.dart';
import './saml2_assertion.dart';
import './saml2_assertion_validator.dart';
import './saml2_replay_cache.dart';
import './saml2_relying_party_registration.dart';

/// {@template saml2_authentication_token}
/// An [Authentication] carrying a raw SAML 2.0 response.
///
/// The unauthenticated form holds the base64 response and the registration id
/// that decides trust. The authenticated form holds the validated
/// [Saml2Assertion] as principal and the mapped authorities. Trust is one-way:
/// only [Saml2AuthenticationToken.authenticated] grants it and the
/// [updateAuthenticated] method can only revoke it.
///
/// ### Contract and invariants
/// - [samlResponse] is the credential and is cleared by [eraseCredentials].
/// - [registrationId] selects the [Saml2RelyingPartyRegistration].
/// - Equality covers the registration, relay state, assertion, principal and
///   authorities, not the mutable response or trust flag.
///
/// ### See Also
/// - [Saml2AuthenticationProvider] — validates the token.
/// {@endtemplate}
class Saml2AuthenticationToken
    with EqualsAndHashCode
    implements Authentication {
  /// The raw base64 response, or `null` after [eraseCredentials].
  String? samlResponse;

  /// Registration that decides trust.
  final String registrationId;

  /// Optional relay state echoed by the identity provider.
  final String? relayState;

  /// The validated assertion; `null` until validation succeeds.
  final Saml2Assertion? assertion;

  final Object? principal;
  @override
  Object? obtainPrincipal() => principal;

  final Set<GrantedAuthority> authorities;
  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  final Object? details;
  @override
  Object? obtainDetails() => details;

  bool _isAuthenticated;

  /// {@macro saml2_authentication_token}
  ///
  /// ### Parameters
  /// - [samlResponse] and [registrationId] — the presented response and trust
  ///   selector.
  /// - [relayState] and [details] — optional context.
  Saml2AuthenticationToken({
    required this.samlResponse,
    required this.registrationId,
    this.relayState,
    this.details,
  }) : assertion = null,
       principal = null,
       authorities = const {},
       _isAuthenticated = false;

  /// Creates a verified token.
  ///
  /// ### Parameters
  /// - [assertion] and [registrationId] — the validated identity and its
  ///   registration.
  /// - [authorities] — mapped authorities; copied unmodifiable.
  /// - [samlResponse], [relayState] and [details] — optional origin for
  ///   auditing.
  Saml2AuthenticationToken.authenticated({
    required this.assertion,
    required this.registrationId,
    Set<GrantedAuthority> authorities = const {},
    this.samlResponse,
    this.relayState,
    this.details,
  }) : principal = assertion,
       authorities = Set.unmodifiable(authorities),
       _isAuthenticated = true;

  @override
  Object? obtainCredentials() => samlResponse;

  @override
  bool isAuthenticated() => _isAuthenticated;

  @override
  void updateAuthenticated(bool value) {
    checkAuthenticationRevocation(value);
    _isAuthenticated = false;
  }

  @override
  String obtainName() {
    final identity = principal;
    if (identity is Saml2Assertion) return identity.nameId;
    return identity?.toString() ?? '';
  }

  @override
  void eraseCredentials() {
    samlResponse = null;
  }

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    registrationId,
    relayState,
    assertion,
    principal,
    authorities,
    details,
  ];
}

/// {@template saml2_authorities_mapper}
/// Derives granted authorities from a validated [Saml2Assertion].
///
/// SAML attributes are free-form, so the meaning of a group or role attribute
/// is a deployment decision. The mapper keeps that policy outside the provider.
///
/// ### See Also
/// - [AttributeSaml2AuthoritiesMapper] — the default implementation.
/// {@endtemplate}
abstract interface class Saml2AuthoritiesMapper {
  /// {@template saml2_authorities_mapper.map}
  /// Maps [assertion] to authorities.
  ///
  /// ### Parameters
  /// - [assertion] — a validated assertion.
  ///
  /// ### Returns
  /// A possibly empty authority set.
  /// {@endtemplate}
  Set<GrantedAuthority> map(Saml2Assertion assertion);
}

/// {@template attribute_saml2_authorities_mapper}
/// [Saml2AuthoritiesMapper] that maps selected attributes to role authorities.
///
/// Every value of every attribute in [roleAttributes] becomes
/// `rolePrefix + value`. Missing attributes are ignored.
///
/// ### Example
/// ```dart
/// final mapper = AttributeSaml2AuthoritiesMapper(roleAttributes: ['groups']);
/// ```
///
/// ### See Also
/// - [Saml2AuthoritiesMapper] — the contract.
/// {@endtemplate}
final class AttributeSaml2AuthoritiesMapper implements Saml2AuthoritiesMapper {
  /// Attribute names whose values become authorities.
  final List<String> roleAttributes;

  /// Authority prefix.
  final String rolePrefix;

  /// {@macro attribute_saml2_authorities_mapper}
  ///
  /// ### Parameters
  /// - [roleAttributes] — defaults to `memberOf`, `roles` and `Role`.
  /// - [rolePrefix] — defaults to `ROLE_`.
  const AttributeSaml2AuthoritiesMapper({
    this.roleAttributes = const ['memberOf', 'roles', 'Role'],
    this.rolePrefix = 'ROLE_',
  });

  @override
  Set<GrantedAuthority> map(Saml2Assertion assertion) {
    final authorities = <GrantedAuthority>{};
    for (final attribute in roleAttributes) {
      for (final value in assertion.valuesFor(attribute)) {
        final role = value.trim();
        if (role.isNotEmpty) {
          authorities.add(SimpleGrantedAuthority('$rolePrefix$role'));
        }
      }
    }
    return authorities;
  }
}

/// {@template saml2_authentication_provider}
/// [AuthenticationProvider] that orchestrates SAML response validation.
///
/// It accepts [Saml2AuthenticationToken]s, resolves the registration, delegates
/// XML parsing and signature verification to the supplied
/// [Saml2AssertionValidator], enforces audience and time conditions, rejects
/// replayed assertion ids through the [Saml2ReplayCache], maps authorities and
/// returns a verified token.
///
/// ### Contract and invariants
/// - [supports] accepts [Saml2AuthenticationToken] and subclasses.
/// - A missing response or unknown registration throws
///   [Saml2AuthenticationException].
/// - A non-empty audience set must contain the registration
///   [Saml2RelyingPartyRegistration.entityId], or the assertion is rejected with
///   code `audience_mismatch`.
/// - An assertion outside its time window (widened by the registration
///   tolerance) is rejected with code `invalid_assertion`.
/// - A replayed assertion id is rejected with code `replay`.
/// - An accepted assertion is recorded until `notOnOrAfter`, or for one hour
///   when the assertion states no expiry.
///
/// ### Example
/// ```dart
/// final provider = Saml2AuthenticationProvider(
///   validator: myXmlValidator,
///   registrations: repository,
/// );
/// ```
///
/// ### See Also
/// - [Saml2AssertionValidator] — the XML-facing seam.
/// - [Saml2ReplayCache] and [Saml2AuthoritiesMapper] — the other seams.
/// {@endtemplate}
final class Saml2AuthenticationProvider implements AuthenticationProvider {
  /// Validates and extracts assertions.
  final Saml2AssertionValidator validator;

  /// Resolves registrations by id.
  final Saml2RelyingPartyRegistrationRepository registrations;

  /// Replay detector; defaults to [InMemorySaml2ReplayCache].
  final Saml2ReplayCache replayCache;

  /// Maps assertions to authorities; defaults to
  /// [AttributeSaml2AuthoritiesMapper].
  final Saml2AuthoritiesMapper authoritiesMapper;

  /// Time source; defaults to [DateTime.now].
  final DateTime Function() clock;

  /// {@macro saml2_authentication_provider}
  ///
  /// ### Parameters
  /// - [validator] and [registrations] — required collaborators.
  /// - [replayCache], [authoritiesMapper] and [clock] — optional overrides.
  Saml2AuthenticationProvider({
    required this.validator,
    required this.registrations,
    Saml2ReplayCache? replayCache,
    Saml2AuthoritiesMapper? authoritiesMapper,
    DateTime Function()? clock,
  }) : replayCache =
           replayCache ??
           InMemorySaml2ReplayCache(clock: clock ?? DateTime.now),
       authoritiesMapper =
           authoritiesMapper ?? const AttributeSaml2AuthoritiesMapper(),
       clock = clock ?? DateTime.now;

  @override
  bool supports(Authentication authentication) =>
      authentication is Saml2AuthenticationToken;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! Saml2AuthenticationToken) {
      return null;
    }
    final response = authentication.samlResponse;
    if (response == null || response.isEmpty) {
      throw Saml2AuthenticationException(
        'invalid_response',
        message: 'SAML response must not be empty',
      );
    }
    final registration = registrations.findByRegistrationId(
      authentication.registrationId,
    );
    if (registration == null) {
      throw Saml2AuthenticationException(
        'registration_not_found',
        message: 'No SAML registration for ${authentication.registrationId}',
      );
    }

    final assertion = await validator.validate(
      samlResponse: response,
      registration: registration,
    );
    final now = clock().toUtc();

    if (assertion.audiences.isNotEmpty &&
        !assertion.isForAudience(registration.entityId)) {
      throw Saml2AuthenticationException(
        'audience_mismatch',
        message: 'Assertion is not addressed to ${registration.entityId}',
      );
    }
    if (!assertion.isValidAt(
      now,
      clockSkew: registration.assertionValidityTolerance,
    )) {
      throw Saml2AuthenticationException(
        'invalid_assertion',
        message: 'Assertion is outside its validity window',
      );
    }
    if (replayCache.contains(assertion.id)) {
      throw Saml2AuthenticationException(
        'replay',
        message: 'Assertion ${assertion.id} has already been used',
      );
    }
    replayCache.add(
      assertion.id,
      assertion.notOnOrAfter ??
          now
              .add(registration.assertionValidityTolerance)
              .add(const Duration(hours: 1)),
    );

    return Saml2AuthenticationToken.authenticated(
      assertion: assertion,
      registrationId: registration.registrationId,
      authorities: authoritiesMapper.map(assertion),
      samlResponse: response,
      relayState: authentication.relayState,
      details: authentication.details,
    );
  }
}
