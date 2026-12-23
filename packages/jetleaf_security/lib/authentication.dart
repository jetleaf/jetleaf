/// 🔐 **Jetleaf Authentication & Session Security**
///
/// This library aggregates the contracts and implementations that establish
/// *who* is making a request. It covers credential tokens, authentication
/// managers and providers, outcome observability, and stateful session
/// handling — the foundation on which authorization decisions are made.
///
/// The pieces fit together in a predictable pipeline:
/// - **Tokens** such as [UsernamePasswordAuthenticationToken] and
///   [AnonymousAuthenticationToken] carry a principal, credentials, and the
///   authorities that have been granted.
/// - **Providers** such as [AuthenticationProvider] and
///   [DaoAuthenticationProvider] validate a specific token shape.
/// - **Managers** such as [AuthenticationManager] and [ProviderManager] drive
///   providers in order and return a fully populated token.
/// - **Observability** through [AuthenticationEventPublisher] reports successes
///   and failures without changing the outcome.
/// - **Sessions** through [SessionRegistry], [SessionInformation], and the
///   session strategies keep stateful principals safe from fixation and
///   trackable across requests.
///
/// ---
///
/// ## 📦 Exports Categorization
///
/// ### 🎫 Authentication Tokens
/// - `Authentication` — the core token contract that every token implements.
/// - [UsernamePasswordAuthenticationToken] — username/password presentation and authenticated result token.
/// - [AnonymousAuthenticationToken] — placeholder identity for requests without credentials.
///
/// ### 🧭 Managers & Providers
/// - [AuthenticationManager] — contract for processing an authentication request.
/// - [ProviderManager] — iterates supporting providers, optionally delegating to a parent manager.
/// - [AuthenticationProvider] — contract for a provider that handles a specific token type.
/// - [DaoAuthenticationProvider] — validates credentials against a user-details store and password encoder.
///
/// ### 📣 Outcome Observability
/// - [AuthenticationEvent] — base type for authentication lifecycle events.
/// - [AuthenticationSuccessEvent] — emitted after credentials are verified.
/// - [AuthenticationFailureEvent] — emitted with the exception that caused a failure.
/// - [AuthenticationEventPublisher] — sink for authentication outcomes.
/// - [NoOpAuthenticationEventPublisher] — default publisher that discards events.
///
/// ### 🍪 Remember-Me
/// - [RememberMeServices] and its hash-based and persistent implementations.
/// - [RememberMeAuthenticationToken] — authenticated token carrying the
///   remember-me marker.
/// - [PersistentTokenRepository], [RememberMeToken] and
///   [InMemoryTokenRepositoryImpl] — server-side series/token storage.
///
/// ### 🪪 External Authentication Mechanisms
/// - **X.509** — [X509AuthenticationToken],
///   [X509AuthenticationProvider], [X509Certificate] and its decoder,
///   extractor, authority mapper, distinguished-name model and revocation
///   checker establish an identity from a client certificate.
/// - **CAS** — [CasServiceTicketAuthenticationToken], [CasAuthenticationProvider],
///   [CasTicketValidator], [CasResponseParser] and [CasAssertion] validate a
///   Central Authentication Service ticket.
/// - **LDAP** — [LdapAuthenticationProvider], [LdapConnection], [LdapFilter],
///   the BER codec and [LdapException] bind against a directory server.
/// - **SAML 2.0** — [Saml2AuthenticationProvider], [Saml2Assertion],
///   [Saml2AssertionValidator], [Saml2RelyingPartyRegistration] and
///   [Saml2ReplayCache] consume a signed assertion from an identity provider.
/// - **JAAS** — [JaasAuthenticationProvider] and [JaasLoginModule] adapt a
///   pluggable login-module stack.
///
/// ### 🍪 Session Handling
/// - [SessionAuthenticationStrategy] — hook run after a successful authentication in a stateful policy.
/// - [NullAuthenticatedSessionStrategy] — no-op strategy for stateless flows.
/// - [CompositeSessionAuthenticationStrategy] — runs several strategies in order.
/// - [ChangeSessionIdAuthenticationStrategy] — migrates session state into a fresh session.
/// - [SessionFixationProtectionStrategy] — convenience alias for session-fixation protection.
/// - [SessionInformation] — record of one principal's session.
/// - [SessionRegistry] — tracks sessions per principal for concurrency control.
///
/// ---
///
/// ## 🎯 Usage Example
///
/// ```dart
/// import 'package:jetleaf_security/jetleaf_security.dart';
///
/// void main() async {
///   final manager = ProviderManager([
///     DaoAuthenticationProvider(
///       userDetailsService: myUserDetailsService,
///       passwordEncoder: myPasswordEncoder,
///     ),
///   ]);
///
///   final request = UsernamePasswordAuthenticationToken.unauthenticated(
///     principal: 'alice',
///     credentials: 's3cret',
///   );
///
///   final authenticated = await manager.authenticate(request);
///   print('${authenticated.name} is trusted: ${authenticated.isAuthenticated}');
/// }
/// ```
library;

export './src/authentication/core/anonymous_authentication_token.dart';
export './src/authentication/core/authentication_event_publisher.dart';
export './src/authentication/core/authentication_manager.dart';
export './src/authentication/core/authentication_provider.dart';
export './src/authentication/core/dao_authentication_provider.dart';
export './src/authentication/core/provider_manager.dart';
export './src/authentication/remember_me/remember_me_authentication_token.dart';
export './src/authentication/remember_me/remember_me_services.dart';
export './src/authentication/remember_me/remember_me_token_repository.dart';
export './src/authentication/session/session_authentication_strategy.dart';
export './src/authentication/session/session_fixation_protection_strategy.dart';
export './src/authentication/session/session_registry.dart';
export './src/authentication/core/username_password_authentication_token.dart';

// External authentication mechanisms. Each directory is a self-contained
// protocol family; exporting them here lets an application import a single
// barrel for both the core pipeline and the mechanism it configures.
export './src/authentication/cas/cas_assertion.dart';
export './src/authentication/cas/cas_authentication_provider.dart';
export './src/authentication/cas/cas_authentication_token.dart';
export './src/authentication/cas/cas_exception.dart';
export './src/authentication/cas/cas_response_parser.dart';
export './src/authentication/cas/cas_ticket_validator.dart';
export './src/authentication/jaas/jaas_authentication_provider.dart';
export './src/authentication/jaas/jaas_login_module.dart';
export './src/authentication/ldap/ldap_authentication_provider.dart';
export './src/authentication/ldap/ldap_ber.dart';
export './src/authentication/ldap/ldap_connection.dart';
export './src/authentication/ldap/ldap_exception.dart';
export './src/authentication/ldap/ldap_filter.dart';
export './src/authentication/saml/saml2_assertion.dart';
export './src/authentication/saml/saml2_assertion_validator.dart';
export './src/authentication/saml/saml2_authentication_provider.dart';
export './src/authentication/saml/saml2_relying_party_registration.dart';
export './src/authentication/saml/saml2_replay_cache.dart';
export './src/authentication/x509/x509_authentication_provider.dart';
export './src/authentication/x509/x509_authentication_token.dart';
export './src/authentication/x509/x509_authority_mapper.dart';
export './src/authentication/x509/x509_certificate.dart';
export './src/authentication/x509/x509_certificate_decoder.dart';
export './src/authentication/x509/x509_certificate_exception.dart';
export './src/authentication/x509/x509_certificate_extractor.dart';
export './src/authentication/x509/x509_distinguished_name.dart';
export './src/authentication/x509/x509_revocation_checker.dart';