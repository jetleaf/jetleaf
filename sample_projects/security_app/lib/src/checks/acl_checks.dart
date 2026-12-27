import 'package:jetleaf_core/lang.dart' show IllegalArgumentException, IllegalStateException;
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

import 'check.dart';

/// ACL cache that stores values and counts how often it is consulted.
final class _RecordingAclCache implements AclCache {
  final Map<ObjectIdentity, Acl> _entries = {};
  int gets = 0;
  int puts = 0;
  int evictions = 0;

  @override
  Acl? get(ObjectIdentity objectIdentity) {
    gets++;
    return _entries[objectIdentity];
  }

  @override
  void put(Acl acl) {
    puts++;
    _entries[acl.objectIdentity] = acl;
  }

  @override
  void evict(ObjectIdentity objectIdentity) {
    evictions++;
    _entries.remove(objectIdentity);
  }

  @override
  void clear() => _entries.clear();
}

/// Auditor that keeps every event for assertions.
final class _RecordingAclAuditor implements AclAuditor {
  final List<AclAuditEvent> events = [];

  @override
  void record(AclAuditEvent event) => events.add(event);
}

/// Checks ACL storage, inheritance, evaluation, caching and auditing.
class AclChecks implements CheckGroup {
  @override
  String obtainName() => 'Domain-object ACLs';

  @override
  Future<void> run(CheckRunner runner) async {
    await _model(runner);
    await _service(runner);
    await _evaluator(runner);
    await _cachingAndAudit(runner);
  }

  Authentication _alice() => UsernamePasswordAuthenticationToken.authenticated(
        principal: 'alice',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );

  Authentication _bob() => UsernamePasswordAuthenticationToken.authenticated(
        principal: 'bob',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );

  Future<void> _model(CheckRunner runner) async {
    await runner.check('Permissions include themselves and cumulative members', () {
      const read = BasicPermission('read');
      runner.ensure(read.includes(const BasicPermission('read')), 'reflexive');
      runner.ensure(!read.includes(const BasicPermission('write')), 'different name');
      final readWrite = CumulativePermission('read-write', [read, const BasicPermission('write')]);
      runner.ensure(readWrite.includes(const BasicPermission('write')), 'cumulative member');
      runner.ensure(readWrite.includes(const BasicPermission('read-write')), 'own name');
    });

    await runner.check('SIDs resolve from an authentication', () {
      const resolver = AuthenticationSidResolver();
      final alice = resolver.resolve(_alice());
      runner.ensure(alice.contains(const PrincipalSid('alice')), 'principal sid');
      runner.ensure(alice.contains(const AuthoritySid('ROLE_USER')), 'authority sid');
      runner.ensure(resolver.resolve(null).isEmpty, 'null resolves to nothing');
      runner.ensure(resolver.resolve(AnonymousAuthenticationToken()).isEmpty, 'anonymous resolves to nothing');
    });

    await runner.check('Acl value semantics and entry lookup', () {
      const identity = SimpleObjectIdentity(type: 'document', identifier: 1);
      final acl = Acl(
        objectIdentity: identity,
        owner: const PrincipalSid('alice'),
        entries: [
          AclEntry.grant(sid: const PrincipalSid('bob'), permission: const BasicPermission('read')),
        ],
      );
      runner.ensure(acl.entryFor(const PrincipalSid('bob'), 'read') != null, 'entry found by sid and name');
      runner.ensure(acl.entryFor(const PrincipalSid('bob'), 'write') == null, 'missing permission');
      runner.ensure(acl.copyWith().entries.length == acl.entries.length, 'copy keeps entries');
      runner.ensure(acl.isNotEmpty(), 'not empty');
    });
  }

