import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';


class _RequestContext implements SecurityRequestContext {
  const _RequestContext();

  @override
  SecurityRequest obtainRequest() => _FakeRequest();

  @override
  Map<String, String> obtainVariables() => const {};
}

class _FakeRequest implements SecurityRequest {
  @override
  String obtainMethod() => 'GET';

  @override
  Uri obtainRequestURI() => Uri.parse('/');

  @override
  String obtainOrigin() => '127.0.0.1';

  @override
  String obtainContextPath() => '';

  @override
  String? obtainQueryString() => null;

  @override
  Map<String, List<String>> obtainParameterMap() => const {};

  @override
  Map<String, Object> obtainAttributes() => const {};

  @override
  Map<String, String> obtainPathVariables() => const {};

  @override
  int obtainContentLength() => -1;
}

Authentication authenticated(String role) =>
    UsernamePasswordAuthenticationToken.authenticated(
      principal: 'admin',
      authorities: {SimpleGrantedAuthority(role)},
    );

void main() {
  group('Role hierarchy propagation', () {
    final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_USER');

    test('authority managers expand roles through the hierarchy', () {
      final manager = AuthorityAuthorizationManager<_RequestContext>.hasRole(
        'USER',
        roleHierarchy: hierarchy,
      );
      expect(
        manager
            .check(
              () => authenticated('ROLE_ADMIN'),
              const _RequestContext(),
            )
            .isGranted(),
        isTrue,
      );
    });

    test('expression managers honour the same hierarchy', () {
      final manager = ExpressionAuthorizationManager<_RequestContext>(
        "hasRole('USER')",
        roleHierarchy: hierarchy,
      );
      expect(
        manager
            .check(
              () => authenticated('ROLE_ADMIN'),
              const _RequestContext(),
            )
            .isGranted(),
        isTrue,
      );
    });

    test('withRoleHierarchy copies an expression manager', () {
      final original = ExpressionAuthorizationManager<_RequestContext>(
        "hasRole('USER')",
      );
      final copy = original.withRoleHierarchy(hierarchy);
      expect(copy.expression, original.expression);
      expect(copy.roleHierarchy, same(hierarchy));
      expect(
        copy
            .check(
              () => authenticated('ROLE_ADMIN'),
              const _RequestContext(),
            )
            .isGranted(),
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
          .obtainReachableGrantedAuthorities({
            const SimpleGrantedAuthority('ROLE_ADMIN'),
          })
          .map((authority) => authority.obtainAuthority())
          .toSet();

      expect(
        reachable,
        containsAll(['ROLE_ADMIN', 'ROLE_MODERATOR', 'ROLE_USER']),
      );
      expect(
        hierarchy
            .obtainReachableGrantedAuthorities({
              const SimpleGrantedAuthority('ROLE_AUDITOR'),
            })
            .map((authority) => authority.obtainAuthority()),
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
        () => hierarchy.updateHierarchy('ROLE_ADMIN >'),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        hierarchy
            .obtainReachableGrantedAuthorities({
              const SimpleGrantedAuthority('ROLE_ADMIN'),
            })
            .map((authority) => authority.obtainAuthority()),
        contains('ROLE_USER'),
      );
    });

    test('reachable authorities are a non-growable list', () {
      final reachable = RoleHierarchy('ROLE_ADMIN > ROLE_USER')
          .obtainReachableGrantedAuthorities({
        const SimpleGrantedAuthority('ROLE_ADMIN'),
      });

      expect(
        () => reachable.add(const SimpleGrantedAuthority('ROLE_EXTRA')),
        throwsA(isA<UnsupportedError>()),
      );
    });
  });
}