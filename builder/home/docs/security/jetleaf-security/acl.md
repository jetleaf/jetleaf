---
title: Domain-object ACLs
description: Object identities, SIDs, permissions and entries, with the service, cache, audit and expression integration.
---

# Domain-object ACLs

An access control list (ACL) records who may do what to one specific domain
object: this invoice, this report, this folder. This page explains the ACL
model, the repository and service that store and edit it, and how it plugs into
the security expression `hasPermission`. It is for application code that needs
per-object authorization instead of, or alongside, per-request rules.

## The model

An ACL is attached to an object, not to a URL. A URL rule answers "may this
caller reach this endpoint"; an ACL answers "may this caller act on this object
with this permission". Two requests to the same path that load different
objects therefore get different decisions, and the decision survives a reload
because it is keyed by an identity value, not by a live instance.

```mermaid
flowchart TD
  A[Requested object] --> B[Resolve ObjectIdentity]
  B --> C[Load ACL chain]
  C --> D{Matching entry for a caller SID?}
  D -- yes --> E{Any matching deny?}
  E -- yes --> F[Deny]
  E -- no --> G[Grant]
  D -- no --> H{Caller is owner?}
  H -- yes --> G
  H -- no --> I{Parent exists?}
  I -- yes --> C
  I -- no --> F
```

*The evaluator walks from the object to its ancestors and stops at the first ACL that decides.*

### ObjectIdentity

`ObjectIdentity` is the ACL lookup key. It exposes `obtainType()` and
`obtainIdentifier()`, and `SimpleObjectIdentity` is the default immutable
implementation with a const constructor, as in
`SimpleObjectIdentity(type: 'invoice', identifier: 42)`.

The type must be stable and non-empty for a persisted identity. The identifier
may be any value the application can round-trip; `null` is allowed, but then
only one object of that type can be addressed.

An `ObjectIdentityResolver` turns the object named in an expression into this
key. `DefaultObjectIdentityResolver` returns an `ObjectIdentity` unchanged and
otherwise uses the runtime type plus the object itself. Supply your own resolver
when an entity already carries an id:

```dart title="lib/invoice_identity.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

final class Invoice {
  const Invoice({required this.id, required this.region});

  final int id;
  final String region;
}

@Component()
class InvoiceIdentityResolver implements ObjectIdentityResolver {
  const InvoiceIdentityResolver();

  @override
  ObjectIdentity resolve(Object? domainObject) {
    if (domainObject is Invoice) {
      return SimpleObjectIdentity(
        type: 'invoice',
        identifier: domainObject.id,
      );
    }
    return const DefaultObjectIdentityResolver().resolve(domainObject);
  }
}
```

### Sid

A SID ("security identity") names who an entry applies to. `Sid` exposes
`obtainValue()`, and there are two implementations: `PrincipalSid` for one
person or service, and `AuthoritySid` for everyone holding a role or
fine-grained permission.

A `SidResolver` derives the set of SIDs a caller presents. The default
`AuthenticationSidResolver` returns `PrincipalSid(authentication.obtainName())`
plus one `AuthoritySid` per granted authority. It returns an empty set for
`null`, unauthenticated and anonymous callers, so an anonymous caller is denied
even when an ACL grants `ROLE_ANONYMOUS`. The identity behind that token is
described in [Users and authorities](./users-and-authorities.md).

### Permission

A `Permission` is a named capability such as `read`, `write` or `approve`. The
ACL layer never interprets the name; it asks one permission whether it
`includes` another.

- `BasicPermission('read')` includes only another permission with the same name.
- `CumulativePermission('READ_WRITE', [read, write])` includes `read`, `write`
  and any permission its members include.

This is what makes **cumulative permissions** work: an entry stored as
`READ_WRITE` satisfies a check for `read` without a second entry. `includes`
must be reflexive and transitive, so a permission always satisfies itself.

### AclEntry and Acl

An `AclEntry` is one rule: a `sid`, a `permission`, a `granting` flag, and the
`auditSuccess` / `auditFailure` flags. Use the `AclEntry.grant` and
`AclEntry.deny` factories. The audit flags never change the outcome; they only
select which checks are reported.

An `Acl` ties an `objectIdentity` to an `owner`, a list of `entries`, and an
optional `parent` identity. It is immutable: edit it with `copyWith` and store
the result. The owner is an implicit grantee, but an explicit deny for the owner
is checked first. Within one ACL, **deny beats grant**: if any matching entry is
a deny, the result is a denial even when another matching entry grants.

