import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import 'wiring_probe.dart';

/// Manager that grants only when the context is the string `allowed`.
final class CustomAuthorizationManager implements AuthorizationManager<Object?>, DocumentAccessRule {
  @override
  AuthorizationDecision check(AuthenticationSupplier authentication, Object? context) =>
      context == 'allowed' ? AuthorizationDecision.GRANTED : AuthorizationDecision.DENIED;

  @override
  AuthorizationDecision decide(Authentication? authentication, Object? context) =>
      check(() => authentication, context);
}
final class CustomPasswordEncoder implements PasswordEncoder {
  const CustomPasswordEncoder();

  @override
  String encode(String rawPassword) => 'custom:${rawPassword.split('').reversed.join()}';

  @override
  bool matches(String rawPassword, String encodedPassword) =>
      encodedPassword == encode(rawPassword);

  @override
  Future<String> encodeAsync(String rawPassword) async => encode(rawPassword);

  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) async =>
      matches(rawPassword, encodedPassword);

  @override
  bool upgradeEncoding(String encodedPassword) => !encodedPassword.startsWith('custom:');
}

/// User store that serves one fixed account.
final class CustomUserDetailsService implements UserDetailsService {
  @override
  Future<UserDetails> loadUserByUsername(String username) async {
    if (username != 'custom-user') {
      throw UsernameNotFoundException('No custom user $username');
    }
    return SecurityUser.withRoles(username: 'custom-user', password: 'pw', roles: ['CUSTOM']);
  }
}

/// Provider that authenticates any password for `custom-user`.
final class CustomAuthenticationProvider implements AuthenticationProvider {
  @override
  bool supports(Authentication authentication) =>
      authentication is UsernamePasswordAuthenticationToken &&
      authentication.obtainPrincipal() == 'custom-user';

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (!supports(authentication)) return null;
    return UsernamePasswordAuthenticationToken.authenticated(
      principal: 'custom-user',
      authorities: {const SimpleGrantedAuthority('ROLE_CUSTOM')},
    );
  }
}

/// Evaluator that grants `read` on any non-null target.
final class CustomPermissionEvaluator implements PermissionEvaluator {
  @override
  bool hasPermission(Object? authentication, Object? target, String permission) =>
      authentication != null && target != null && permission == 'read';
}

/// ACL repository that forwards to an in-memory store and flags itself.
final class CustomAclRepository implements AclRepository {
  final InMemoryAclRepository _delegate = InMemoryAclRepository();
  bool wasUsed = false;

  @override
  Acl? findByObjectIdentity(ObjectIdentity objectIdentity) {
    wasUsed = true;
    return _delegate.findByObjectIdentity(objectIdentity);
  }

  @override
  List<Acl> findBySid(Sid sid) => _delegate.findBySid(sid);

  @override
  List<Acl> findChildren(ObjectIdentity parent) => _delegate.findChildren(parent);

  @override
  List<Acl> findAclChain(ObjectIdentity objectIdentity) => _delegate.findAclChain(objectIdentity);

  @override
  void save(Acl acl) => _delegate.save(acl);

  @override
  void update(Acl acl) => _delegate.update(acl);

  @override
  void delete(ObjectIdentity objectIdentity) => _delegate.delete(objectIdentity);
}

/// ACL cache backed by a map.
final class CustomAclCache implements AclCache {
  final Map<ObjectIdentity, Acl> _entries = {};

  @override
  Acl? get(ObjectIdentity objectIdentity) => _entries[objectIdentity];

  @override
  void put(Acl acl) => _entries[acl.objectIdentity] = acl;

  @override
  void evict(ObjectIdentity objectIdentity) => _entries.remove(objectIdentity);

  @override
  void clear() => _entries.clear();
}

/// Auditor that keeps every event.
final class CustomAclAuditor implements AclAuditor {
  final List<AclAuditEvent> events = [];

  @override
  void record(AclAuditEvent event) => events.add(event);
}

/// JWT decoder that accepts two fixed tokens and applies a validator.
final class CustomJwtDecoder implements JwtDecoder {
  static const String customToken = 'custom-jwt';
  static const String foreignToken = 'foreign-jwt';

  final OAuth2TokenValidator<JwtClaimsSet> validator;

  CustomJwtDecoder([this.validator = const CustomJwtValidator()]);

  @override
  Future<JwtClaimsSet> decode(String token) async {
    final claims = switch (token) {
      customToken => JwtClaimsSet({'sub': 'custom-user', 'iss': 'custom'}),
      foreignToken => JwtClaimsSet({'sub': 'intruder', 'iss': 'custom'}),
      _ => throw BadCredentialsException('Custom decoder rejects $token'),
    };
    final result = validator.validate(claims);
    if (result.hasErrors()) {
      throw BadCredentialsException(result.errors.first.description);
    }
    return claims;
  }
}

