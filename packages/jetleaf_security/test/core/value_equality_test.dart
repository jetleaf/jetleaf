import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:test/test.dart';

void main() {
  group('Value equality', () {
    test('granted authorities compare by value', () {
      final first = SimpleGrantedAuthority('ROLE_USER');
      final second = SimpleGrantedAuthority('ROLE_USER');

      expect(first, equals(second));
      expect(first.hashCode, equals(second.hashCode));
      expect(first, isNot(SimpleGrantedAuthority('ROLE_ADMIN')));
    });

    test('distinct annotation types with the same value are not equal', () {
      expect(const PreAuthorize('x'), isNot(const PostAuthorize('x')));
      expect(const PreAuthorize('x'), equals(const PreAuthorize('x')));
    });

    test('tokens compare by identity-relevant fields only', () {
      final first = UsernamePasswordAuthenticationToken.unauthenticated(
        principal: 'alice',
        credentials: 'secret-one',
      );
      final second = UsernamePasswordAuthenticationToken.unauthenticated(
        principal: 'alice',
        credentials: 'secret-two',
      );

      expect(first, equals(second),
          reason: 'credentials are secrets and must not affect equality');

      final different = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );
      expect(first, isNot(different));
    });

    test('claims and authorization decisions compare by value', () {
      expect(
        JwtClaimsSet({'sub': 'alice'}),
        equals(JwtClaimsSet({'sub': 'alice'})),
      );
      expect(AuthorizationDecision.granted, equals(AuthorizationDecision(true)));
      expect(AuthorizationDecision.granted, isNot(AuthorizationDecision.denied));
    });

    test('configuration objects compare by value', () {
      const first = CorsConfiguration(allowedOrigins: ['https://app.example.com']);
      const second = CorsConfiguration(allowedOrigins: ['https://app.example.com']);

      expect(first, equals(second));
      expect(first.hashCode, equals(second.hashCode));
    });

    test('security context compares by its authentication', () {
      final authentication = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
      );
      expect(SecurityContext(authentication), equals(SecurityContext(authentication)));
      expect(SecurityContext(authentication), isNot(SecurityContext(null)));
    });

    test('token equality is stable when trust is revoked', () {
      final token = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
      );
      final hash = token.hashCode;

      token.isAuthenticated = false;

      expect(token.hashCode, hash);
      expect(
        token,
        equals(UsernamePasswordAuthenticationToken.authenticated(principal: 'alice')),
      );
    });

    test('security context compares its authentication by identity', () {
      final first = UsernamePasswordAuthenticationToken.authenticated(principal: 'alice');
      final second = UsernamePasswordAuthenticationToken.authenticated(principal: 'alice');

      expect(first, equals(second));
      expect(SecurityContext(first), isNot(SecurityContext(second)));
      expect(SecurityContext(first), equals(SecurityContext(first)));
    });

    test('security context hash is stable when its authentication is revoked', () {
      final authentication = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
      );
      final context = SecurityContext(authentication);
      final hash = context.hashCode;

      authentication.isAuthenticated = false;

      expect(context.hashCode, hash);
    });

    test('anonymous tokens issued with different keys are not equal', () {
      expect(
        AnonymousAuthenticationToken(key: 'first'),
        isNot(AnonymousAuthenticationToken(key: 'second')),
      );
    });

    test('in-memory user manager returns defensive copies', () async {
      final manager = InMemoryUserDetailsManager([
        SecurityUser(username: 'alice', password: 'one'),
      ]);

      final first = await manager.loadUserByUsername('alice');
      (first as SecurityUser).password = 'two';
      final second = await manager.loadUserByUsername('alice');

      expect(second.password, 'one');
    });

    test('in-memory user manager persists upgraded passwords', () async {
      final manager = InMemoryUserDetailsManager([
        SecurityUser(username: 'alice', password: 'one'),
      ]);

      final updated = await manager.updatePassword(
        await manager.loadUserByUsername('alice'),
        'two',
      );

      expect(updated.password, 'two');
      expect((await manager.loadUserByUsername('alice')).password, 'two');
    });
  });
}