```dart title="lib/invoice_acl.dart"
import 'package:jetleaf_security/authorization.dart';

const ObjectIdentity invoice42 =
    SimpleObjectIdentity(type: 'invoice', identifier: 42);

const Sid alice = PrincipalSid('alice');
const Sid accountants = AuthoritySid('ROLE_ACCOUNTANT');

/// One entry that satisfies both `read` and `write` checks.
final Permission readWrite = CumulativePermission('READ_WRITE', [
  const BasicPermission('read'),
  const BasicPermission('write'),
]);

final Acl invoiceAcl = Acl(
  objectIdentity: invoice42,
  owner: alice,
  entries: [
    AclEntry.grant(sid: accountants, permission: readWrite),
    AclEntry.deny(
      sid: const PrincipalSid('mallory'),
      permission: const BasicPermission('write'),
    ),
  ],
);
```

Inheritance is resolved by identity, not by copying entries. A `parent` points
at the ACL of a container, and the evaluator follows it only when the child ACL
has no matching entry. Because the parent is read at check time, updating it
immediately affects every child.

## AclRepository

`AclRepository` is the storage contract. It does not evaluate permissions,
enforce authorization or merge inheritance; it answers lookups and returns the
parent chain in order.

| Method | Behavior |
| --- | --- |
| `findByObjectIdentity(identity)` | The stored ACL, or `null` when unknown. |
| `findBySid(sid)` | ACLs that mention the SID as owner or in an entry. |
| `findChildren(parent)` | Direct children only, not the whole subtree. |
| `findAclChain(identity)` | The ACL followed by its ancestors, nearest first, stopping if a parent cycle repeats. |
| `save(acl)` | Store a new ACL. |
| `update(acl)` | Replace the ACL matched by `objectIdentity`. |
| `delete(identity)` | Remove it; unknown identities are ignored. |

Inject the repository when you need the raw chain or want to search by SID:

```dart title="lib/acl_chain_report.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class AclChainReport {
  AclChainReport(this._acls);

  final AclRepository _acls;

  /// Nearest-first identities from the object up to the root ancestor.
  List<ObjectIdentity> chainFor(ObjectIdentity identity) => _acls
      .findAclChain(identity)
      .map((acl) => acl.objectIdentity)
      .toList(growable: false);
}
```

## AclService

`AclService` adds the rules a repository does not carry. It is the collaborator
that the evaluator, the admin service and caching decorators depend on.

- `readAcl` throws `IllegalStateException` when no ACL exists; `findAcl`
  returns `null` instead.
- `createAcl` throws `IllegalArgumentException` when the identity is taken.
- `insertEntry` rejects a duplicate SID and permission name.
- `updateEntry` and `deleteEntry` throw `IllegalStateException` when the entry
  is absent.
- `updateParent` throws `IllegalArgumentException` when the new parent would
  create a cycle, including setting an ACL as its own parent.

```dart title="lib/invoice_filing_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class InvoiceFilingService {
  InvoiceFilingService(this._acls);

  final AclService _acls;

  Acl fileInvoice(int invoiceId, Sid owner, ObjectIdentity folder) {
    final identity = SimpleObjectIdentity(
      type: 'invoice',
      identifier: invoiceId,
    );
    final acl = _acls.createAcl(identity, owner);
    _acls.updateParent(identity, folder);
    return acl;
  }

  Acl shareWithAuditors(int invoiceId) => _acls.insertEntry(
        SimpleObjectIdentity(type: 'invoice', identifier: invoiceId),
        AclEntry.grant(
          sid: const AuthoritySid('ROLE_AUDITOR'),
          permission: const BasicPermission('read'),
        ),
      );
}
```

## AclAdminService

`AclAdminService` expresses intent instead of raw entry edits. `grant` upserts
a granting entry for one SID and permission; `revoke` upserts a denying entry
rather than deleting the grant, so deny precedence keeps the permission off even
if another grant exists; `removeEntry` deletes the entry entirely and throws
when it is absent; `entries` lists what is stored.

`DefaultAclAdminService` is built on an `AclService` and an optional
`AclAuditor`. It is not registered by the auto-configuration, so declare it as a
pod:

```dart title="lib/acl_admin_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class AclAdminConfiguration {
  @Pod()
  AclAdminService aclAdminService(AclService acls, AclAuditor auditor) =>
      DefaultAclAdminService(aclService: acls, auditor: auditor);
}
```

