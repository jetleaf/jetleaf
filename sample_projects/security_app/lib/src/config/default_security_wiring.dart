import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import 'wiring_probe.dart';

/// The default authorization rule: any authenticated user.
final class DefaultDocumentAuthorizationManager implements AuthorizationManager<Object?>, DocumentAccessRule {
  const DefaultDocumentAuthorizationManager();

  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, Object? context) {
    final auth = authentication();
    return AuthorizationDecision(auth != null && auth.isAuthenticated());
  }

  @override
  AuthorizationDecision decide(Authentication? authentication, Object? context) =>
      check(() => authentication, context);
}

/// Default wiring used when the application runs without the `custom` profile.
///
/// These are the "framework default" stand-ins for contracts the security
/// package does not auto-configure. The `custom` profile replaces every one of
/// them, so the probe can prove the default is used when nothing is supplied.
@Configuration()
@Profile.not(['custom'])
class DefaultSecurityWiringConfiguration {
  const DefaultSecurityWiringConfiguration();

  @Pod()
  SessionRegistry sessionRegistry() => InMemorySessionRegistry(maxSessions: 100);

  @Pod()
  UserCache userCache() => const NullUserCache();

  @Pod()
  UserDetailsChecker userDetailsChecker() => const AccountStatusUserDetailsChecker();

  @Pod()
  JwtDecoder jwtDecoder() => DartJwtDecoder.withKey(JwtSecretKey.fromString('default-wiring-secret-key-0123456789'));

  @Pod()
  JwkSource jwkSource() => StaticJwkSetSource(const {});

  @Pod()
  OAuth2AccessTokenResponseClient accessTokenResponseClient() => DefaultOAuth2AccessTokenResponseClient();

  @Pod()
  OpaqueTokenIntrospector opaqueTokenIntrospector() => DefaultOpaqueTokenIntrospector(
        introspectionUri: Uri.parse('https://default.test/introspect'),
        clientId: 'default-client',
      );

  @Pod()
  UserDetailsService userDetailsService() => InMemoryUserDetailsManager([
        SecurityUser.withRoles(username: 'default-user', password: '{noop}pw', roles: ['USER']),
      ]);

  @Pod()
  ProviderManager providerManager(UserDetailsService users, PasswordEncoder encoder) => ProviderManager([
        DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder),
      ]);

  @Pod()
  DocumentAccessRule documentAccessRule() => const DefaultDocumentAuthorizationManager();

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
        'default',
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
