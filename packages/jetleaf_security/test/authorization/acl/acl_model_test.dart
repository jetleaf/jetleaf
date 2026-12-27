import 'package:jetleaf_security/src/authorization/acl/acl.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_entry.dart';
import 'package:jetleaf_security/src/authorization/acl/object_identity.dart';
import 'package:jetleaf_security/src/authorization/acl/permission.dart';
import 'package:jetleaf_security/src/authorization/acl/sid.dart';
import 'package:test/test.dart';

void main() {
  group('ObjectIdentity', () {
    test('simple identities compare by value', () {
      const a = SimpleObjectIdentity(type: 'invoice', identifier: 7);
      const b = SimpleObjectIdentity(type: 'invoice', identifier: 7);
      const c = SimpleObjectIdentity(type: 'invoice', identifier: 8);
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test('default resolver returns identities unchanged', () {
      const resolver = DefaultObjectIdentityResolver();
      const identity = SimpleObjectIdentity(type: 'invoice', identifier: 7);
      expect(resolver.resolve(identity), same(identity));
    });

    test('default resolver falls back to the runtime type', () {
      const resolver = DefaultObjectIdentityResolver();
      final identity = resolver.resolve(#symbol);
      expect(identity.obtainType(), equals('Symbol'));
      expect(identity.obtainIdentifier(), equals(#symbol));
      expect(resolver.resolve(null).obtainType(), equals('null'));
    });
  });

  group('Sid', () {
    test('principal and authority SIDs compare by value and type', () {
      expect(const PrincipalSid('alice'), equals(const PrincipalSid('alice')));
      expect(const AuthoritySid('ROLE_ADMIN'), equals(const AuthoritySid('ROLE_ADMIN')));
      expect(
        const PrincipalSid('ROLE_ADMIN'),
        isNot(equals(const AuthoritySid('ROLE_ADMIN'))),
      );
      expect(const PrincipalSid('alice').obtainValue(), equals('alice'));
      expect(const AuthoritySid('ROLE_ADMIN').obtainValue(), equals('ROLE_ADMIN'));
    });
  });

  group('Permission', () {
    test('basic permission only includes an equal name', () {
      const read = BasicPermission('read');
      expect(read.includes(const BasicPermission('read')), isTrue);
      expect(read.includes(const BasicPermission('write')), isFalse);
    });

    test('cumulative permission includes its members and nested bundles', () {
      final bundle = CumulativePermission('READ_WRITE', [
        const BasicPermission('read'),
        CumulativePermission('WRITE_DELETE', [
          const BasicPermission('write'),
          const BasicPermission('delete'),
        ]),
      ]);
      expect(bundle.includes(const BasicPermission('read')), isTrue);
      expect(bundle.includes(const BasicPermission('write')), isTrue);
      expect(bundle.includes(const BasicPermission('delete')), isTrue);
      expect(bundle.includes(const BasicPermission('approve')), isFalse);
      expect(bundle.includes(bundle), isTrue);
    });
  });

  group('AclEntry', () {
    test('grant and deny constructors set the granting flag', () {
      const sid = PrincipalSid('alice');
      const permission = BasicPermission('read');
      expect(
        const AclEntry.grant(sid: sid, permission: permission).granting,
        isTrue,
      );
      expect(
        const AclEntry.deny(sid: sid, permission: permission).granting,
        isFalse,
      );
    });

    test('entries compare by all fields', () {
      const sid = PrincipalSid('alice');
      const permission = BasicPermission('read');
      const base = AclEntry.grant(sid: sid, permission: permission);
      expect(base, equals(AclEntry.grant(sid: sid, permission: permission)));
      expect(base, isNot(equals(base.copyWith(auditSuccess: true))));
      expect(base.copyWith(granting: false).granting, isFalse);
    });
  });

  group('Acl', () {
    const identity = SimpleObjectIdentity(type: 'report', identifier: 7);
    const owner = PrincipalSid('alice');
    const entry = AclEntry.grant(
      sid: AuthoritySid('ROLE_AUDITOR'),
      permission: BasicPermission('read'),
    );

    test('entries are unmodifiable and findable', () {
      final acl = Acl(objectIdentity: identity, owner: owner, entries: [entry]);
      expect(acl.isNotEmpty(), isTrue);
      expect(acl.entryFor(const AuthoritySid('ROLE_AUDITOR'), 'read'), equals(entry));
      expect(acl.entryFor(const AuthoritySid('ROLE_AUDITOR'), 'write'), isNull);
      expect(() => acl.entries.add(entry), throwsUnsupportedError);
    });

    test('copyWith can replace and clear the parent', () {
      const parent = SimpleObjectIdentity(type: 'folder', identifier: 1);
      final acl = Acl(objectIdentity: identity, owner: owner, parent: parent);
      expect(acl.copyWith(owner: const PrincipalSid('bob')).owner, equals(const PrincipalSid('bob')));
      expect(acl.copyWith().parent, equals(parent));
      expect(acl.copyWith(removeParent: true).parent, isNull);
    });
  });
}
