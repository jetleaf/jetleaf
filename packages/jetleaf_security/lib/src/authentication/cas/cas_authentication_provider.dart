import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';
import '../core/authentication_provider.dart';
import './cas_assertion.dart';
import './cas_authentication_token.dart';
import './cas_ticket_validator.dart';

/// {@template cas_authorities_populator}
/// Derives granted authorities from a validated [CasAssertion].
///
/// CAS attributes are free-form, so the meaning of a group or role attribute
/// is a deployment decision. The contract keeps that policy outside the
/// provider.
///
/// ### See Also
/// - [AttributeCasAuthoritiesPopulator] — the default implementation.
/// {@endtemplate}
abstract interface class CasAuthoritiesPopulator {
  /// {@template cas_authorities_populator.get_authorities}
  /// Returns the authorities for [assertion].
  ///
  /// ### Parameters
  /// - [assertion] — a successfully validated assertion.
  ///
  /// ### Returns
  /// A possibly empty authority set.
  /// {@endtemplate}
  Set<GrantedAuthority> obtainAuthorities(CasAssertion assertion);
}

/// {@template attribute_cas_authorities_populator}
/// [CasAuthoritiesPopulator] that maps selected attributes to role authorities.
///
/// Every value of every attribute in [roleAttributes] becomes
/// `rolePrefix + value`. With the defaults, an attribute
/// `memberOf: [admin, staff]` yields `ROLE_admin` and `ROLE_staff`. Missing
/// attributes are ignored.
///
/// ### Example
/// ```dart
/// final populator = AttributeCasAuthoritiesPopulator();
/// final authorities = populator.obtainAuthorities(assertion);
/// ```
///
/// ### See Also
/// - [CasAuthoritiesPopulator] — the contract.
/// {@endtemplate}
final class AttributeCasAuthoritiesPopulator
    implements CasAuthoritiesPopulator {
  /// Attribute names whose values become authorities.
  final List<String> roleAttributes;

  /// Prefix prepended to each authority.
  final String rolePrefix;

  /// {@macro attribute_cas_authorities_populator}
  ///
  /// ### Parameters
  /// - [roleAttributes] — attribute names to read; defaults to `memberOf` and
  ///   `roles`.
  /// - [rolePrefix] — authority prefix; defaults to `ROLE_`.
  const AttributeCasAuthoritiesPopulator({
    this.roleAttributes = const ['memberOf', 'roles'],
    this.rolePrefix = 'ROLE_',
  });

  @override
  Set<GrantedAuthority> obtainAuthorities(CasAssertion assertion) {
    final authorities = <GrantedAuthority>{};
    for (final attribute in roleAttributes) {
      for (final value in assertion.principal.valuesFor(attribute)) {
        final role = value.trim();
        if (role.isNotEmpty) {
          authorities.add(SimpleGrantedAuthority('$rolePrefix$role'));
        }
      }
    }
    return authorities;
  }
}

/// {@template cas_authentication_provider}
/// [AuthenticationProvider] that validates CAS tickets.
///
/// It accepts [CasServiceTicketAuthenticationToken]s, asks the configured
/// [ticketValidator] to validate the service or proxy ticket, maps authorities
/// through [authoritiesPopulator] and returns a verified token whose principal
/// is the CAS principal.
///
/// ### Contract and invariants
/// - [supports] accepts [CasServiceTicketAuthenticationToken] and subclasses.
/// - An empty ticket throws [BadCredentialsException].
/// - A proxy token (one with a target service) is validated through
///   [CasTicketValidator.validateProxyTicket], otherwise through
///   [CasTicketValidator.validateServiceTicket].
/// - Failures from the validator propagate unchanged.
///
/// ### Example
/// ```dart
/// final provider = CasAuthenticationProvider(
///   ticketValidator: validator,
///   authoritiesPopulator: const AttributeCasAuthoritiesPopulator(),
/// );
/// ```
///
/// ### See Also
/// - [CasServiceTicketAuthenticationToken] — the token.
/// - [CasTicketValidator] — the validation seam.
/// - [CasAuthoritiesPopulator] — the authority policy seam.
/// {@endtemplate}
final class CasAuthenticationProvider implements AuthenticationProvider {
  /// Validates tickets.
  final CasTicketValidator ticketValidator;

  /// Maps assertions to authorities.
  final CasAuthoritiesPopulator authoritiesPopulator;

  /// {@macro cas_authentication_provider}
  ///
  /// ### Parameters
  /// - [ticketValidator] — the CAS validation client.
  /// - [authoritiesPopulator] — the authority policy; defaults to
  ///   [AttributeCasAuthoritiesPopulator].
  CasAuthenticationProvider({
    required this.ticketValidator,
    CasAuthoritiesPopulator? authoritiesPopulator,
  }) : authoritiesPopulator =
           authoritiesPopulator ?? const AttributeCasAuthoritiesPopulator();

  @override
  bool supports(Authentication authentication) =>
      authentication is CasServiceTicketAuthenticationToken;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! CasServiceTicketAuthenticationToken) {
      return null;
    }
    final ticket = authentication.ticket;
    if (ticket == null || ticket.isEmpty) {
      throw BadCredentialsException('CAS ticket must not be empty');
    }

    final CasAssertion assertion;
    if (authentication.isProxy()) {
      assertion = await ticketValidator.validateProxyTicket(
        ticket,
        targetService: authentication.targetService!,
        proxyGrantingTicket: authentication.proxyGrantingTicket,
      );
    } else {
      assertion = await ticketValidator.validateServiceTicket(
        ticket,
        serviceUrl: authentication.serviceUrl,
      );
    }

    return CasServiceTicketAuthenticationToken.authenticated(
      assertion: assertion,
      authorities: authoritiesPopulator.obtainAuthorities(assertion),
      ticket: ticket,
      serviceUrl: authentication.serviceUrl,
      targetService: authentication.targetService,
      proxyGrantingTicket:
          authentication.proxyGrantingTicket ?? assertion.proxyGrantingTicket,
      details: authentication.details,
    );
  }
}
