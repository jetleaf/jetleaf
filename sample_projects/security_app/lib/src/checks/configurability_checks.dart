import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import '../config/custom_security_components.dart';
import '../config/default_security_wiring.dart';
import '../config/wiring_probe.dart';
import 'check.dart';

/// Proves that a user-supplied implementation replaces a framework or
/// application default, and that the default is used when nothing is supplied.
///
/// The same group runs in two boot paths: the default application and the
/// application started with the `custom` profile. The probe was built by the
/// container, so every instance here was actually injected.
class ConfigurabilityChecks implements CheckGroup {
  final WiringProbe _probe;

  ConfigurabilityChecks(this._probe);

  @override
  String obtainName() => 'Configurability (${_probe.obtainMode()})';

  Authentication _authentication() => UsernamePasswordAuthenticationToken.authenticated(
        principal: SecurityUser.withRoles(username: 'alice', roles: ['USER']),
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );

  OAuth2ClientRegistration _registration() => OAuth2ClientRegistration(
        registrationId: 'probe',
        clientId: 'probe-client',
        clientSecret: 'probe-secret',
        redirectUri: Uri.parse('https://app.test/callback'),
        provider: OAuth2ProviderConfiguration(
          name: 'probe',
          authorizationUri: Uri.parse('https://provider.test/authorize'),
          tokenUri: Uri.parse('https://provider.test/token'),
        ),
      );

