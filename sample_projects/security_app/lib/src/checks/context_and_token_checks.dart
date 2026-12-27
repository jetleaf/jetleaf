import 'package:jetleaf_core/lang.dart' show IllegalArgumentException, IllegalStateException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

import 'check.dart';

/// Checks the zone-scoped security context, the token families and the trust
/// resolver.
class ContextAndTokenChecks implements CheckGroup {
  @override
  String obtainName() => 'SecurityContext, tokens, trust resolver';

  @override
  Future<void> run(CheckRunner runner) async {
    await _context(runner);
    await _tokens(runner);
    await _trustResolver(runner);
  }

  Future<void> _context(CheckRunner runner) async {
    await runner.check('SecurityContextHolder: unbound read is empty and read-only', () {
      runner.ensure(!SecurityContextHolder.hasContext(), 'no context should be bound');
      final first = SecurityContextHolder.obtainContext();
      final second = SecurityContextHolder.obtainContext();
      runner.ensure(first.authentication == null, 'unbound context has no authentication');
      runner.ensure(!identical(first, second), 'each unbound read returns a fresh context');
    });

    await runner.expectThrows<IllegalStateException>(
      'SecurityContextHolder: unbound mutation throws IllegalStateException',
      () => SecurityContextHolder.obtainContext().authentication =
          UsernamePasswordAuthenticationToken.authenticated(principal: 'ghost'),
    );

    await runner.expectThrows<IllegalStateException>(
      'SecurityContextHolder: updateContext outside a zone throws',
      () => SecurityContextHolder.updateContext(SecurityContext()),
    );

    await runner.check('SecurityContextHolder: bind, update and clear inside a zone', () {
      final token = UsernamePasswordAuthenticationToken.authenticated(principal: 'alice');
      final bound = SecurityContext(token);
      SecurityContextHolder.runWithContext(() {
        runner.ensure(SecurityContextHolder.hasContext(), 'context is bound');
        runner.ensure(identical(SecurityContextHolder.obtainContext().authentication, token), 'reads the bound token');
        SecurityContextHolder.updateContext(SecurityContext());
        runner.ensure(SecurityContextHolder.obtainContext().authentication == null, 'update replaces authentication');
        SecurityContextHolder.updateContext(bound);
        SecurityContextHolder.clearContext();
        runner.ensure(SecurityContextHolder.obtainContext().authentication == null, 'clear removes authentication');
      }, bound);
    });

    await runner.check('SecurityContextHolder: nested scopes inherit the outer context', () {
      final outer = SecurityContext(UsernamePasswordAuthenticationToken.authenticated(principal: 'outer'));
      SecurityContextHolder.runWithContext(() {
        final inherited = SecurityContextHolder.obtainContext();
        SecurityContextHolder.runWithContext(() {
          runner.ensure(
            identical(SecurityContextHolder.obtainContext(), inherited),
            'inner scope without a context reuses the outer one',
          );
        });
        final replacement = SecurityContext(UsernamePasswordAuthenticationToken.authenticated(principal: 'inner'));
        SecurityContextHolder.runWithContext(() {
          runner.ensure(
            !identical(SecurityContextHolder.obtainContext(), inherited),
            'an explicit context replaces the inherited one',
          );
        }, replacement);
        runner.ensure(
          identical(SecurityContextHolder.obtainContext(), inherited),
          'outer binding is restored afterwards',
        );
      }, outer);
    });

    await runner.check('SecurityContext: updateAuthentication and identity equality', () {
      final token = UsernamePasswordAuthenticationToken.authenticated(principal: 'alice');
      final context = SecurityContext();
      context.updateAuthentication(token);
      runner.ensure(identical(context.authentication, token), 'authentication is stored');
      final same = SecurityContext(token);
      runner.ensure(context == same, 'contexts holding the same token instance are equal');
      context.updateAuthentication(null);
      runner.ensure(context != same, 'clearing changes equality');
    });
  }

