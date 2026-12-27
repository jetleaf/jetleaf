import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/src/authorization/acl/acl_admin_service.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_audit.dart';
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
  const identity = SimpleObjectIdentity(type: 'invoice', identifier: 21);
  const owner = PrincipalSid('owner');
  const alice = PrincipalSid('alice');
  const approve = BasicPermission('approve');

  late InMemoryAclService service;

  setUp(() {
    service = InMemoryAclService();
    service.createAcl(identity, owner);
  });

  group('grant and revoke', () {
    test('grant stores a granting entry', () {
      final admin = DefaultAclAdminService(aclService: service);
      admin.grant(identity, alice, approve);

      final entries = admin.entries(identity);
      expect(entries, hasLength(1));
      expect(entries.single.granting, isTrue);
      expect(entries.single.sid, equals(alice));
    });

    test('grant replaces an existing entry for the same SID and permission', () {
      final admin = DefaultAclAdminService(aclService: service);
      admin.grant(identity, alice, approve);
      admin.grant(identity, alice, approve, auditSuccess: true);

      final entries = admin.entries(identity);
      expect(entries, hasLength(1));
      expect(entries.single.auditSuccess, isTrue);
    });

    test('revoke turns the entry into a deny', () {
      final admin = DefaultAclAdminService(aclService: service);
      final evaluator = AclPermissionEvaluator(aclService: service);

      admin.grant(identity, alice, approve);
      expect(evaluator.hasPermission(user('alice'), identity, 'approve'), isTrue);

      admin.revoke(identity, alice, approve);
      expect(admin.entries(identity), hasLength(1));
      expect(admin.entries(identity).single.granting, isFalse);
      expect(evaluator.hasPermission(user('alice'), identity, 'approve'), isFalse);
    });

    test('removeEntry deletes and rejects a second removal', () {
      final admin = DefaultAclAdminService(aclService: service);
      admin.grant(identity, alice, approve);
      admin.removeEntry(identity, alice, approve);

      expect(admin.entries(identity), isEmpty);
      expect(
        () => admin.removeEntry(identity, alice, approve),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });

  group('audit', () {
    test('grant with an audit flag records a grant event', () {
      final auditor = RecordingAuditor();
      final admin = DefaultAclAdminService(aclService: service, auditor: auditor);

      admin.grant(identity, alice, approve, auditSuccess: true);

      expect(auditor.events, hasLength(1));
      expect(auditor.events.single.kind, equals(AclAuditKind.grant));
      expect(auditor.events.single.objectIdentity, equals(identity));
    });

    test('revoke with an audit flag records a revoke event', () {
      final auditor = RecordingAuditor();
      final admin = DefaultAclAdminService(aclService: service, auditor: auditor);

      admin.revoke(identity, alice, approve, auditFailure: true);

      expect(auditor.events.single.kind, equals(AclAuditKind.revoke));
    });

    test('an edit without audit flags records nothing', () {
      final auditor = RecordingAuditor();
      final admin = DefaultAclAdminService(aclService: service, auditor: auditor);

      admin.grant(identity, alice, approve);

      expect(auditor.events, isEmpty);
    });
  });
}
