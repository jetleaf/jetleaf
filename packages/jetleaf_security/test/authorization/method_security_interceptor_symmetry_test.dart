import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:test/test.dart';

import './method_security_test_support.dart';

void main() {
  group('interceptor annotation ownership', () {
    const before = AuthorizationManagerBeforeMethodInterceptor();
    const after = AuthorizationManagerAfterMethodInterceptor();

    final cases = <(String, ReflectableAnnotation, bool, bool)>[
      ('PreAuthorize', PreAuthorize('true'), true, false),
      ('Secured', Secured(['ROLE_USER']), true, false),
      ('RolesAllowed', RolesAllowed(['USER']), true, false),
      ('PreFilter', PreFilter('true'), true, false),
      ('PostAuthorize', PostAuthorize('true'), false, true),
      ('PostFilter', PostFilter('true'), false, true),
      ('AuthorizeReturnObject', AuthorizeReturnObject('true'), false, true),
    ];

    for (final (label, annotation, ownedByBefore, ownedByAfter) in cases) {
      test('$label is owned by exactly one interceptor', () {
        final method = registerSyntheticMethod<SyntheticOwnerA>(
          name: 'guarded$label',
          methodAnnotations: [annotation],
        );

        expect(before.canIntercept(method), ownedByBefore, reason: 'before $label');
        expect(after.canIntercept(method), ownedByAfter, reason: 'after $label');
        expect(
          before.canIntercept(method) != after.canIntercept(method),
          isTrue,
          reason: '$label must not be owned by both or neither interceptor',
        );
      });
    }

    test('a method without security attributes is owned by neither', () {
      final method = registerSyntheticMethod<SyntheticOwnerB>(name: 'plain');

      expect(before.canIntercept(method), isFalse);
      expect(after.canIntercept(method), isFalse);
    });

    test('mixed attributes activate both interceptors', () {
      final method = registerSyntheticMethod<SyntheticOwnerC>(
        name: 'mixed',
        methodAnnotations: const [
          PreAuthorize('true'),
          PostFilter('true'),
        ],
      );

      expect(before.canIntercept(method), isTrue);
      expect(after.canIntercept(method), isTrue);
    });
  });
}