  @override
  Future<void> run(CheckRunner runner) async {
    final custom = _probe.obtainMode() == 'custom';
    final components = _probe.obtainComponents();
    T component<T extends Object>(String name) => components[name] as T;

    await runner.check('wiring mode is ${custom ? 'customized' : 'the default'}', () {
      runner.ensureEquals(_probe.obtainMode(), custom ? 'custom' : 'default', 'probe mode');
    });

    await runner.check('PasswordEncoder: ${custom ? 'custom wins' : 'framework default'}', () {
      final encoder = component<PasswordEncoder>('PasswordEncoder');
      if (custom) {
        runner.ensure(encoder is CustomPasswordEncoder, 'custom encoder injected');
        runner.ensureEquals(encoder.encode('abc'), 'custom:cba', 'custom behavior');
      } else {
        runner.ensure(encoder is DelegatingPasswordEncoder, 'delegating default injected');
        runner.ensure(encoder.matches('secret', '{noop}secret'), 'default routes by id');
        runner.ensure(!encoder.matches('secret', '{noop}other'), 'default rejects a wrong password');
      }
    });

    await runner.check('UserDetailsService: ${custom ? 'custom wins' : 'default'}', () async {
      final users = component<UserDetailsService>('UserDetailsService');
      if (custom) {
        runner.ensure(users is CustomUserDetailsService, 'custom store injected');
        runner.ensureEquals((await users.loadUserByUsername('custom-user')).obtainUsername(), 'custom-user', 'custom user');
      } else {
        runner.ensureEquals((await users.loadUserByUsername('default-user')).obtainUsername(), 'default-user', 'default user');
      }
    });

    await runner.check('ProviderManager: ${custom ? 'custom provider added' : 'only the default provider'}', () async {
      final manager = _probe.obtainProviderManager();
      if (custom) {
        runner.ensure(manager.providers.any((provider) => provider is CustomAuthenticationProvider), 'custom provider registered');
        final result = await manager.authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(principal: 'custom-user', credentials: 'anything'),
        );
        runner.ensure(
          result.obtainAuthorities().any((authority) => authority.obtainAuthority() == 'ROLE_CUSTOM'),
          'custom provider produced the result',
        );
      } else {
        runner.ensure(manager.providers.every((provider) => provider is! CustomAuthenticationProvider), 'no custom provider');
        final result = await manager.authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(principal: 'default-user', credentials: 'pw'),
        );
        runner.ensureEquals(result.obtainName(), 'default-user', 'default provider authenticated');
      }
    });

    await runner.check('AuthorizationManager: ${custom ? 'custom wins' : 'default'}', () {
      final manager = component<DocumentAccessRule>('AuthorizationManager');
      final authentication = _authentication();
      if (custom) {
        runner.ensure(manager is CustomAuthorizationManager, 'custom manager injected');
        runner.ensure(manager.decide(authentication, 'allowed').isGranted(), 'custom grants');
        runner.ensure(manager.decide(authentication, 'denied').isDenied(), 'custom denies');
      } else {
        runner.ensure(manager is DefaultDocumentAuthorizationManager, 'default manager injected');
        runner.ensure(manager.decide(authentication, null).isGranted(), 'default grants an authenticated user');
        runner.ensure(manager.decide(null, null).isDenied(), 'default denies anonymous');
      }
    });

    await runner.check('PermissionEvaluator: ${custom ? 'custom wins' : 'deny-all default'}', () {
      final evaluator = component<PermissionEvaluator>('PermissionEvaluator');
      final authentication = _authentication();
      if (custom) {
        runner.ensure(evaluator is CustomPermissionEvaluator, 'custom evaluator injected');
        runner.ensure(evaluator.hasPermission(authentication, 'target', 'read'), 'custom grants read');
        runner.ensure(!evaluator.hasPermission(authentication, 'target', 'write'), 'custom denies write');
      } else {
        runner.ensure(evaluator is DenyAllPermissionEvaluator, 'deny-all default injected');
        runner.ensure(!evaluator.hasPermission(authentication, 'target', 'read'), 'default denies everything');
      }
    });

    await runner.check('AclRepository: ${custom ? 'custom wins' : 'default'}', () {
      final repository = component<AclRepository>('AclRepository');
      const identity = SimpleObjectIdentity(type: 'probe', identifier: 1);
      repository.save(Acl(objectIdentity: identity, owner: const PrincipalSid('alice')));
      runner.ensure(repository.findByObjectIdentity(identity) != null, 'stored and found');
      if (custom) {
        runner.ensure(repository is CustomAclRepository && repository.wasUsed, 'custom repository was used');
      } else {
        runner.ensure(repository is InMemoryAclRepository, 'default repository injected');
      }
    });

    await runner.check('AclCache: ${custom ? 'custom wins' : 'no-op default'}', () {
      final cache = component<AclCache>('AclCache');
      const identity = SimpleObjectIdentity(type: 'probe', identifier: 2);
      final acl = Acl(objectIdentity: identity, owner: const PrincipalSid('alice'));
      cache.put(acl);
      if (custom) {
        runner.ensure(cache is CustomAclCache, 'custom cache injected');
        runner.ensure(cache.get(identity) == acl, 'custom cache stores');
        cache.evict(identity);
        runner.ensure(cache.get(identity) == null, 'custom cache evicts');
      } else {
        runner.ensure(cache is NoOpAclCache, 'no-op default injected');
        runner.ensure(cache.get(identity) == null, 'default stores nothing');
      }
    });

    await runner.check('AclAuditor: ${custom ? 'custom wins' : 'no-op default'}', () {
      final auditor = component<AclAuditor>('AclAuditor');
      auditor.record(
        AclAuditEvent(
          kind: AclAuditKind.grant,
          objectIdentity: const SimpleObjectIdentity(type: 'probe', identifier: 3),
          sid: const PrincipalSid('alice'),
          permission: const BasicPermission('read'),
        ),
      );
      if (custom) {
        runner.ensure(auditor is CustomAclAuditor && auditor.events.length == 1, 'custom auditor records');
      } else {
        runner.ensure(auditor is NoOpAclAuditor, 'no-op default injected');
      }
    });

    await runner.check('JwtDecoder (and validator): ${custom ? 'custom wins' : 'default'}', () async {
      final decoder = component<JwtDecoder>('JwtDecoder');
      if (custom) {
        runner.ensure(decoder is CustomJwtDecoder, 'custom decoder injected');
        runner.ensureEquals((await decoder.decode(CustomJwtDecoder.customToken)).obtainSubject(), 'custom-user', 'custom decode');
        await runner.expectThrows<BadCredentialsException>(
          'a custom validator rejects a foreign subject',
          () => decoder.decode(CustomJwtDecoder.foreignToken),
        );
      } else {
        runner.ensure(decoder is DartJwtDecoder, 'default decoder injected');
        final token = DartJwtEncoder(signingKey: JwtSecretKey.fromString('default-wiring-secret-key-0123456789')).encode(
          JwtClaimsSet({'sub': 'default-user'}),
          expiresIn: const Duration(minutes: 1),
        );
        runner.ensureEquals((await decoder.decode(token)).obtainSubject(), 'default-user', 'default decode');
      }
    });

    await runner.check('JwkSource: ${custom ? 'custom wins' : 'default'}', () async {
      final source = component<JwkSource>('JwkSource');
      if (custom) {
        runner.ensure(source is CustomJwkSource, 'custom JWK source injected');
      } else {
        runner.ensure(source is StaticJwkSetSource, 'static default injected');
      }
      runner.ensure((await source.resolveKeys(null)).isEmpty, 'no keys configured');
    });

    await runner.check('OAuth2AccessTokenResponseClient: ${custom ? 'custom wins' : 'default'}', () async {
      final client = component<OAuth2AccessTokenResponseClient>('OAuth2AccessTokenResponseClient');
      if (custom) {
        runner.ensure(client is CustomAccessTokenResponseClient, 'custom client injected');
        final response = await client.exchangeAuthorizationCode(registration: _registration(), code: 'abc');
        runner.ensureEquals(response.accessToken, 'custom-access:abc', 'custom client answers');
      } else {
        runner.ensure(client is DefaultOAuth2AccessTokenResponseClient, 'default client injected');
      }
    });

    await runner.check('OpaqueTokenIntrospector: ${custom ? 'custom wins' : 'default'}', () async {
      final introspector = component<OpaqueTokenIntrospector>('OpaqueTokenIntrospector');
      if (custom) {
        runner.ensure(introspector is CustomOpaqueTokenIntrospector, 'custom introspector injected');
        final introspection = await introspector.introspect('custom-opaque');
        runner.ensure(introspection.active && introspection.subject == 'custom-user', 'custom introspection');
      } else {
        runner.ensure(introspector is DefaultOpaqueTokenIntrospector, 'default introspector injected');
      }
    });

    await runner.check('AuthenticationEventPublisher: ${custom ? 'custom wins' : 'default'}', () {
      final publisher = component<AuthenticationEventPublisher>('AuthenticationEventPublisher');
      if (custom) {
        runner.ensure(publisher is CustomAuthenticationEventPublisher, 'custom publisher injected');
        publisher.publishAuthenticationSuccess(_authentication());
        runner.ensure((publisher as CustomAuthenticationEventPublisher).events.length == 1, 'custom publisher records');
      } else {
        runner.ensure(publisher is BusAuthenticationEventPublisher, 'bus default injected');
      }
    });

    await runner.check('SessionRegistry: ${custom ? 'custom wins' : 'default'}', () {
      final registry = component<SessionRegistry>('SessionRegistry');
      registry.registerNewSession('probe-session', 'alice');
      runner.ensure(registry.obtainAllSessions('alice').length == 1, 'session tracked');
      if (custom) {
        runner.ensure(registry is CustomSessionRegistry, 'custom registry injected');
      } else {
        runner.ensure(registry is InMemorySessionRegistry, 'in-memory default injected');
        runner.ensureEquals(registry.obtainMaxSessions(), 100, 'configured limit');
      }
    });

    await runner.check('UserDetailsChecker: ${custom ? 'custom wins' : 'default'}', () {
      final checker = component<UserDetailsChecker>('UserDetailsChecker');
      if (custom) {
        runner.ensure(checker is CustomUserDetailsChecker, 'custom checker injected');
        checker.check(SecurityUser(username: 'ok'));
        try {
          checker.check(SecurityUser(username: 'blocked'));
          runner.ensure(false, 'custom rule must reject blocked');
        } on LockedException {
          // Expected.
        }
      } else {
        runner.ensure(checker is AccountStatusUserDetailsChecker, 'default checker injected');
        try {
          checker.check(SecurityUser(username: 'disabled', isEnabled: false));
          runner.ensure(false, 'default must reject disabled');
        } on DisabledException {
          // Expected.
        }
      }
    });

    await runner.check('UserCache: ${custom ? 'custom wins' : 'null default'}', () {
      final cache = component<UserCache>('UserCache');
      final user = SecurityUser(username: 'cached');
      cache.putUserInCache(user);
      if (custom) {
        runner.ensure(cache is CustomUserCache, 'custom cache injected');
        runner.ensure(cache.obtainUserFromCache('cached') != null, 'custom cache stores');
      } else {
        runner.ensure(cache is NullUserCache, 'null default injected');
        runner.ensure(cache.obtainUserFromCache('cached') == null, 'default stores nothing');
      }
    });

    await runner.check('AuthenticationTrustResolver: ${custom ? 'custom wins' : 'default'}', () {
      final resolver = component<AuthenticationTrustResolver>('AuthenticationTrustResolver');
      if (custom) {
        runner.ensure(resolver is CustomTrustResolver, 'custom resolver injected');
        runner.ensure(!resolver.isAnonymous(null), 'custom behavior differs');
        runner.ensure(resolver.isFullyAuthenticated(_authentication()), 'custom accepts an authenticated token');
      } else {
        runner.ensure(resolver is AuthenticationTrustResolverImpl, 'default resolver injected');
        runner.ensure(resolver.isAnonymous(null), 'default treats null as anonymous');
      }
    });
  }
}
