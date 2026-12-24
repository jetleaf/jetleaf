import 'package:jetleaf_security/src/authorization/acl/acl_audit.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_entry.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_permission_evaluator.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_service.dart';
import 'package:jetleaf_security/src/authorization/acl/object_identity.dart';
import 'package:jetleaf_security/src/authorization/acl/permission.dart';
import 'package:jetleaf_security/src/authorization/acl/sid.dart';
import 'package:test/test.dart';

import './acl_test_support.dart';

final class RecordingAuditor implements AclAuditor {
  final List<AclAuditEvent> events = [];

  @override
  void record(AclAuditEvent event) => events.add(event);
}

void main() {
  const child = SimpleObjectIdentity(type: 'report', identifier: 7);
  const parent = SimpleObjectIdentity(type: 'folder', identifier: 1);
  const owner = PrincipalSid('owner');
  const alice = PrincipalSid('alice');
  const auditorRole = AuthoritySid('ROLE_AUDITOR');
  const read = BasicPermission('read');
  const write = BasicPermission('write');

  late InMemoryAclService service;
  late AclPermissionEvaluator evaluator;

  setUp(() {
    service = InMemoryAclService();
    evaluator = AclPermissionEvaluator(aclService: service);
  });

  group('principal and authority SIDs', () {
    test('owner receives every permission', () {
      service.createAcl(child, alice);
      expect(evaluator.hasPermission(user('alice'), child, 'approve'), isTrue);
    });

    test('a grant matches a principal SID', () {
      service.createAcl(child, owner);
      service.insertEntry(child, AclEntry.grant(sid: alice, permission: read));
      expect(evaluator.hasPermission(user('alice'), child, 'read'), isTrue);
      expect(evaluator.hasPermission(user('bob'), child, 'read'), isFalse);
    });

    test('a grant matches an authority SID held by the caller', () {
      service.createAcl(child, owner);
      service.insertEntry(child, AclEntry.grant(sid: auditorRole, permission: read));
      expect(
        evaluator.hasPermission(user('bob', ['ROLE_USER', 'ROLE_AUDITOR']), child, 'read'),
        isTrue,
      );
      expect(evaluator.hasPermission(user('bob', ['ROLE_USER']), child, 'read'), isFalse);
    });

    test('any of the caller SIDs can satisfy an entry', () {
      service.createAcl(child, owner);
      service.insertEntry(child, AclEntry.grant(sid: const AuthoritySid('ROLE_B'), permission: read));
      expect(evaluator.hasPermission(user('bob', ['ROLE_A', 'ROLE_B']), child, 'read'), isTrue);
    });
  });

  group('grant and deny precedence', () {
    test('a deny wins over a grant for the same requested permission', () {
      service.createAcl(child, owner);
      service.insertEntry(child, AclEntry.grant(sid: alice, permission: read));
      service.insertEntry(
        child,
        AclEntry.deny(
          sid: alice,
          permission: CumulativePermission('READ_WRITE', [read, write]),
        ),
      );
      expect(evaluator.hasPermission(user('alice'), child, 'read'), isFalse);
    });

    test('a deny overrides owner access', () {
      service.createAcl(child, alice);
      service.insertEntry(child, AclEntry.deny(sid: alice, permission: write));
      expect(evaluator.hasPermission(user('alice'), child, 'write'), isFalse);
      expect(evaluator.hasPermission(user('alice'), child, 'read'), isTrue);
    });

    test('cumulative permissions satisfy a narrower request', () {
      service.createAcl(child, owner);
      service.insertEntry(
        child,
        AclEntry.grant(
          sid: alice,
          permission: CumulativePermission('READ_WRITE', [read, write]),
        ),
      );
      expect(evaluator.hasPermission(user('alice'), child, 'write'), isTrue);
      expect(evaluator.hasPermission(user('alice'), child, 'approve'), isFalse);
    });
  });

  group('parent inheritance', () {
    setUp(() {
      service.createAcl(parent, owner);
      service.createAcl(child, owner);
      service.updateParent(child, parent);
    });

    test('a child without a matching entry inherits the parent grant', () {
      service.insertEntry(parent, AclEntry.grant(sid: auditorRole, permission: read));
      expect(evaluator.hasPermission(user('bob', ['ROLE_AUDITOR']), child, 'read'), isTrue);
    });

    test('a matching child deny stops inheritance', () {
      service.insertEntry(parent, AclEntry.grant(sid: auditorRole, permission: read));
      service.insertEntry(child, AclEntry.deny(sid: auditorRole, permission: read));
      expect(evaluator.hasPermission(user('bob', ['ROLE_AUDITOR']), child, 'read'), isFalse);
    });

    test('a matching child grant stops inheritance of a parent deny', () {
      service.insertEntry(parent, AclEntry.deny(sid: auditorRole, permission: read));
      service.insertEntry(child, AclEntry.grant(sid: auditorRole, permission: read));
      expect(evaluator.hasPermission(user('bob', ['ROLE_AUDITOR']), child, 'read'), isTrue);
    });

    test('owner access is found at any level of the chain', () {
      expect(evaluator.hasPermission(user('owner'), child, 'write'), isTrue);
    });
  });

  group('fail closed', () {
    test('anonymous callers are denied even when an ACL grants ROLE_ANONYMOUS', () {
      service.createAcl(child, owner);
      service.insertEntry(
        child,
        AclEntry.grant(sid: const AuthoritySid('ROLE_ANONYMOUS'), permission: read),
      );
      expect(evaluator.hasPermission(anonymous(), child, 'read'), isFalse);
    });

    test('a null authentication is denied', () {
      service.createAcl(child, owner);
      service.insertEntry(child, AclEntry.grant(sid: alice, permission: read));
      expect(evaluator.hasPermission(null, child, 'read'), isFalse);
    });

    test('a non-authentication object is denied', () {
      expect(evaluator.hasPermission('alice', child, 'read'), isFalse);
    });

    test('a missing ACL is denied', () {
      expect(evaluator.hasPermission(user('alice'), child, 'read'), isFalse);
    });
  });

  group('id-based form', () {
    test('resolves the same decision from an id and type', () {
      service.createAcl(child, owner);
      service.insertEntry(child, AclEntry.grant(sid: alice, permission: read));
      expect(evaluator.hasPermissionForId(user('alice'), 7, 'report', 'read'), isTrue);
      expect(evaluator.hasPermissionForId(user('alice'), 7, 'report', 'write'), isFalse);
      expect(evaluator.hasPermissionForId(user('alice'), 8, 'report', 'read'), isFalse);
      expect(evaluator.hasPermissionForId(null, 7, 'report', 'read'), isFalse);
    });
  });

  group('audit', () {
    test('records a denied access when the entry asks for failure auditing', () {
      final auditor = RecordingAuditor();
      final audited = AclPermissionEvaluator(aclService: service, auditor: auditor);
      service.createAcl(child, owner);
      service.insertEntry(
        child,
        AclEntry.deny(sid: alice, permission: read, auditFailure: true),
      );

      expect(audited.hasPermission(user('alice'), child, 'read'), isFalse);
      expect(auditor.events, hasLength(1));
      expect(auditor.events.single.kind, equals(AclAuditKind.accessDenied));
      expect(auditor.events.single.sid, equals(alice));
    });

    test('records a granted access when the entry asks for success auditing', () {
      final auditor = RecordingAuditor();
      final audited = AclPermissionEvaluator(aclService: service, auditor: auditor);
      service.createAcl(child, owner);
      service.insertEntry(
        child,
        AclEntry.grant(sid: alice, permission: read, auditSuccess: true),
      );

      expect(audited.hasPermission(user('alice'), child, 'read'), isTrue);
      expect(auditor.events.single.kind, equals(AclAuditKind.accessGranted));
    });

    test('does not record when no audit flag applies', () {
      final auditor = RecordingAuditor();
      final audited = AclPermissionEvaluator(aclService: service, auditor: auditor);
      service.createAcl(child, owner);
      service.insertEntry(child, AclEntry.grant(sid: alice, permission: read));

      expect(audited.hasPermission(user('alice'), child, 'read'), isTrue);
      expect(auditor.events, isEmpty);
    });
  });
}
