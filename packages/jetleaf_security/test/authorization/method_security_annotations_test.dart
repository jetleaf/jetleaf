import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

void main() {
  group('Method security annotations', () {
    test('authorization annotations are reflectable Jetleaf annotations', () {
      const pre = PreAuthorize("hasRole('ADMIN')");
      const post = PostAuthorize('returnObject.owner == authentication.name');
      const secured = Secured(['ROLE_USER']);
      const roles = RolesAllowed(['USER']);

      expect(pre, isA<ReflectableAnnotation>());
      expect(post, isA<ReflectableAnnotation>());
      expect(secured, isA<ReflectableAnnotation>());
      expect(roles, isA<ReflectableAnnotation>());

      expect(pre.annotationType, PreAuthorize);
      expect(post.annotationType, PostAuthorize);
      expect(secured.annotationType, Secured);
      expect(roles.annotationType, RolesAllowed);
    });

    test('filter and binding annotations are reflectable', () {
      const preFilter = PreFilter('filterObject.owner == authentication.name');
      const postFilter = PostFilter('filterObject.owner == authentication.name');
      const p = SecurityParameter('userId');
      const principal = AuthenticationPrincipal();
      const context = CurrentSecurityContext();
      const returnObject = AuthorizeReturnObject('returnObject != null');

      for (final annotation in <ReflectableAnnotation>[
        preFilter,
        postFilter,
        p,
        principal,
        context,
        returnObject,
      ]) {
        expect(annotation, isA<ReflectableAnnotation>());
      }

      expect(preFilter.annotationType, PreFilter);
      expect(postFilter.annotationType, PostFilter);
      expect(p.annotationType, SecurityParameter);
      expect(principal.annotationType, AuthenticationPrincipal);
      expect(context.annotationType, CurrentSecurityContext);
      expect(returnObject.annotationType, AuthorizeReturnObject);
    });

    test('enable annotations are reflectable', () {
      expect(const EnableMethodSecurity(), isA<ReflectableAnnotation>());
      expect(const EnableMethodSecurity().annotationType, EnableMethodSecurity);
    });

    test('EnableMethodSecurity exposes the documented defaults', () {
      const enable = EnableMethodSecurity();

      expect(enable.prePostEnabled, isTrue);
      expect(enable.securedEnabled, isFalse);
      expect(enable.jsr250Enabled, isFalse);
      expect(enable.filterEnabled, isTrue);
      expect(enable.authorizeReturnObjectEnabled, isTrue);
    });

    test('annotation value semantics are stable', () {
      expect(const PreAuthorize('a'), equals(const PreAuthorize('a')));
      expect(const PreAuthorize('a').hashCode, equals(const PreAuthorize('a').hashCode));
      expect(const Secured(['A']), isNot(equals(const Secured(['B']))));
      expect(const PreFilter('a', filterTarget: 'ids'), equals(const PreFilter('a', filterTarget: 'ids')));
      expect(const PreFilter('a'), isNot(equals(const PreFilter('a', filterTarget: 'ids'))));
      expect(
        const SecurityParameter('a'),
        equals(const SecurityParameter('a')),
      );
      expect(const AuthenticationPrincipal(expression: 'name'), equals(const AuthenticationPrincipal(expression: 'name')));
      expect(const EnableMethodSecurity(filterEnabled: false), isNot(equals(const EnableMethodSecurity())));
    });
  });

  group('Method security managers', () {
    test('secured manager denies a principal without the authority', () {
      final manager = SecuredAuthorizationManager(['ROLE_ADMIN']);
      final authentication = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );

      expect(
        manager.check(() => authentication, const MethodAuthorizationContext()).isGranted(),
        isFalse,
      );
    });

    test('jsr250 manager normalises role names', () {
      final manager = Jsr250AuthorizationManager(['USER']);
      final authentication = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );

      expect(
        manager.check(() => authentication, const MethodAuthorizationContext()).isGranted(),
        isTrue,
      );
    });
  });
}
