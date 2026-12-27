import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

import './acl_test_support.dart';

void main() {
  const identity = SimpleObjectIdentity(type: 'report', identifier: 7);
  const owner = PrincipalSid('owner');
  const alice = PrincipalSid('alice');
  const read = BasicPermission('read');

  late InMemoryAclService service;
  late MethodSecurityInterceptor interceptor;

  setUp(() {
    service = InMemoryAclService();
    service.createAcl(identity, owner);
    service.insertEntry(identity, AclEntry.grant(sid: alice, permission: read));
    interceptor = MethodSecurityInterceptor(
      permissionEvaluator: AclPermissionEvaluator(aclService: service),
    );
  });

  group('hasPermission in @PreAuthorize', () {
    test('invokes the method when the ACL grants the permission', () async {
      final result = await SecurityContextHolder.runWithContext(
        () => interceptor.intercept<String>(
          annotations: const [PreAuthorize("hasPermission(#doc, 'read')")],
          arguments: {'doc': identity},
          invocation: () async => 'ok',
        ),
        SecurityContext(user('alice')),
      );
      expect(result, equals('ok'));
    });

    test('throws AccessDeniedException when the ACL denies the permission', () async {
      expect(
        () => SecurityContextHolder.runWithContext(
          () => interceptor.intercept<String>(
            annotations: const [PreAuthorize("hasPermission(#doc, 'write')")],
            arguments: {'doc': identity},
            invocation: () async => 'ok',
          ),
          SecurityContext(user('alice')),
        ),
        throwsA(isA<AccessDeniedException>()),
      );
    });

    test('denies anonymous callers', () async {
      expect(
        () => SecurityContextHolder.runWithContext(
          () => interceptor.intercept<String>(
            annotations: const [PreAuthorize("hasPermission(#doc, 'read')")],
            arguments: {'doc': identity},
            invocation: () async => 'ok',
          ),
          SecurityContext(anonymous()),
        ),
        throwsA(isA<AccessDeniedException>()),
      );
    });
  });
}
