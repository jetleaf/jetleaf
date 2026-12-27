import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../core/identity/granted_authority.dart';
import './cas_assertion.dart';

/// {@template cas_service_ticket_authentication_token}
/// An [Authentication] carrying a CAS service or proxy ticket.
///
/// The unauthenticated form holds the ticket, the service it was issued for and
/// optional proxy parameters. After the CAS server validates it, the
/// authenticated form carries the [CasAssertion] as principal and the mapped
/// authorities. Trust is one-way: only
/// [CasServiceTicketAuthenticationToken.authenticated] grants it and the
/// [updateAuthenticated] method can only revoke it.
///
/// ### Contract and invariants
/// - [ticket] is the raw credential and is cleared by [eraseCredentials].
/// - [targetService] being non-null marks a proxy-ticket flow.
/// - Equality covers the service parameters, assertion, principal and
///   authorities but not the mutable ticket or trust flag.
///
/// ### Example
/// ```dart
/// final attempt = CasServiceTicketAuthenticationToken(
///   ticket: 'ST-1-abc',
///   serviceUrl: 'https://app.example.com/login',
/// );
/// final verified = await provider.authenticate(attempt);
/// ```
///
/// ### See Also
/// - [CasAuthenticationProvider] is documented separately; this token only
///   carries its input and output.
/// {@endtemplate}
class CasServiceTicketAuthenticationToken
    with EqualsAndHashCode
    implements Authentication {
  /// The raw ticket, or `null` after [eraseCredentials].
  String? ticket;

  /// The service the ticket was issued for.
  final String? serviceUrl;

  /// The target service for a proxy-ticket flow, or `null`.
  final String? targetService;

  /// The proxy-granting ticket, when the flow uses one.
  final String? proxyGrantingTicket;

  /// The CAS assertion; `null` until validated.
  final CasAssertion? assertion;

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

  /// {@macro cas_service_ticket_authentication_token}
  ///
  /// ### Parameters
  /// - [ticket] — the raw ticket.
  /// - [serviceUrl] — the service URL.
  /// - [targetService] and [proxyGrantingTicket] — optional proxy parameters.
  /// - [details] — optional request context.
  CasServiceTicketAuthenticationToken({
    required this.ticket,
    this.serviceUrl,
    this.targetService,
    this.proxyGrantingTicket,
    this.details,
  }) : assertion = null,
       principal = null,
       authorities = const {},
       _isAuthenticated = false;

  /// Creates a verified token.
  ///
  /// ### Parameters
  /// - [assertion] — the validated CAS assertion.
  /// - [authorities] — mapped authorities; copied unmodifiable.
  /// - [ticket] and [serviceUrl] — optional origin for auditing.
  /// - [targetService] and [proxyGrantingTicket] — optional proxy origin.
  /// - [details] — optional request context.
  CasServiceTicketAuthenticationToken.authenticated({
    required this.assertion,
    Set<GrantedAuthority> authorities = const {},
    this.ticket,
    this.serviceUrl,
    this.targetService,
    this.proxyGrantingTicket,
    this.details,
  }) : principal = assertion?.principal,
       authorities = Set.unmodifiable(authorities),
       _isAuthenticated = true;

  /// Whether this token asks for proxy-ticket validation.
  bool isProxy() => targetService != null;

  @override
  Object? obtainCredentials() => ticket;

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
    if (identity is CasPrincipal) return identity.name;
    return identity?.toString() ?? '';
  }

  @override
  void eraseCredentials() {
    ticket = null;
  }

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    serviceUrl,
    targetService,
    proxyGrantingTicket,
    assertion,
    principal,
    authorities,
    details,
  ];
}
