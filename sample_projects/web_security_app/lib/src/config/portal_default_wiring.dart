import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import '../domain/portal_documents.dart';
import '../security/portal_users.dart';
import '../support/fake_servers.dart';
import '../support/portal_constants.dart';
import '../support/wiring_probe.dart';

/// Default wiring for the sample.
@Configuration()
@Profile(['default'])
class PortalDefaultWiring {
  const PortalDefaultWiring();

  @Pod(value: 'portal.userDetailsService')
  UserDetailsService userDetailsService(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager(PortalUsers.create(encoder));

  @Pod(value: 'portal.roleHierarchy')
  RoleHierarchy roleHierarchy() => RoleHierarchy('''
    ROLE_ADMIN > ROLE_AUDITOR
    ROLE_AUDITOR > ROLE_USER
  ''');

  @Pod(value: 'portal.authenticationManager')
  AuthenticationManager authenticationManager(
    UserDetailsService users,
    PasswordEncoder encoder,
    AuthenticationEventPublisher eventPublisher,
  ) =>
      ProviderManager(
        [DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder)],
        eventPublisher: eventPublisher,
      );

  @Pod(value: 'portal.jwtTokenProvider')
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: PortalConstants.SIGNING_SECRET,
        issuer: PortalConstants.ISSUER,
        audience: PortalConstants.AUDIENCE,
      );

  @Pod(value: 'portal.jwtDecoder')
  JwtDecoder jwtDecoder() => DartJwtDecoder.withKey(
        JwtSecretKey.fromString(PortalConstants.SIGNING_SECRET),
        validator: JwtValidator(
          expectedIssuer: PortalConstants.ISSUER,
          expectedAudience: PortalConstants.AUDIENCE,
        ),
      );

  @Pod(value: 'portal.opaqueTokenIntrospector')
  OpaqueTokenIntrospector opaqueTokenIntrospector() => DefaultOpaqueTokenIntrospector(
        introspectionUri: FakeServerHolder.introspectionUri ?? Uri.parse('http://127.0.0.1:1/oauth2/introspect'),
        clientId: 'portal-client',
        clientSecret: 'portal-secret',
      );

  @Pod(value: 'portal.jwkSource')
  JwkSource jwkSource() => StaticJwkSetSource({});

  @Pod(value: 'portal.accessTokenResponseClient')
  OAuth2AccessTokenResponseClient accessTokenResponseClient() => DefaultOAuth2AccessTokenResponseClient();

  @Pod(value: 'portal.sessionRegistry')
  SessionRegistry sessionRegistry() => InMemorySessionRegistry();

  @Pod(value: 'portal.userDetailsChecker')
  UserDetailsChecker userDetailsChecker() => AccountStatusUserDetailsChecker();

  @Pod(value: 'portal.userCache')
  UserCache userCache() => NullUserCache();

  @Pod(value: 'portal.authenticationTrustResolver')
  AuthenticationTrustResolver authenticationTrustResolver() => AuthenticationTrustResolverImpl();

  @Pod(value: 'portal.permissionEvaluator')
  PermissionEvaluator permissionEvaluator(AclService aclService) {
    for (final document in PortalDocuments.ALL) {
      final identity = SimpleObjectIdentity(type: 'PortalDocument', identifier: document);
      final owner = PrincipalSid(document.owner);
      aclService.createAcl(identity, owner);
      aclService.insertEntry(
        identity,
        AclEntry.grant(sid: owner, permission: const BasicPermission('read')),
      );
    }
    return AclPermissionEvaluator(aclService: aclService);
  }

  @Pod(value: 'portal.wiringProbe')
  WiringProbe wiringProbe(
    PasswordEncoder passwordEncoder,
    UserDetailsService userDetailsService,
    AuthenticationManager authenticationManager,
    PermissionEvaluator permissionEvaluator,
    AclRepository aclRepository,
    AclCache aclCache,
    AclAuditor aclAuditor,
    JwtDecoder jwtDecoder,
    JwkSource jwkSource,
    OAuth2AccessTokenResponseClient accessTokenResponseClient,
    OpaqueTokenIntrospector opaqueTokenIntrospector,
    AuthenticationEventPublisher authenticationEventPublisher,
    SessionRegistry sessionRegistry,
    UserDetailsChecker userDetailsChecker,
    UserCache userCache,
    AuthenticationTrustResolver authenticationTrustResolver,
  ) {
    return PortalWiringProbe('default', {
      'PasswordEncoder': passwordEncoder,
      'UserDetailsService': userDetailsService,
      'AuthenticationManager': authenticationManager,
      'PermissionEvaluator': permissionEvaluator,
      'AclRepository': aclRepository,
      'AclCache': aclCache,
      'AclAuditor': aclAuditor,
      'JwtDecoder': jwtDecoder,
      'JwkSource': jwkSource,
      'OAuth2AccessTokenResponseClient': accessTokenResponseClient,
      'OpaqueTokenIntrospector': opaqueTokenIntrospector,
      'AuthenticationEventPublisher': authenticationEventPublisher,
      'SessionRegistry': sessionRegistry,
      'UserDetailsChecker': userDetailsChecker,
      'UserCache': userCache,
      'AuthenticationTrustResolver': authenticationTrustResolver,
    });
  }
}
