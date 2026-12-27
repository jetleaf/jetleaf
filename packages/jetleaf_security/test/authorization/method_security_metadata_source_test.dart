import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:test/test.dart';

import './method_security_test_support.dart';

StandardMethodDeclaration interfaceMethod(
  String name,
  List<ReflectableAnnotation> annotations,
) => StandardMethodDeclaration(
  name: name,
  isPublic: true,
  isSynthetic: false,
  type: MethodDeclaration,
  returnType: syntheticLink('Object', Object),
  annotations: annotations.map(syntheticAnnotation).toList(growable: false),
);

void main() {
  group('PrePostAnnotationSecurityMetadataSource', () {
    const source = PrePostAnnotationSecurityMetadataSource();

    test('method-level annotation overrides class-level of the same type', () {
      final method = registerSyntheticMethod<SyntheticOwnerA>(
        name: 'save',
        classAnnotations: const [PreAuthorize('class-rule')],
        methodAnnotations: const [PreAuthorize('method-rule')],
      );

      expect(source.obtainAttributes(method), [const PreAuthorize('method-rule')]);
    });

    test('different annotation families from the class and method both apply', () {
      final method = registerSyntheticMethod<SyntheticOwnerB>(
        name: 'save',
        classAnnotations: const [Secured(['ROLE_ADMIN'])],
        methodAnnotations: const [PreAuthorize("hasRole('ADMIN')")],
      );

      final attributes = source.obtainAttributes(method);
      expect(attributes, contains(const PreAuthorize("hasRole('ADMIN')")));
      expect(attributes, contains(const Secured(['ROLE_ADMIN'])));
    });

    test('class-level annotation is inherited from a superclass', () {
      registerSyntheticClass<SyntheticOwnerC>(
        annotations: const [RolesAllowed(['ADMIN'])],
      );
      final method = registerSyntheticMethod<SyntheticOwnerD>(
        name: 'read',
        superClass: syntheticLink('SyntheticOwnerC', SyntheticOwnerC),
      );

      expect(source.obtainAttributes(method), [const RolesAllowed(['ADMIN'])]);
    });

    test('method annotation is inherited from an implemented interface', () {
      registerSyntheticClass<SyntheticOwnerE>(
        methods: [
          interfaceMethod('load', const [PreAuthorize("hasAuthority('read')")]),
        ],
      );
      final method = registerSyntheticMethod<SyntheticOwnerF>(
        name: 'load',
        interfaces: [syntheticLink('SyntheticOwnerE', SyntheticOwnerE)],
      );

      expect(
        source.obtainAttributes(method),
        [const PreAuthorize("hasAuthority('read')")],
      );
    });

    test('method annotation is inherited from an overridden method', () {
      registerSyntheticClass<SyntheticOwnerA>(
        methods: [
          interfaceMethod('compute', const [PostAuthorize('returnObject != null')]),
        ],
      );
      final method = registerSyntheticMethod<SyntheticOwnerB>(
        name: 'compute',
        superClass: syntheticLink('SyntheticOwnerA', SyntheticOwnerA),
      );

      expect(
        source.obtainAttributes(method),
        [const PostAuthorize('returnObject != null')],
      );
    });

    test('meta-annotations are resolved', () {
      registerSyntheticClass<AdminOnly>(
        annotations: const [PreAuthorize("hasRole('ADMIN')")],
      );
      final method = registerSyntheticMethod<SyntheticOwnerC>(
        name: 'manage',
        methodAnnotations: const [AdminOnly()],
      );

      expect(
        source.obtainAttributes(method),
        [const PreAuthorize("hasRole('ADMIN')")],
      );
    });

    test('attributes are cached per method', () {
      final method = registerSyntheticMethod<SyntheticOwnerD>(
        name: 'cached',
        methodAnnotations: const [PreAuthorize('permitAll()')],
      );

      expect(
        identical(source.obtainAttributes(method), source.obtainAttributes(method)),
        isTrue,
      );
    });
  });

  group('EnablementAwareMethodSecurityMetadataSource', () {
    test('defaults match EnableMethodSecurity defaults', () {
      final source = EnablementAwareMethodSecurityMetadataSource();

      expect(source.obtainPrePostEnabled(), isTrue);
      expect(source.obtainSecuredEnabled(), isFalse);
      expect(source.obtainJsr250Enabled(), isFalse);
      expect(source.obtainFilterEnabled(), isTrue);
    });

    test('filters annotation families by the enablement switches', () {
      final method = registerSyntheticMethod<SyntheticOwnerE>(
        name: 'guarded',
        methodAnnotations: const [
          PreAuthorize('permitAll()'),
          Secured(['ROLE_USER']),
          RolesAllowed(['USER']),
          PreFilter('true'),
        ],
      );
      final source = EnablementAwareMethodSecurityMetadataSource(
        enablement: const EnableMethodSecurity(
          securedEnabled: true,
          jsr250Enabled: false,
          filterEnabled: false,
        ),
      );

      final attributes = source.obtainAttributes(method);
      expect(attributes, contains(const PreAuthorize('permitAll()')));
      expect(attributes, contains(const Secured(['ROLE_USER'])));
      expect(attributes, isNot(contains(const RolesAllowed(['USER']))));
      expect(attributes, isNot(contains(const PreFilter('true'))));
    });

    test('setEnablement invalidates cached attributes', () {
      final method = registerSyntheticMethod<SyntheticOwnerF>(
        name: 'guarded',
        methodAnnotations: const [Secured(['ROLE_USER'])],
      );
      final source = EnablementAwareMethodSecurityMetadataSource();

      expect(source.obtainAttributes(method), isEmpty);
      source.updateEnablement(const EnableMethodSecurity(securedEnabled: true));
      expect(source.obtainAttributes(method), [const Secured(['ROLE_USER'])]);
    });

    test('setEntryApplication reads a directly declared EnableMethodSecurity', () {
      final entry = registerSyntheticClass<SyntheticOwnerA>(
        annotations: const [
          EnableMethodSecurity(securedEnabled: true, jsr250Enabled: true),
        ],
      );
      final source = EnablementAwareMethodSecurityMetadataSource();

      source.setEntryApplication(entry);
      expect(source.obtainSecuredEnabled(), isTrue);
      expect(source.obtainJsr250Enabled(), isTrue);
      expect(source.obtainPrePostEnabled(), isTrue);
    });
  });
}