```dart title="lib/invoice_acl_admin.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class InvoiceAclAdmin {
  InvoiceAclAdmin(this._admin);

  final AclAdminService _admin;

  Acl approve(ObjectIdentity invoice, Sid approver) => _admin.grant(
        invoice,
        approver,
        const BasicPermission('approve'),
        auditSuccess: true,
      );

  Acl block(ObjectIdentity invoice, Sid principal) => _admin.revoke(
        invoice,
        principal,
        const BasicPermission('approve'),
      );
}
```

## AclPermissionEvaluator and hasPermission

`AclPermissionEvaluator` implements `PermissionEvaluator`, the strategy behind
`hasPermission(target, permission)` in the expression language. When an
expression calls it, the parser forwards the target, the evaluator resolves it
to an `ObjectIdentity`, loads the ACL chain, and decides.

For each ACL in the chain, nearest first:

1. Collect entries whose SID is one of the caller's SIDs and whose permission
   `includes` the requested permission.
2. If any such entry exists, a deny decides the result; otherwise the grant
   applies. The parent is not consulted once an ACL has a matching entry.
3. If no entry matches but the caller is the ACL owner, access is granted.
4. Otherwise continue with the parent ACL.

When the chain ends without a decision, the result is a denial. A caller with
no SIDs is always denied. This means a child deny stops a parent grant, and a
child grant stops a parent deny.

The default `PermissionEvaluator` is `DenyAllPermissionEvaluator`, so
`hasPermission` denies until you install the ACL-backed one:

```dart title="lib/acl_evaluator_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class AclEvaluatorConfiguration {
  @Pod()
  PermissionEvaluator permissionEvaluator(AclService acls, AclAuditor auditor) =>
      AclPermissionEvaluator(aclService: acls, auditor: auditor);
}
```

With that pod in place, a method guard can use the expression:

```dart title="lib/invoice_approval_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class InvoiceApprovalService {
  @PreAuthorize("hasPermission(#invoice, 'approve')")
  void approve(ObjectIdentity invoice) {
    // Runs only when the ACL grants 'approve' on the invoice.
  }
}
```

`hasPermissionForId` is the same decision for code that knows an id and a type
but not the loaded object, such as a controller that receives `invoiceId` from a
path variable. `AclAuthorizationCheck` wraps the evaluator when a call site
needs a tri-state decision or an exception:

```dart title="lib/invoice_guard.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class InvoiceGuard {
  InvoiceGuard(this._evaluator);

  final AclPermissionEvaluator _evaluator;

  void requireApproval(Object? authentication, ObjectIdentity invoice) {
    AclAuthorizationCheck(_evaluator)
        .enforce(authentication, invoice, 'approve');
  }

  bool canRead(Object? authentication, int invoiceId) =>
      _evaluator.hasPermissionForId(
        authentication,
        invoiceId,
        'invoice',
        'read',
      );
}
```

## Caching

`AclCache` stores `Acl` values by `ObjectIdentity` so repeated checks on the
same object do not hit the repository. `get` returns `null` on a miss, `put`
replaces a value, `evict` removes one identity and `clear` removes everything.
The default `NoOpAclCache` stores nothing, so a deployment only pays for caching
when it installs one.

`CachingAclService` decorates another service: `findAcl` and `readAcl` check the
cache first and populate it on a miss, while chain and search reads are
delegated because they span several identities. Every mutation refreshes or
evicts the affected identity. Mutations made directly on the delegate bypass the
cache, so clear it when you mix both paths.

```dart title="lib/map_acl_cache.dart"
import 'package:jetleaf_security/authorization.dart';

/// Application cache, not part of Jetleaf. Confine it to one request scope or
/// guard it before sharing it across concurrent requests.
final class MapAclCache implements AclCache {
  final Map<ObjectIdentity, Acl> _values = {};

  @override
  Acl? get(ObjectIdentity objectIdentity) => _values[objectIdentity];

  @override
  void put(Acl acl) => _values[acl.objectIdentity] = acl;

  @override
  void evict(ObjectIdentity objectIdentity) => _values.remove(objectIdentity);

  @override
  void clear() => _values.clear();
}
```

