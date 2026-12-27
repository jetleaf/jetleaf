import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import '../domain/portal_documents.dart';
import '../security/portal_users.dart';
import '../support/portal_constants.dart';
import '../support/wiring_probe.dart';

final class CustomPortalPasswordEncoder implements PasswordEncoder {
  bool encoded = false;
  bool matched = false;
  @override
  String encode(String rawPassword) {
    encoded = true;
    return 'custom:$rawPassword';
  }

  @override
  bool matches(String rawPassword, String encodedPassword) {
    matched = true;
    return encodedPassword == 'custom:$rawPassword' || encodedPassword == encode(rawPassword);
  }

  @override
  Future<String> encodeAsync(String rawPassword) async => encode(rawPassword);

  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) async => matches(rawPassword, encodedPassword);

  @override
  bool upgradeEncoding(String encodedPassword) => false;
}

final class CustomPortalUserDetailsService implements UserDetailsService {
  bool loaded = false;
  final UserDetailsService _delegate;
  CustomPortalUserDetailsService(PasswordEncoder encoder)
      : _delegate = InMemoryUserDetailsManager(PortalUsers.create(encoder));

  @override
  Future<UserDetails> loadUserByUsername(String username) async {
    loaded = true;
    return _delegate.loadUserByUsername(username);
  }
}

final class CustomPortalAuthenticationEventPublisher implements AuthenticationEventPublisher {
  final List<Object> events = <Object>[];
  @override
  void publishAuthenticationFailure(Authentication authentication, AuthenticationException exception) {
    events.add(exception);
  }

  @override
  void publishAuthenticationSuccess(Authentication authentication) {
    events.add(authentication);
  }
}

final class CustomPortalPermissionEvaluator implements PermissionEvaluator {
  bool used = false;
  final PermissionEvaluator _delegate;
  CustomPortalPermissionEvaluator(this._delegate);
  @override
  bool hasPermission(Object? authentication, Object? target, String permission) {
    used = true;
    return _delegate.hasPermission(authentication, target, permission);
  }
}

final class CustomPortalJwtDecoder implements JwtDecoder {
  bool used = false;
  final JwtDecoder _delegate;
  CustomPortalJwtDecoder(this._delegate);
  @override
  Future<JwtClaimsSet> decode(String token) async {
    used = true;
    return _delegate.decode(token);
  }
}

final class CustomPortalOpaqueTokenIntrospector implements OpaqueTokenIntrospector {
  bool used = false;
  @override
  Future<OAuth2TokenIntrospection> introspect(String token) async {
    used = true;
    if (token == 'good-opaque') {
      return OAuth2TokenIntrospection(active: true, subject: 'opaque-user', scopes: {'documents.read'});
    }
    return OAuth2TokenIntrospection(active: false);
  }
}

final class CustomPortalJwkSource implements JwkSetSource {
  bool used = false;
  final JwkSetSource _delegate = StaticJwkSetSource({});

  @override
  Future<List<Jwk>> resolveKeys(String? keyId) async {
    used = true;
    return _delegate.resolveKeys(keyId);
  }

  @override
  Future<Jwk?> resolveKey(String? keyId) async {
    used = true;
    return _delegate.resolveKey(keyId);
  }
}

final class CustomPortalAccessTokenResponseClient implements OAuth2AccessTokenResponseClient {
  final OAuth2AccessTokenResponseClient _delegate = DefaultOAuth2AccessTokenResponseClient();

  @override
  Future<OAuth2TokenResponse> exchangeAuthorizationCode({
    required OAuth2ClientRegistration registration,
    required String code,
    String? codeVerifier,
    Uri? redirectUri,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters = const {},
  }) {
    return _delegate.exchangeAuthorizationCode(
      registration: registration,
      code: code,
      codeVerifier: codeVerifier,
      redirectUri: redirectUri,
      expectedNonce: expectedNonce,
      expectedAuthorizedParty: expectedAuthorizedParty,
      additionalParameters: additionalParameters,
    );
  }

  @override
  Future<OAuth2TokenResponse> refreshAccessToken({
    required OAuth2ClientRegistration registration,
    required String refreshToken,
    Set<String>? scopes,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters = const {},
  }) {
    return _delegate.refreshAccessToken(
      registration: registration,
      refreshToken: refreshToken,
      scopes: scopes,
      expectedNonce: expectedNonce,
      expectedAuthorizedParty: expectedAuthorizedParty,
      additionalParameters: additionalParameters,
    );
  }
}

@Configuration()
@Profile(['custom'])
class PortalCustomWiring {
  const PortalCustomWiring();

  @Pod(value: 'portal.passwordEncoder')
  PasswordEncoder passwordEncoder() => CustomPortalPasswordEncoder();

  @Pod(value: 'portal.userDetailsService')
  UserDetailsService userDetailsService(PasswordEncoder encoder) => CustomPortalUserDetailsService(encoder);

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
    return CustomPortalPermissionEvaluator(AclPermissionEvaluator(aclService: aclService));
  }

  @Pod(value: 'portal.authenticationEventPublisher')
  AuthenticationEventPublisher authenticationEventPublisher() => CustomPortalAuthenticationEventPublisher();

  @Pod(value: 'portal.jwtDecoder')
  JwtDecoder jwtDecoder() => CustomPortalJwtDecoder(
        DartJwtDecoder.withKey(
          JwtSecretKey.fromString(PortalConstants.SIGNING_SECRET),
          validator: JwtValidator(expectedIssuer: PortalConstants.ISSUER, expectedAudience: PortalConstants.AUDIENCE),
        ),
      );

  @Pod(value: 'portal.opaqueTokenIntrospector')
  OpaqueTokenIntrospector opaqueTokenIntrospector() => CustomPortalOpaqueTokenIntrospector();

  @Pod(value: 'portal.jwkSource')
  JwkSource jwkSource() => CustomPortalJwkSource();

  @Pod(value: 'portal.accessTokenResponseClient')
  OAuth2AccessTokenResponseClient accessTokenResponseClient() => CustomPortalAccessTokenResponseClient();

  @Pod(value: 'portal.sessionRegistry')
  SessionRegistry sessionRegistry() => InMemorySessionRegistry();

  @Pod(value: 'portal.userDetailsChecker')
  UserDetailsChecker userDetailsChecker() => AccountStatusUserDetailsChecker();

  @Pod(value: 'portal.userCache')
  UserCache userCache() => NullUserCache();

  @Pod(value: 'portal.authenticationTrustResolver')
  AuthenticationTrustResolver authenticationTrustResolver() => AuthenticationTrustResolverImpl();

  @Pod(value: 'portal.wiringProbe')
  WiringProbe wiringProbe(
    PasswordEncoder passwordEncoder,
    UserDetailsService userDetailsService,
    AuthenticationManager authenticationManager,
    PermissionEvaluator permissionEvaluator,
    JwtDecoder jwtDecoder,
    OpaqueTokenIntrospector opaqueTokenIntrospector,
    AuthenticationEventPublisher authenticationEventPublisher,
    AclRepository aclRepository,
    AclCache aclCache,
    AclAuditor aclAuditor,
    JwkSource jwkSource,
    OAuth2AccessTokenResponseClient accessTokenResponseClient,
    SessionRegistry sessionRegistry,
    UserDetailsChecker userDetailsChecker,
    UserCache userCache,
    AuthenticationTrustResolver authenticationTrustResolver,
  ) {
    return PortalWiringProbe('custom', {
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
