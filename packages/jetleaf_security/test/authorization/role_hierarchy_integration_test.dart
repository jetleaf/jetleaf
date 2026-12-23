import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

Authentication authenticated(String role) =>
    UsernamePasswordAuthenticationToken.authenticated(
      principal: 'admin',
      authorities: {SimpleGrantedAuthority(role)},
    );

void main() {
  group('Role hierarchy propagation', () {
    final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_USER');

    test('authority managers expand roles through the hierarchy', () {
      final manager = AuthorityAuthorizationManager<RequestAuthorizationContext>.hasRole(
        'USER',
        roleHierarchy: hierarchy,
      );
      expect(
        manager
            .check(
              () => authenticated('ROLE_ADMIN'),
              RequestAuthorizationContext(MockServerHttpRequest()),
            )
            .isGranted,
        isTrue,
      );
    });

    test('expression managers honour the same hierarchy', () {
      final manager = ExpressionAuthorizationManager<RequestAuthorizationContext>(
        "hasRole('USER')",
        roleHierarchy: hierarchy,
      );
      expect(
        manager
            .check(
              () => authenticated('ROLE_ADMIN'),
              RequestAuthorizationContext(MockServerHttpRequest()),
            )
            .isGranted,
        isTrue,
      );
    });

    test('withRoleHierarchy copies an expression manager', () {
      final original = ExpressionAuthorizationManager<RequestAuthorizationContext>(
        "hasRole('USER')",
      );
      final copy = original.withRoleHierarchy(hierarchy);
      expect(copy.expression, original.expression);
      expect(copy.roleHierarchy, same(hierarchy));
      expect(
        copy
            .check(
              () => authenticated('ROLE_ADMIN'),
              RequestAuthorizationContext(MockServerHttpRequest()),
            )
            .isGranted,
        isTrue,
        reason: 'the copied manager must use the new hierarchy at evaluation time',
      );
    });
  });

  group('Role hierarchy parsing', () {
    test('semicolons, commas and sibling roles are parsed', () {
      final hierarchy = RoleHierarchy(
        'ROLE_ADMIN > ROLE_MODERATOR ROLE_USER; '
        'ROLE_MODERATOR > ROLE_USER, '
        'ROLE_AUDITOR > ROLE_READER',
      );

      final reachable = hierarchy
          .getReachableGrantedAuthorities({
            const SimpleGrantedAuthority('ROLE_ADMIN'),
          })
          .map((authority) => authority.authority)
          .toSet();

      expect(
        reachable,
        containsAll(['ROLE_ADMIN', 'ROLE_MODERATOR', 'ROLE_USER']),
      );
      expect(
        hierarchy
            .getReachableGrantedAuthorities({
              const SimpleGrantedAuthority('ROLE_AUDITOR'),
            })
            .map((authority) => authority.authority),
        contains('ROLE_READER'),
      );
    });

    test('malformed rules are rejected instead of silently skipped', () {
      expect(
        () => RoleHierarchy('ROLE_ADMIN'),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => RoleHierarchy('ROLE_ADMIN >'),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => RoleHierarchy('ROLE_ADMIN >> ROLE_USER'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('a failed parse leaves the previous hierarchy intact', () {
      final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_USER');

      expect(
        () => hierarchy.setHierarchy('ROLE_ADMIN >'),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        hierarchy
            .getReachableGrantedAuthorities({
              const SimpleGrantedAuthority('ROLE_ADMIN'),
            })
            .map((authority) => authority.authority),
        contains('ROLE_USER'),
      );
    });

    test('reachable authorities are a non-growable list', () {
      final reachable = RoleHierarchy('ROLE_ADMIN > ROLE_USER')
          .getReachableGrantedAuthorities({
        const SimpleGrantedAuthority('ROLE_ADMIN'),
      });

      expect(
        () => reachable.add(const SimpleGrantedAuthority('ROLE_EXTRA')),
        throwsA(isA<UnsupportedError>()),
      );
    });
  });
}