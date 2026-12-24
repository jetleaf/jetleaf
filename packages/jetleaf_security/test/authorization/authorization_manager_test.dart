import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

Authentication authenticated(String name, List<String> authorities) =>
    UsernamePasswordAuthenticationToken.authenticated(
      principal: name,
      authorities: {
        for (final authority in authorities) SimpleGrantedAuthority(authority),
      },
    );

final class _RememberMeToken extends UsernamePasswordAuthenticationToken
    implements RememberMeAuthentication {
  _RememberMeToken()
      : super.authenticated(
          principal: 'remembered',
          authorities: {const SimpleGrantedAuthority('ROLE_USER')},
        );
}

final class _FixedAuthorizationManager implements AuthorizationManager<Object?> {
  const _FixedAuthorizationManager(this.decision);

  final AuthorizationDecision decision;

  @override
  AuthorizationDecision check(
    AuthenticationSupplier authentication,
    Object? context,
  ) =>
      decision;
}

void main() {
  Authentication? current;

  setUp(() => current = null);

  group('Typed authorization managers', () {
    test('AuthorityAuthorizationManager grants matching roles', () {
      current = authenticated('alice', ['ROLE_ADMIN']);
      final manager =
          AuthorityAuthorizationManager<Object?>.hasRole('ADMIN');

      expect(manager.check(() => current, null).isGranted(), isTrue);
      expect(
        AuthorityAuthorizationManager<Object?>('READ_BILLING')
            .check(() => current, null)
            .isGranted(),
        isFalse,
      );
    });

    test('role hierarchy expands granted authorities', () {
      current = authenticated('alice', ['ROLE_ADMIN']);
      final hierarchy = RoleHierarchy('ROLE_ADMIN > ROLE_USER');
      final manager = AuthorityAuthorizationManager<Object?>.hasRole(
        'USER',
        roleHierarchy: hierarchy,
      );

      expect(manager.check(() => current, null).isGranted(), isTrue);
    });

    test('anyOf short-circuits and allOf denies on first failure', () {
      current = authenticated('alice', ['ROLE_USER']);
      final hasUser = AuthorityAuthorizationManager<Object?>.hasRole('USER');
      final hasAdmin = AuthorityAuthorizationManager<Object?>.hasRole('ADMIN');

      expect(
        AuthorizationManagers.anyOf([hasAdmin, hasUser])
            .check(() => current, null)
            .isGranted(),
        isTrue,
      );
      expect(
        AuthorizationManagers.allOf([hasUser, hasAdmin])
            .check(() => current, null)
            .isGranted(),
        isFalse,
      );
    });

    test('anonymous principals are never fully authenticated', () {
      current = AnonymousAuthenticationToken();
      final manager =
          AuthenticatedAuthorizationManager<Object?>.fullyAuthenticated();

      expect(manager.check(() => current, null).isGranted(), isFalse);
      expect(
        const AuthenticationTrustResolverImpl().isAnonymous(current),
        isTrue,
      );
    });

    test('null authentication is denied', () {
      final manager = AuthorityAuthorizationManager<Object?>('ROLE_USER');
      expect(manager.check(() => current, null).isGranted(), isFalse);
    });
  });

  group('AuthenticatedAuthorizationManager semantics', () {
    test('authenticated() accepts both fully authenticated and remember-me principals', () {
      final manager = AuthenticatedAuthorizationManager<Object?>.authenticated();

      current = authenticated('alice', ['ROLE_USER']);
      expect(manager.check(() => current, null).isGranted(), isTrue);

      current = _RememberMeToken();
      expect(manager.check(() => current, null).isGranted(), isTrue);
    });

    test('fullyAuthenticated() rejects remember-me principals', () {
      final manager = AuthenticatedAuthorizationManager<Object?>.fullyAuthenticated();

      expect(manager.check(() => _RememberMeToken(), null).isGranted(), isFalse);
      expect(
        manager.check(() => authenticated('alice', ['ROLE_USER']), null).isGranted(),
        isTrue,
      );
    });

    test('rememberMe() accepts only remember-me principals', () {
      final manager = AuthenticatedAuthorizationManager<Object?>.rememberMe();

      expect(manager.check(() => _RememberMeToken(), null).isGranted(), isTrue);
      expect(
        manager.check(() => authenticated('alice', ['ROLE_USER']), null).isGranted(),
        isFalse,
        reason: 'a direct sign-in is not a remember-me principal',
      );
      expect(
        manager.check(() => AnonymousAuthenticationToken(), null).isGranted(),
        isFalse,
      );
    });
  });

  group('Any-of authority helpers', () {
    test('hasAnyRole normalizes names and grants on one match', () {
      current = authenticated('alice', ['ROLE_STAFF']);
      final manager = AuthorityAuthorizationManager<Object?>.hasAnyRole(['ADMIN', 'STAFF']);

      expect(manager.check(() => current, null).isGranted(), isTrue);
      expect(
        AuthorityAuthorizationManager<Object?>.hasAnyRole(['ADMIN', 'AUDITOR'])
            .check(() => current, null)
            .isGranted(),
        isFalse,
      );
    });

    test('hasAnyAuthority matches verbatim and an empty list denies', () {
      current = authenticated('alice', ['billing:read']);
      expect(
        AuthorityAuthorizationManager<Object?>.hasAnyAuthority(['billing:read', 'billing:write'])
            .check(() => current, null)
            .isGranted(),
        isTrue,
      );
      expect(
        AuthorityAuthorizationManager<Object?>.hasAnyAuthority(const [])
            .check(() => current, null)
            .isGranted(),
        isFalse,
      );
    });

    test('withHierarchy keeps the any-of set', () {
      current = authenticated('alice', ['ROLE_ADMIN']);
      final manager = AuthorityAuthorizationManager<Object?>.hasAnyRole(['USER', 'AUDITOR'])
          .withHierarchy(RoleHierarchy('ROLE_ADMIN > ROLE_USER'));

      expect(manager.check(() => current, null).isGranted(), isTrue);
    });
  });

  group('AuthorizationDecision tri-state', () {
    test('grant, deny and abstain are distinguishable', () {
      expect(AuthorizationDecision.GRANTED.isGranted(), isTrue);
      expect(AuthorizationDecision.DENIED.isDenied(), isTrue);
      expect(AuthorizationDecision.ABSTAINED.isAbstained(), isTrue);
      expect(AuthorizationDecision.ABSTAINED.isGranted(), isFalse);
      expect(AuthorizationDecision(null).isAbstained(), isTrue);
      expect(AuthorizationDecision.GRANTED, equals(AuthorizationDecision(true)));
      expect(
        AuthorizationDecision.ABSTAINED,
        isNot(equals(AuthorizationDecision.DENIED)),
      );
    });

    test('anyOf propagates abstention but a grant wins', () {
      const abstain = _FixedAuthorizationManager(AuthorizationDecision.abstain());
      const deny = _FixedAuthorizationManager(AuthorizationDecision.DENIED);
      const grant = _FixedAuthorizationManager(AuthorizationDecision.GRANTED);

      expect(
        AuthorizationManagers.anyOf<Object?>([abstain]).check(() => null, null).isAbstained(),
        isTrue,
      );
      expect(
        AuthorizationManagers.anyOf<Object?>([abstain, deny]).check(() => null, null).isDenied(),
        isTrue,
      );
      expect(
        AuthorizationManagers.anyOf<Object?>([abstain, grant]).check(() => null, null).isGranted(),
        isTrue,
      );
    });

    test('allOf propagates abstention but a denial wins', () {
      const abstain = _FixedAuthorizationManager(AuthorizationDecision.abstain());
      const deny = _FixedAuthorizationManager(AuthorizationDecision.DENIED);
      const grant = _FixedAuthorizationManager(AuthorizationDecision.GRANTED);

      expect(
        AuthorizationManagers.allOf<Object?>([abstain, grant]).check(() => null, null).isAbstained(),
        isTrue,
      );
      expect(
        AuthorizationManagers.allOf<Object?>([abstain, deny]).check(() => null, null).isDenied(),
        isTrue,
      );
      expect(
        AuthorizationManagers.allOf<Object?>([grant, grant]).check(() => null, null).isGranted(),
        isTrue,
      );
    });

    test('anyOf accepts a predicate that filters delegates', () {
      const grant = _FixedAuthorizationManager(AuthorizationDecision.GRANTED);
      const deny = _FixedAuthorizationManager(AuthorizationDecision.DENIED);

      expect(
        AuthorizationManagers.anyOf<Object?>(
          [deny, grant],
          (manager) => manager == grant,
        ).check(() => null, null).isGranted(),
        isTrue,
      );
      expect(
        AuthorizationManagers.anyOf<Object?>(
          [deny, grant],
          (manager) => manager == deny,
        ).check(() => null, null).isGranted(),
        isFalse,
      );
    });
  });
}