  Future<void> _service(CheckRunner runner) async {
    await runner.check('AclService creates, reads and updates an ACL', () {
      final service = InMemoryAclService();
      const identity = SimpleObjectIdentity(type: 'document', identifier: 1);
      final created = service.createAcl(identity, const PrincipalSid('alice'));
      runner.ensure(created.owner == const PrincipalSid('alice'), 'owner stored');
      runner.ensure(service.readAcl(identity) == created, 'read returns the stored ACL');
      final updated = service.insertEntry(
        identity,
        AclEntry.grant(sid: const PrincipalSid('bob'), permission: const BasicPermission('read')),
      );
      runner.ensure(updated.entries.length == 1, 'entry inserted');
      final afterUpdate = service.updateEntry(
        identity,
        AclEntry.deny(sid: const PrincipalSid('bob'), permission: const BasicPermission('read')),
      );
      runner.ensure(!afterUpdate.entries.single.granting, 'entry replaced');
      runner.ensure(service.deleteEntry(identity, afterUpdate.entries.single).isEmpty(), 'entry deleted');
    });

    await runner.expectThrows<IllegalArgumentException>(
      'AclService rejects a duplicate ACL',
      () {
        final service = InMemoryAclService();
        const identity = SimpleObjectIdentity(type: 'document', identifier: 1);
        service.createAcl(identity, const PrincipalSid('alice'));
        service.createAcl(identity, const PrincipalSid('bob'));
      },
    );

    await runner.expectThrows<IllegalStateException>(
      'AclService rejects reading a missing ACL',
      () => InMemoryAclService().readAcl(const SimpleObjectIdentity(type: 'missing', identifier: 0)),
    );

    await runner.expectThrows<IllegalArgumentException>(
      'AclService rejects a duplicate entry',
      () {
        final service = InMemoryAclService();
        const identity = SimpleObjectIdentity(type: 'document', identifier: 1);
        service.createAcl(identity, const PrincipalSid('alice'));
        final entry = AclEntry.grant(sid: const PrincipalSid('bob'), permission: const BasicPermission('read'));
        service.insertEntry(identity, entry);
        service.insertEntry(identity, entry);
      },
    );

    await runner.check('AclService inheritance chain and children', () {
      final service = InMemoryAclService();
      const parent = SimpleObjectIdentity(type: 'folder', identifier: 1);
      const child = SimpleObjectIdentity(type: 'document', identifier: 2);
      service.createAcl(parent, const PrincipalSid('alice'));
      service.createAcl(child, const PrincipalSid('bob'));
      service.updateParent(child, parent);
      runner.ensure(service.readAclChain(child).length == 2, 'chain contains child and parent');
      runner.ensure(service.findChildren(parent).contains(child), 'child listed under parent');
    });

    await runner.expectThrows<IllegalArgumentException>(
      'AclService rejects a parent cycle',
      () {
        final service = InMemoryAclService();
        const first = SimpleObjectIdentity(type: 'a', identifier: 1);
        const second = SimpleObjectIdentity(type: 'b', identifier: 2);
        service.createAcl(first, const PrincipalSid('alice'));
        service.createAcl(second, const PrincipalSid('alice'));
        service.updateParent(second, first);
        service.updateParent(first, second);
      },
    );
  }

  Future<void> _evaluator(CheckRunner runner) async {
    await runner.check('AclPermissionEvaluator grants an owner and denies a stranger', () {
      final service = InMemoryAclService();
      const identity = SimpleObjectIdentity(type: 'document', identifier: 10);
      service.createAcl(identity, const PrincipalSid('alice'));
      final evaluator = AclPermissionEvaluator(aclService: service);
      runner.ensure(evaluator.hasPermission(_alice(), identity, 'read'), 'owner implicit grant');
      runner.ensure(!evaluator.hasPermission(_bob(), identity, 'read'), 'stranger denied');
      runner.ensure(!evaluator.hasPermission(null, identity, 'read'), 'anonymous denied');
    });

    await runner.check('AclPermissionEvaluator honours grant, deny and inheritance', () {
      final service = InMemoryAclService();
      const parent = SimpleObjectIdentity(type: 'folder', identifier: 1);
      const child = SimpleObjectIdentity(type: 'document', identifier: 2);
      service.createAcl(parent, const PrincipalSid('alice'));
      service.createAcl(child, const PrincipalSid('alice'));
      service.updateParent(child, parent);
      service.insertEntry(
        parent,
        AclEntry.grant(sid: const AuthoritySid('ROLE_USER'), permission: const BasicPermission('read')),
      );
      final evaluator = AclPermissionEvaluator(aclService: service);
      runner.ensure(evaluator.hasPermission(_bob(), child, 'read'), 'inherited from parent');

      service.insertEntry(
        child,
        AclEntry.deny(sid: const AuthoritySid('ROLE_USER'), permission: const BasicPermission('read')),
      );
      runner.ensure(!evaluator.hasPermission(_bob(), child, 'read'), 'child deny wins');
    });

    await runner.check('AclPermissionEvaluator is reachable through hasPermission', () {
      final service = InMemoryAclService();
      const identity = SimpleObjectIdentity(type: 'document', identifier: 11);
      service.createAcl(identity, const PrincipalSid('alice'));
      final evaluator = AclPermissionEvaluator(aclService: service);
      const parser = SecurityExpressionParser();
      final context = SecurityExpressionContext(
        authentication: _alice(),
        arguments: {'document': identity},
        permissionEvaluator: evaluator,
      );
      runner.ensure(parser.evaluate("hasPermission(#document, 'read')", context), 'expression resolves the identity');
      final stranger = SecurityExpressionContext(
        authentication: _bob(),
        arguments: {'document': identity},
        permissionEvaluator: evaluator,
      );
      runner.ensure(!parser.evaluate("hasPermission(#document, 'write')", stranger), 'missing permission denies');
    });

    await runner.check('AclAuthorizationCheck translates a permission into a decision', () {
      final service = InMemoryAclService();
      const identity = SimpleObjectIdentity(type: 'document', identifier: 12);
      service.createAcl(identity, const PrincipalSid('alice'));
      final check = AclAuthorizationCheck(AclPermissionEvaluator(aclService: service));
      runner.ensure(check.decide(_alice(), identity, 'read').isGranted(), 'grant is a granted decision');
      runner.ensure(check.decide(_bob(), identity, 'read').isDenied(), 'deny is a denied decision');
      runner.ensure(check.denial(_alice(), identity, 'read') == null, 'no denial for the owner');
      runner.ensure(check.denial(_bob(), identity, 'read') is AccessDeniedException, 'denial is an AccessDeniedException');
    });

    await runner.expectThrows<AccessDeniedException>(
      'AclAuthorizationCheck.enforce throws on denial',
      () {
        final service = InMemoryAclService();
        const identity = SimpleObjectIdentity(type: 'document', identifier: 13);
        service.createAcl(identity, const PrincipalSid('alice'));
        AclAuthorizationCheck(AclPermissionEvaluator(aclService: service)).enforce(_bob(), identity, 'read');
      },
    );
  }

