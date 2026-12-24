import 'package:jetleaf_core/lang.dart'
    show IllegalArgumentException, IllegalStateException;
import 'package:jetleaf_security/src/authorization/acl/acl.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_entry.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_repository.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_service.dart';
import 'package:jetleaf_security/src/authorization/acl/object_identity.dart';
import 'package:jetleaf_security/src/authorization/acl/permission.dart';
import 'package:jetleaf_security/src/authorization/acl/sid.dart';
import 'package:test/test.dart';

void main() {
  const child = SimpleObjectIdentity(type: 'report', identifier: 7);
  const parent = SimpleObjectIdentity(type: 'folder', identifier: 1);
  const owner = PrincipalSid('alice');
  const auditor = AuthoritySid('ROLE_AUDITOR');

  group('InMemoryAclRepository', () {
    late InMemoryAclRepository repository;

    setUp(() => repository = InMemoryAclRepository());

    test('saves and finds an ACL by identity', () {
      final acl = Acl(objectIdentity: child, owner: owner);
      repository.save(acl);
      expect(repository.findByObjectIdentity(child), equals(acl));
      expect(
        repository.findByObjectIdentity(const SimpleObjectIdentity(type: 'missing', identifier: 0)),
        isNull,
      );
    });

    test('rejects duplicate saves and updates of missing records', () {
      repository.save(Acl(objectIdentity: child, owner: owner));
      expect(
        () => repository.save(Acl(objectIdentity: child, owner: owner)),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => repository.update(Acl(objectIdentity: parent, owner: owner)),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('finds ACLs by owner, entry SID and parent', () {
      final parentAcl = Acl(objectIdentity: parent, owner: owner);
      final childAcl = Acl(
        objectIdentity: child,
        owner: const PrincipalSid('bob'),
        entries: [
          AclEntry.grant(sid: auditor, permission: BasicPermission('read')),
        ],
        parent: parent,
      );
      repository.save(parentAcl);
      repository.save(childAcl);

      expect(repository.findBySid(owner), contains(parentAcl));
      expect(repository.findBySid(auditor), contains(childAcl));
      expect(repository.findChildren(parent), contains(childAcl));
    });

    test('returns the parent chain nearest first and tolerates cycles', () {
      repository.save(Acl(objectIdentity: parent, owner: owner));
      repository.save(Acl(objectIdentity: child, owner: owner, parent: parent));

      expect(repository.findAclChain(child).map((acl) => acl.objectIdentity), [child, parent]);

      // Force a cycle directly through update and verify the walk terminates.
      repository.update(
        Acl(objectIdentity: parent, owner: owner, parent: child),
      );
      expect(repository.findAclChain(child).length, equals(2));
    });

    test('delete detaches children', () {
      repository.save(Acl(objectIdentity: parent, owner: owner));
      repository.save(Acl(objectIdentity: child, owner: owner, parent: parent));

      repository.delete(parent);

      expect(repository.findByObjectIdentity(parent), isNull);
      expect(repository.findByObjectIdentity(child)?.parent, isNull);
    });
  });

  group('InMemoryAclService', () {
    late InMemoryAclService service;

    setUp(() => service = InMemoryAclService());

    test('creates, reads and rejects duplicate ACLs', () {
      final acl = service.createAcl(child, owner);
      expect(service.readAcl(child), equals(acl));
      expect(service.findAcl(parent), isNull);
      expect(() => service.createAcl(child, owner), throwsA(isA<IllegalArgumentException>()));
      expect(() => service.readAcl(parent), throwsA(isA<IllegalStateException>()));
    });

    test('inserts, updates and deletes entries', () {
      service.createAcl(child, owner);
      final grant = AclEntry.grant(sid: auditor, permission: BasicPermission('read'));
      service.insertEntry(child, grant);

      expect(
        () => service.insertEntry(child, grant),
        throwsA(isA<IllegalArgumentException>()),
      );

      final deny = grant.copyWith(granting: false);
      final updated = service.updateEntry(child, deny);
      expect(updated.entryFor(auditor, 'read')?.granting, isFalse);

      final cleared = service.deleteEntry(child, deny);
      expect(cleared.entries, isEmpty);
      expect(
        () => service.deleteEntry(child, deny),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('sets parents and rejects cycles', () {
      service.createAcl(parent, owner);
      service.createAcl(child, owner);
      service.updateParent(child, parent);
      expect(service.readAcl(child).parent, equals(parent));

      expect(
        () => service.updateParent(parent, child),
        throwsA(isA<IllegalArgumentException>()),
      );

      service.updateParent(child, null);
      expect(service.readAcl(child).parent, isNull);
    });

    test('finds ACLs for several SIDs without duplicates', () {
      service.createAcl(parent, owner);
      service.createAcl(child, owner);

      final found = service.findAclsForSids([owner, owner]);
      expect(found.length, equals(2));
    });

    test('deleteAcl rejects unknown identities', () {
      expect(() => service.deleteAcl(child), throwsA(isA<IllegalStateException>()));
    });
  });
}
