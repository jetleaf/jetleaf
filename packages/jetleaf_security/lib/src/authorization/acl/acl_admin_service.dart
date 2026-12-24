import 'package:jetleaf_core/lang.dart' show IllegalStateException;

import './acl.dart';
import './acl_audit.dart';
import './acl_entry.dart';
import './acl_service.dart';
import './object_identity.dart';
import './permission.dart';
import './sid.dart';

/// {@template acl_admin_service}
/// Administrative operations for editing ACL entries.
///
/// It sits above [AclService] and expresses intent instead of raw entry edits:
/// [grant] and [revoke] upsert the entry for one SID and permission, while
/// [removeEntry] deletes it. Each mutation can emit an [AclAuditEvent] so
/// permission changes are traceable.
///
/// ### Contract and invariants
/// - [grant] stores a granting entry, replacing any existing entry for the same
///   SID and permission name.
/// - [revoke] stores a denying entry rather than deleting the grant, so deny
///   precedence keeps the permission off even if another grant exists.
/// - [removeEntry] deletes the entry entirely and throws
///   [IllegalStateException] when it is absent.
/// - An audit event is emitted only when the edited entry has
///   [AccessControlEntry.auditSuccess] or [AccessControlEntry.auditFailure]
///   set.
///
/// ### See Also
/// - [DefaultAclAdminService]
/// - [AclAuditor]
/// {@endtemplate}
abstract interface class AclAdminService {
  /// Grants [permission] to [sid] on [objectIdentity].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  /// - [sid]: the identity receiving the permission.
  /// - [permission]: the capability to grant.
  /// - [auditSuccess]: audit successful uses of the entry.
  /// - [auditFailure]: audit failed uses of the entry.
  ///
  /// ### Returns
  /// The updated ACL.
  Acl grant(
    ObjectIdentity objectIdentity,
    Sid sid,
    Permission permission, {
    bool auditSuccess = false,
    bool auditFailure = false,
  });

  /// Denies [permission] to [sid] on [objectIdentity].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  /// - [sid]: the identity losing the permission.
  /// - [permission]: the capability to deny.
  /// - [auditSuccess]: audit successful uses of the entry.
  /// - [auditFailure]: audit failed uses of the entry.
  ///
  /// ### Returns
  /// The updated ACL.
  Acl revoke(
    ObjectIdentity objectIdentity,
    Sid sid,
    Permission permission, {
    bool auditSuccess = false,
    bool auditFailure = false,
  });

  /// Removes the entry for [sid] and [permission] from [objectIdentity].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  /// - [sid]: the identity whose entry is removed.
  /// - [permission]: the permission whose entry is removed.
  ///
  /// ### Returns
  /// The updated ACL.
  Acl removeEntry(
    ObjectIdentity objectIdentity,
    Sid sid,
    Permission permission,
  );

  /// Lists the entries currently stored on [objectIdentity].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  ///
  /// ### Returns
  /// An unmodifiable list in insertion order.
  List<AclEntry> entries(ObjectIdentity objectIdentity);
}

/// {@template default_acl_admin_service}
/// Default [AclAdminService] built on an [AclService] and an [AclAuditor].
///
/// ### Example
/// ```dart
/// final admin = DefaultAclAdminService(aclService: aclService);
/// admin.grant(
///   identity,
///   const PrincipalSid('alice'),
///   const BasicPermission('approve'),
///   auditSuccess: true,
/// );
/// ```
///
/// ### See Also
/// - [AclAdminService]
/// - [NoOpAclAuditor]
/// {@endtemplate}
final class DefaultAclAdminService implements AclAdminService {
  /// Service used to read and write ACLs.
  final AclService aclService;

  /// Receiver of audit events for edited entries.
  final AclAuditor auditor;

  /// {@macro default_acl_admin_service}
  ///
  /// ### Parameters
  /// - [aclService]: the ACL source; required.
  /// - [auditor]: audit receiver; defaults to [NoOpAclAuditor].
  const DefaultAclAdminService({
    required this.aclService,
    this.auditor = const NoOpAclAuditor(),
  });

  @override
  Acl grant(
    ObjectIdentity objectIdentity,
    Sid sid,
    Permission permission, {
    bool auditSuccess = false,
    bool auditFailure = false,
  }) {
    final entry = AclEntry.grant(
      sid: sid,
      permission: permission,
      auditSuccess: auditSuccess,
      auditFailure: auditFailure,
    );
    final acl = _upsert(objectIdentity, entry);
    _audit(acl, entry, AclAuditKind.grant);
    return acl;
  }

  @override
  Acl revoke(
    ObjectIdentity objectIdentity,
    Sid sid,
    Permission permission, {
    bool auditSuccess = false,
    bool auditFailure = false,
  }) {
    final entry = AclEntry.deny(
      sid: sid,
      permission: permission,
      auditSuccess: auditSuccess,
      auditFailure: auditFailure,
    );
    final acl = _upsert(objectIdentity, entry);
    _audit(acl, entry, AclAuditKind.revoke);
    return acl;
  }

  @override
  Acl removeEntry(
    ObjectIdentity objectIdentity,
    Sid sid,
    Permission permission,
  ) {
    final acl = aclService.readAcl(objectIdentity);
    final entry = acl.entryFor(sid, permission.obtainName());
    if (entry == null) {
      throw IllegalStateException(
        'No entry for $sid and ${permission.obtainName()} exists on $objectIdentity.',
      );
    }
    return aclService.deleteEntry(objectIdentity, entry);
  }

  @override
  List<AclEntry> entries(ObjectIdentity objectIdentity) =>
      List.unmodifiable(aclService.readAcl(objectIdentity).entries);

  /// Inserts [entry] or replaces the entry with the same SID and permission
  /// name.
  Acl _upsert(ObjectIdentity objectIdentity, AclEntry entry) {
    final acl = aclService.readAcl(objectIdentity);
    if (acl.entryFor(entry.sid, entry.permission.obtainName()) == null) {
      return aclService.insertEntry(objectIdentity, entry);
    }
    return aclService.updateEntry(objectIdentity, entry);
  }

  /// Emits an audit event when [entry] requests auditing.
  void _audit(Acl acl, AclEntry entry, AclAuditKind kind) {
    if (!entry.auditSuccess && !entry.auditFailure) return;
    auditor.record(
      AclAuditEvent(
        kind: kind,
        objectIdentity: acl.objectIdentity,
        sid: entry.sid,
        permission: entry.permission,
      ),
    );
  }
}
