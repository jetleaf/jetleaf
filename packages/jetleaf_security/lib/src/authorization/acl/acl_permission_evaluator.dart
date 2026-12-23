import '../../core/identity/authentication.dart';
import '../expression/expression_parser.dart';
import './acl.dart';
import './acl_audit.dart';
import './acl_entry.dart';
import './acl_service.dart';
import './object_identity.dart';
import './permission.dart';
import './sid.dart';

/// {@template acl_permission_evaluator}
/// [PermissionEvaluator] backed by domain-object ACLs.
///
/// It plugs the ACL subsystem into the security expression language: when an
/// expression calls `hasPermission(target, 'read')`, the parser forwards the
/// target here, this evaluator resolves it to an [ObjectIdentity], loads the
/// ACL chain and decides whether any SID of the caller is granted the
/// permission.
///
/// ### Decision rules
/// For each ACL in the chain, nearest first:
///
/// 1. Collect entries whose SID is one of the caller's SIDs and whose
///    permission [Permission.includes] the requested permission.
/// 2. If any such entry exists, a deny decides the result; otherwise the grant
///    applies. The parent is not consulted once an ACL has a matching entry.
/// 3. If no entry matches but the caller is the ACL owner, access is granted.
/// 4. Otherwise continue with the parent ACL.
///
/// When the chain ends without a decision the result is a denial. A caller with
/// no SIDs (anonymous, unauthenticated or `null`) is always denied.
///
/// ### Contract and invariants
/// - Side-effect free apart from optional [auditor] notifications.
/// - Fails closed: a missing ACL, an unknown target or an unknown permission
///   denies.
/// - Safe to call concurrently when the collaborators are.
///
/// ### Example
/// ```dart
/// final evaluator = AclPermissionEvaluator(aclService: aclService);
/// final allowed = evaluator.hasPermission(
///   authentication,
///   invoice,
///   'approve',
/// );
/// ```
///
/// ### See Also
/// - [AclService]
/// - [Permission]
/// - [SidResolver]
/// {@endtemplate}
final class AclPermissionEvaluator implements PermissionEvaluator {
  /// Source of ACLs and inheritance chains.
  final AclService aclService;

  /// Strategy that derives the caller's SIDs.
  final SidResolver sidResolver;

  /// Strategy that turns a domain object into an ACL key.
  final ObjectIdentityResolver identityResolver;

  /// Receiver of audit events selected by entry audit flags.
  final AclAuditor auditor;

  /// {@macro acl_permission_evaluator}
  ///
  /// ### Parameters
  /// - [aclService]: the ACL source; required.
  /// - [sidResolver]: SID strategy; defaults to
  ///   [AuthenticationSidResolver].
  /// - [identityResolver]: identity strategy; defaults to
  ///   [DefaultObjectIdentityResolver].
  /// - [auditor]: audit receiver; defaults to [NoOpAclAuditor].
  AclPermissionEvaluator({
    required this.aclService,
    this.sidResolver = const AuthenticationSidResolver(),
    this.identityResolver = const DefaultObjectIdentityResolver(),
    this.auditor = const NoOpAclAuditor(),
  });

  @override
  bool hasPermission(Object? authentication, Object? target, String permission) {
    if (authentication is! Authentication) return false;
    final identity = identityResolver.resolve(target);
    return _decide(authentication, identity, permission);
  }

  /// Decides the id-based permission check.
  ///
  /// The expression contract only defines the three-argument
  /// [hasPermission], and Dart has no method overloading, so the form that
  /// addresses a target by identifier and type is exposed as this distinct
  /// method. It is the entry point for code that knows a row id but not the
  /// loaded object, such as a controller that receives `invoiceId` from a path
  /// variable.
  ///
  /// ### Parameters
  /// - [authentication]: the current authentication; a non-[Authentication]
  ///   value is denied.
  /// - [targetId]: the identifier of the domain object.
  /// - [targetType]: the domain object type.
  /// - [permission]: the requested permission name.
  ///
  /// ### Returns
  /// `true` only when the ACL chain grants [permission] to one of the caller's
  /// SIDs or to the caller as owner.
  ///
  /// ### Example
  /// ```dart
  /// final allowed = evaluator.hasPermissionForId(
  ///   authentication,
  ///   42,
  ///   'invoice',
  ///   'read',
  /// );
  /// ```
  bool hasPermissionForId(
    Object? authentication,
    Object? targetId,
    String targetType,
    String permission,
  ) {
    if (authentication is! Authentication) return false;
    final identity = SimpleObjectIdentity(
      type: targetType,
      identifier: targetId,
    );
    return _decide(authentication, identity, permission);
  }

  /// Walks the ACL chain for [identity] and applies the decision rules.
  bool _decide(
    Authentication authentication,
    ObjectIdentity identity,
    String permissionName,
  ) {
    final sids = sidResolver.resolve(authentication);
    if (sids.isEmpty) return false;

    final requested = BasicPermission(permissionName);
    final visited = <ObjectIdentity>{};
    var current = aclService.findAcl(identity);

    while (current != null && visited.add(current.objectIdentity)) {
      final matching = current.entries
          .where(
            (entry) =>
                sids.contains(entry.sid) && entry.permission.includes(requested),
          )
          .toList(growable: false);

      if (matching.isNotEmpty) {
        final granted = !matching.any((entry) => !entry.granting);
        _audit(current, matching, granted);
        return granted;
      }

      if (sids.contains(current.owner)) return true;

      final parent = current.parent;
      current = parent == null ? null : aclService.findAcl(parent);
    }
    return false;
  }

  /// Reports matching entries whose audit flags cover [granted].
  void _audit(Acl acl, List<AclEntry> matching, bool granted) {
    for (final entry in matching) {
      final shouldAudit = granted ? entry.auditSuccess : entry.auditFailure;
      if (!shouldAudit) continue;
      auditor.record(
        AclAuditEvent(
          kind: granted
              ? AclAuditKind.accessGranted
              : AclAuditKind.accessDenied,
          objectIdentity: acl.objectIdentity,
          sid: entry.sid,
          permission: entry.permission,
        ),
      );
    }
  }
}