```dart title="lib/acl_caching_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

import './map_acl_cache.dart';

@Configuration()
class AclCachingConfiguration {
  @Pod()
  AclCache aclCache() => MapAclCache();

  @Pod()
  AclService aclService(AclRepository repository, AclCache cache) =>
      CachingAclService(
        delegate: InMemoryAclService(repository),
        cache: cache,
      );
}
```

## Auditing

An `AclAuditor` consumes `AclAuditEvent`s. Each event carries a `kind`, the
`objectIdentity`, the `sid` and the `permission`. The kinds are `grant` and
`revoke` for administrative edits, and `accessGranted` / `accessDenied` for
checks. The event has no timestamp on purpose so it is deterministic and
comparable in tests; a listener that needs time reads the clock when it records
the event.

Auditing is opt-in. The default `NoOpAclAuditor` discards everything, and an
event is produced only when the edited or matching entry has its audit flag
set. Auditing never changes a decision. Keep `record` fast; slow work belongs on
a queue.

```dart title="lib/acl_auditor.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_security/authorization.dart';

@Component()
class LoggingAclAuditor implements AclAuditor {
  static final Log _log = LogFactory.getLog('acl-audit');

  @override
  void record(AclAuditEvent event) {
    _log.info(
      '${event.kind.name} ${event.permission.obtainName()} for '
      '${event.sid.obtainValue()} on '
      '${event.objectIdentity.obtainType()}:'
      '${event.objectIdentity.obtainIdentifier()}',
    );
  }
}
```

The auditor pod replaces the default through the security pod override
post-processor. For it to see checks, also pass it to the evaluator as shown in
the previous section; the evaluator and the admin service each receive the
auditor through their own constructor.

## In-memory implementations

`InMemoryAclRepository` is a map keyed by `ObjectIdentity`, intended for tests,
demos and single-process deployments. Keys rely on the value equality of the
identity. It is not synchronized, so populate it before sharing it across
concurrent requests or guard external mutation. `save` throws
`IllegalArgumentException` for a duplicate, `update` throws
`IllegalStateException` when the record is missing, and `delete` also detaches
children by clearing their parent.

`InMemoryAclService` implements every `AclService` rule over any
`AclRepository`; when none is supplied it creates an `InMemoryAclRepository`.
The auto-configuration registers both by default. To be explicit, for example
in a test profile, declare them yourself:

```dart title="lib/in_memory_acl_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class InMemoryAclConfiguration {
  @Pod()
  AclRepository aclRepository() => InMemoryAclRepository();

  @Pod()
  AclService aclService(AclRepository repository) =>
      InMemoryAclService(repository);
}
```

## Designing real storage

A database-backed repository keeps the same contract; only the storage changes.
Use these rules when you implement one.

- Key the ACL row by the `(type, identifier)` pair of `ObjectIdentity`, with a
  unique constraint on the pair. Encode the identifier so equal values compare
  equal after a round-trip.
- Store `owner` and the nullable `parent` on the ACL row. `findChildren` and
  `findAclChain` read the parent column, so index it.
- Store entries as child rows or a serialized column, preserving insertion
  order. `entryFor` matches the first entry by SID and permission name, and the
  evaluator relies on that order.
- Index entry SIDs and owners so `findBySid` does not scan every ACL.
- Map a unique-constraint violation on `save` to `IllegalArgumentException`, and
  a missing row on `update` to `IllegalStateException`, matching the in-memory
  contract.
- On `delete`, clear the parent of every child before removing the row, or the
  children keep a dangling pointer.
- Guard `findAclChain` with a visited set so a cycle written directly to the
  table cannot loop forever.
- Keep the repository free of decision logic. Inheritance, owner grants and
  deny precedence belong to the evaluator, and validation belongs to the
  service.

Register your repository as the `AclRepository` pod and let the default service
validate over it. `DatabaseAclRepository` below is your own `@Component`
implementing the contract; it is not part of Jetleaf.

```dart title="lib/acl_storage_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

import './database_acl_repository.dart';

@Configuration()
class AclStorageConfiguration {
  @Pod()
  AclRepository aclRepository(DatabaseAclRepository repository) => repository;

  @Pod()
  AclService aclService(AclRepository repository) =>
      InMemoryAclService(repository);
}
```

The ACL types are exported from `package:jetleaf_security/authorization.dart`.
For the general authorization model, see
[Access control models](../concepts/access-control-models.md); for how rules
compose and produce decisions, see
[Authorization managers and decisions](./authorization-managers.md); and for
how the current identity is stored, see
[Security context and SecurityContextHolder](./security-context.md).