/// Validator that rejects a token whose subject is not `custom-user`.
final class CustomJwtValidator implements OAuth2TokenValidator<JwtClaimsSet> {
  const CustomJwtValidator();

  @override
  OAuth2TokenValidatorResult validate(JwtClaimsSet token) =>
      token.obtainSubject() == 'custom-user'
          ? OAuth2TokenValidatorResult.SUCCESS
          : OAuth2TokenValidatorResult.failure(const OAuth2Error('invalid_token', 'not the custom user'));
}

/// JWK source that serves no keys.
final class CustomJwkSource implements JwkSource {
  @override
  Future<List<Jwk>> resolveKeys(String? keyId) async => const [];
}

/// Access-token client that answers without a network call.
final class CustomAccessTokenResponseClient implements OAuth2AccessTokenResponseClient {
  @override
  Future<OAuth2TokenResponse> exchangeAuthorizationCode({
    required OAuth2ClientRegistration registration,
    required String code,
    String? codeVerifier,
    Uri? redirectUri,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters = const {},
  }) async =>
      OAuth2TokenResponse(accessToken: 'custom-access:$code');

  @override
  Future<OAuth2TokenResponse> refreshAccessToken({
    required OAuth2ClientRegistration registration,
    required String refreshToken,
    Set<String>? scopes,
    String? expectedNonce,
    String? expectedAuthorizedParty,
    Map<String, String> additionalParameters = const {},
  }) async =>
      OAuth2TokenResponse(accessToken: 'custom-refreshed', refreshToken: refreshToken);
}

/// Introspector that reports one active principal.
final class CustomOpaqueTokenIntrospector implements OpaqueTokenIntrospector {
  @override
  Future<OAuth2TokenIntrospection> introspect(String token) async {
    if (token != 'custom-opaque') throw BadCredentialsException('Unknown custom token');
    return OAuth2TokenIntrospection(active: true, subject: 'custom-user', scopes: {'custom'});
  }
}

/// Publisher that keeps every outcome.
final class CustomAuthenticationEventPublisher implements AuthenticationEventPublisher {
  final List<Object> events = [];

  @override
  void publishAuthenticationSuccess(Authentication authentication) => events.add(authentication);

  @override
  void publishAuthenticationFailure(Authentication authentication, AuthenticationException exception) =>
      events.add(exception);
}

/// Session registry that delegates and flags registrations.
final class CustomSessionRegistry implements SessionRegistry {
  final InMemorySessionRegistry _delegate = InMemorySessionRegistry();

  @override
  int? obtainMaxSessions() => _delegate.obtainMaxSessions();

  @override
  SessionInformation registerNewSession(String sessionId, Object principal) =>
      _delegate.registerNewSession(sessionId, principal);

  @override
  SessionInformation? obtainSessionInformation(String sessionId) => _delegate.obtainSessionInformation(sessionId);

  @override
  void removeSessionInformation(String sessionId) => _delegate.removeSessionInformation(sessionId);

  @override
  int pruneExpired() => _delegate.pruneExpired();

  @override
  List<SessionInformation> obtainAllSessions(Object principal, {bool includeExpired = false}) =>
      _delegate.obtainAllSessions(principal, includeExpired: includeExpired);
}

/// Checker that rejects only the username `blocked`.
final class CustomUserDetailsChecker implements UserDetailsChecker {
  const CustomUserDetailsChecker();

  @override
  void check(UserDetails user) {
    if (user.obtainUsername() == 'blocked') {
      throw LockedException('Custom checker blocks this user');
    }
  }
}

/// Cache that keeps users in a map.
final class CustomUserCache implements UserCache {
  final Map<String, UserDetails> _users = {};

  @override
  UserDetails? obtainUserFromCache(String username) => _users[username];

  @override
  void putUserInCache(UserDetails user) => _users[user.obtainUsername()] = user;

  @override
  void removeUserFromCache(String username) => _users.remove(username);
}

/// Trust resolver that treats nothing as anonymous.
final class CustomTrustResolver implements AuthenticationTrustResolver {
  const CustomTrustResolver();

  @override
  bool isAnonymous(Authentication? authentication) => false;

  @override
  bool isRememberMe(Authentication? authentication) => authentication is RememberMeAuthenticationToken;

  @override
  bool isFullyAuthenticated(Authentication? authentication) =>
      authentication != null && authentication.isAuthenticated();
}
