import 'package:jetleaf_security/core.dart' show AccessDeniedException;
import 'package:jetleaf_security/src/authorization/acl/acl_authorization_check.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_entry.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_permission_evaluator.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_service.dart';
import 'package:jetleaf_security/src/authorization/acl/object_identity.dart';
import 'package:jetleaf_security/src/authorization/acl/permission.dart';
import 'package:jetleaf_security/src/authorization/acl/sid.dart';
import 'package:test/test.dart';

import './acl_test_support.dart';

void main() {
  const identity = SimpleObjectIdentity(type: 'report', identifier: 7);
  const owner = PrincipalSid('owner');
  const alice = PrincipalSid('alice');
  const read = BasicPermission('read');

  late InMemoryAclService service;
  late AclAuthorizationCheck check;

  setUp(() {
    service = InMemoryAclService();
    service.createAcl(identity, owner);
    service.insertEntry(identity, AclEntry.grant(sid: alice, permission: read));
    check = AclAuthorizationCheck(AclPermissionEvaluator(aclService: service));
  });

  test('decide maps the evaluator result to a decision', () {
    expect(check.decide(user('alice'), identity, 'read').isGranted(), isTrue);
    expect(check.decide(user('bob'), identity, 'read').isDenied(), isTrue);
  });

  test('denial returns null when granted and an exception otherwise', () {
    expect(check.denial(user('alice'), identity, 'read'), isNull);
    final denied = check.denial(user('bob'), identity, 'read');
    expect(denied, isA<AccessDeniedException>());
    expect(denied?.message, contains('read'));
  });

  test('enforce throws only when denied', () {
    expect(() => check.enforce(user('alice'), identity, 'read'), returnsNormally);
    expect(
      () => check.enforce(user('bob'), identity, 'read'),
      throwsA(isA<AccessDeniedException>()),
    );
  });
}