  Future<void> _tokens(CheckRunner runner) async {
    await runner.check('UsernamePasswordAuthenticationToken: factories, revoke and erase', () {
      final attempt = UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 's3cret');
      runner.ensure(!attempt.isAuthenticated(), 'unauthenticated factory does not grant trust');
      runner.ensure(attempt.obtainAuthorities().isEmpty, 'attempt has no authorities');

      final trusted = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );
      runner.ensure(trusted.isAuthenticated(), 'authenticated factory grants trust');
      runner.ensure(trusted.obtainName() == 'alice', 'name comes from principal');

      final copy = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );
      runner.ensure(trusted == copy, 'equal principals and authorities compare equal');

      trusted.updateAuthenticated(false);
      runner.ensure(!trusted.isAuthenticated(), 'revocation is permanent');

      attempt.eraseCredentials();
      runner.ensure(attempt.obtainCredentials() == null, 'eraseCredentials drops the password');
      runner.ensure(attempt.obtainPrincipal() == 'alice', 'eraseCredentials keeps the principal');
    });

    await runner.check('UsernamePasswordAuthenticationToken: updateAuthenticated(true) is rejected', () async {
      final trusted = UsernamePasswordAuthenticationToken.authenticated(principal: 'alice');
      try {
        trusted.updateAuthenticated(true);
        runner.ensure(false, 'granting trust must throw');
      } on IllegalArgumentException {
        // Expected: trust is construct-only.
      }
    });

    await runner.check('AnonymousAuthenticationToken: defaults, key hash and provider', () async {
      final token = AnonymousAuthenticationToken();
      runner.ensure(token.obtainName() == 'anonymousUser', 'default principal');
      runner.ensure(token.isAuthenticated(), 'anonymous state is established');
      runner.ensure(
        token.obtainAuthorities().any((a) => a.obtainAuthority() == 'ROLE_ANONYMOUS'),
        'default anonymous authority',
      );
      runner.ensure(token.keyHash == AnonymousAuthenticationToken.DEFAULT_KEY.hashCode, 'default key hash');

      final custom = AnonymousAuthenticationToken(key: 'custom-key');
      runner.ensure(custom.keyHash == 'custom-key'.hashCode, 'custom key hash');
      runner.ensure(custom != token, 'different keys compare unequal');

      final provider = AnonymousAuthenticationProvider(key: 'custom-key');
      final accepted = await provider.authenticate(custom);
      runner.ensure(accepted != null && accepted.isAuthenticated(), 'provider accepts its key');
      runner.ensure(!provider.supports(
        UsernamePasswordAuthenticationToken.authenticated(principal: 'alice'),
      ), 'provider only supports anonymous tokens');
    });

    await runner.expectThrows<BadCredentialsException>(
      'AnonymousAuthenticationProvider rejects a foreign key',
      () => AnonymousAuthenticationProvider(key: 'custom-key').authenticate(AnonymousAuthenticationToken()),
    );

    await runner.check('JwtAuthenticationToken: factories, revoke and erase', () {
      final claims = JwtClaimsSet({'sub': 'alice', 'scope': 'read'});
      final bearer = JwtAuthenticationToken.unauthenticated('header.payload.signature');
      runner.ensure(!bearer.isAuthenticated(), 'bearer request is untrusted');
      runner.ensure(bearer.claims == null, 'no claims before verification');

      final verified = JwtAuthenticationToken.authenticated(
        claims: claims,
        principal: 'alice',
        token: 'header.payload.signature',
        authorities: {const SimpleGrantedAuthority('SCOPE_read')},
      );
      runner.ensure(verified.isAuthenticated(), 'authenticated factory grants trust');
      runner.ensure(verified.obtainName() == 'alice', 'subject comes from claims');
      verified.eraseCredentials();
      runner.ensure(verified.obtainCredentials() == null, 'raw token erased');
      runner.ensure(verified.claims == claims, 'claims survive erasure');
      verified.updateAuthenticated(false);
      runner.ensure(!verified.isAuthenticated(), 'revocation works');
      runner.ensure(
        JwtAuthenticationToken.authenticated(claims: claims, principal: 'alice') ==
            JwtAuthenticationToken.authenticated(claims: claims, principal: 'alice'),
        'tokens with the same claims and principal compare equal',
      );
    });

    await runner.check('OAuth2AuthenticationToken: user principal, erase and revoke', () {
      final user = OAuth2User(
        id: '42',
        name: 'alice',
        email: 'alice@example.com',
        emailVerified: true,
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );
      final token = OAuth2AuthenticationToken(
        user: user,
        authorizedClientRegistrationId: 'google',
        accessToken: 'access-token',
      );
      runner.ensure(token.isAuthenticated(), 'constructed authenticated by default');
      runner.ensure(token.obtainName() == 'alice', 'name comes from the user');
      runner.ensure(token.obtainAuthorities().length == 1, 'authorities default to the user');
      token.eraseCredentials();
      runner.ensure(token.obtainCredentials() == null, 'access token erased');
      token.updateAuthenticated(false);
      runner.ensure(!token.isAuthenticated(), 'revocation works');
      final untrusted = OAuth2AuthenticationToken(
        user: user,
        authorizedClientRegistrationId: 'google',
        isAuthenticated: false,
      );
      runner.ensure(!untrusted.isAuthenticated(), 'isAuthenticated flag is honoured');
    });

    await runner.check('OpaqueTokenAuthenticationToken: introspection principal', () {
      final introspection = OAuth2TokenIntrospection(
        active: true,
        scopes: {'read'},
        subject: 'alice',
        claims: {'roles': ['ROLE_USER']},
      );
      final unauthorized = OpaqueTokenAuthenticationToken.unauthenticated('opaque-value');
      runner.ensure(!unauthorized.isAuthenticated(), 'raw opaque token is untrusted');
      final trusted = OpaqueTokenAuthenticationToken.authenticated(
        introspection: introspection,
        token: 'opaque-value',
        authorities: introspection.authorities(),
      );
      runner.ensure(trusted.isAuthenticated(), 'authenticated factory grants trust');
      runner.ensure(trusted.obtainName() == 'alice', 'name comes from introspection subject');
      runner.ensure(
        trusted.obtainAuthorities().any((a) => a.obtainAuthority() == 'SCOPE_read'),
        'scope authority mapped',
      );
      trusted.eraseCredentials();
      runner.ensure(trusted.obtainCredentials() == null, 'opaque token erased');
      trusted.updateAuthenticated(false);
      runner.ensure(!trusted.isAuthenticated(), 'revocation works');
    });

    await runner.check('RememberMeAuthenticationToken: marker and erasure', () {
      final token = RememberMeAuthenticationToken.authenticated(
        key: 'remember-key',
        principal: 'alice',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );
      runner.ensure(token.isAuthenticated(), 'remember-me token is authenticated');
      runner.ensure(token.obtainCredentials() == null, 'remember-me carries no credentials');
      token.updateAuthenticated(false);
      runner.ensure(!token.isAuthenticated(), 'revocation works');
    });
  }

  Future<void> _trustResolver(CheckRunner runner) async {
    await runner.check('AuthenticationTrustResolverImpl classifies anonymous, remember-me and full tokens', () {
      const resolver = AuthenticationTrustResolverImpl();
      runner.ensure(resolver.isAnonymous(null), 'null is anonymous');
      runner.ensure(resolver.isAnonymous(AnonymousAuthenticationToken()), 'anonymous token is anonymous');
      runner.ensure(!resolver.isRememberMe(null), 'null is never remember-me');

      final remembered = RememberMeAuthenticationToken.authenticated(key: 'k', principal: 'alice');
      runner.ensure(resolver.isRememberMe(remembered), 'remember-me token is remembered');
      runner.ensure(!resolver.isFullyAuthenticated(remembered), 'remember-me is not fully authenticated');

      final full = UsernamePasswordAuthenticationToken.authenticated(principal: 'alice');
      runner.ensure(resolver.isFullyAuthenticated(full), 'authenticated non-anonymous token is full');
      runner.ensure(!resolver.isAnonymous(full), 'full token is not anonymous');

      final matcherResolver = AuthenticationTrustResolverImpl(
        rememberMeTokenMatchers: [(token) => token.obtainName() == 'alice'],
      );
      runner.ensure(matcherResolver.isRememberMe(full), 'matcher predicate classifies remember-me');
    });
  }
}