  Future<void> _cachingAndAudit(CheckRunner runner) async {
    await runner.check('CachingAclService consults and fills the cache', () {
      final cache = _RecordingAclCache();
      final service = CachingAclService(delegate: InMemoryAclService(), cache: cache);
      const identity = SimpleObjectIdentity(type: 'document', identifier: 20);
      service.createAcl(identity, const PrincipalSid('alice'));
      runner.ensure(cache.puts == 1, 'create populates the cache');
      service.readAcl(identity);
      service.readAcl(identity);
      runner.ensure(cache.gets == 2, 'every read consults the cache');
      service.deleteAcl(identity);
      runner.ensure(cache.evictions == 1, 'delete evicts');
    });

    await runner.check('AclAdminService grant, revoke and audit', () {
      final service = InMemoryAclService();
      final auditor = _RecordingAclAuditor();
      final admin = DefaultAclAdminService(aclService: service, auditor: auditor);
      const identity = SimpleObjectIdentity(type: 'document', identifier: 30);
      service.createAcl(identity, const PrincipalSid('alice'));

      admin.grant(identity, const PrincipalSid('bob'), const BasicPermission('read'), auditSuccess: true);
      runner.ensure(admin.entries(identity).length == 1, 'grant inserted');
      runner.ensure(auditor.events.single.kind == AclAuditKind.grant, 'grant audit event');

      admin.revoke(identity, const PrincipalSid('bob'), const BasicPermission('read'), auditFailure: true);
      runner.ensure(!admin.entries(identity).single.granting, 'revoke writes a deny entry');
      runner.ensure(auditor.events.last.kind == AclAuditKind.revoke, 'revoke audit event');

      admin.removeEntry(identity, const PrincipalSid('bob'), const BasicPermission('read'));
      runner.ensure(admin.entries(identity).isEmpty, 'removeEntry deletes it');
    });

    await runner.check('AclPermissionEvaluator emits access audit events', () {
      final service = InMemoryAclService();
      final auditor = _RecordingAclAuditor();
      const identity = SimpleObjectIdentity(type: 'document', identifier: 31);
      service.createAcl(identity, const PrincipalSid('alice'));
      service.insertEntry(
        identity,
        AclEntry.grant(
          sid: const AuthoritySid('ROLE_USER'),
          permission: const BasicPermission('read'),
          auditSuccess: true,
        ),
      );
      service.insertEntry(
        identity,
        AclEntry.deny(
          sid: const AuthoritySid('ROLE_USER'),
          permission: const BasicPermission('write'),
          auditFailure: true,
        ),
      );
      final evaluator = AclPermissionEvaluator(aclService: service, auditor: auditor);
      runner.ensure(evaluator.hasPermission(_alice(), identity, 'read'), 'read granted');
      runner.ensure(!evaluator.hasPermission(_alice(), identity, 'write'), 'write denied');
      final kinds = auditor.events.map((event) => event.kind).toList();
      runner.ensure(kinds.contains(AclAuditKind.accessGranted), 'granted access audited');
      runner.ensure(kinds.contains(AclAuditKind.accessDenied), 'denied access audited');
    });

    await runner.check('NoOpAclCache and NoOpAclAuditor are inert', () {
      const cache = NoOpAclCache();
      cache.put(Acl(objectIdentity: const SimpleObjectIdentity(type: 'a', identifier: 1), owner: const PrincipalSid('a')));
      runner.ensure(cache.get(const SimpleObjectIdentity(type: 'a', identifier: 1)) == null, 'cache stores nothing');
      const auditor = NoOpAclAuditor();
      auditor.record(
        AclAuditEvent(
          kind: AclAuditKind.grant,
          objectIdentity: const SimpleObjectIdentity(type: 'a', identifier: 1),
          sid: const PrincipalSid('a'),
          permission: const BasicPermission('read'),
        ),
      );
    });

    await runner.expectThrows<IllegalStateException>(
      'AclAdminService rejects removing a missing entry',
      () {
        final service = InMemoryAclService();
        const identity = SimpleObjectIdentity(type: 'document', identifier: 32);
        service.createAcl(identity, const PrincipalSid('alice'));
        DefaultAclAdminService(aclService: service)
            .removeEntry(identity, const PrincipalSid('bob'), const BasicPermission('read'));
      },
    );
  }
}
