import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import 'custom_security_components.dart';
import 'wiring_probe.dart';

/// Wiring used when the application runs with the `custom` profile.
///
/// Every Pod here replaces a default from
/// [DefaultSecurityWiringConfiguration] or from the framework's
/// auto-configuration. The probe asserts the custom instance is the one the
/// container actually injects.
@Configuration()
@Profile(['custom'])
class CustomSecurityWiringConfiguration {
  const CustomSecurityWiringConfiguration();

  @Pod()
  PasswordEncoder passwordEncoder() => const CustomPasswordEncoder();

  @Pod()
  UserDetailsService userDetailsService() => CustomUserDetailsService();

  @Pod()
  ProviderManager providerManager(PasswordEncoder encoder) => ProviderManager([
        CustomAuthenticationProvider(),
        DaoAuthenticationProvider(
          userDetailsService: CustomUserDetailsService(),
          passwordEncoder: encoder,
        ),
      ]);

  @Pod()
  DocumentAccessRule documentAccessRule() => CustomAuthorizationManager();

  @Pod()
  PermissionEvaluator permissionEvaluator() => CustomPermissionEvaluator();

  @Pod()
  AclRepository aclRepository() => CustomAclRepository();

  @Pod()
  AclCache aclCache() => CustomAclCache();

  @Pod()
  AclAuditor aclAuditor() => CustomAclAuditor();

  @Pod()
  JwtDecoder jwtDecoder() => CustomJwtDecoder();

  @Pod()
  JwkSource jwkSource() => CustomJwkSource();

  @Pod()
  OAuth2AccessTokenResponseClient accessTokenResponseClient() => CustomAccessTokenResponseClient();

  @Pod()
  OpaqueTokenIntrospector opaqueTokenIntrospector() => CustomOpaqueTokenIntrospector();

  @Pod()
  AuthenticationEventPublisher authenticationEventPublisher() => CustomAuthenticationEventPublisher();

  @Pod()
  SessionRegistry sessionRegistry() => CustomSessionRegistry();

  @Pod()
  UserDetailsChecker userDetailsChecker() => const CustomUserDetailsChecker();

  @Pod()
  UserCache userCache() => CustomUserCache();

  @Pod()
  AuthenticationTrustResolver authenticationTrustResolver() => const CustomTrustResolver();

  @Pod()
  WiringProbe wiringProbe(
    PasswordEncoder passwordEncoder,
    UserDetailsService userDetailsService,
    ProviderManager providerManager,
    DocumentAccessRule authorizationManager,
    PermissionEvaluator permissionEvaluator,
    AclRepository aclRepository,
    AclCache aclCache,
    AclAuditor aclAuditor,
    JwtDecoder jwtDecoder,
    JwkSource jwkSource,
    OAuth2AccessTokenResponseClient accessTokenResponseClient,
    OpaqueTokenIntrospector opaqueTokenIntrospector,
    AuthenticationEventPublisher eventPublisher,
    SessionRegistry sessionRegistry,
    UserDetailsChecker userDetailsChecker,
    UserCache userCache,
    AuthenticationTrustResolver trustResolver,
  ) =>
      SecurityWiringProbe(
        'custom',
        passwordEncoder: passwordEncoder,
        userDetailsService: userDetailsService,
        providerManager: providerManager,
        authorizationManager: authorizationManager,
        permissionEvaluator: permissionEvaluator,
        aclRepository: aclRepository,
        aclCache: aclCache,
        aclAuditor: aclAuditor,
        jwtDecoder: jwtDecoder,
        jwkSource: jwkSource,
        accessTokenResponseClient: accessTokenResponseClient,
        opaqueTokenIntrospector: opaqueTokenIntrospector,
        eventPublisher: eventPublisher,
        sessionRegistry: sessionRegistry,
        userDetailsChecker: userDetailsChecker,
        userCache: userCache,
        trustResolver: trustResolver,
      );
}
