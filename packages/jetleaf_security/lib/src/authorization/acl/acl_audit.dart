import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './object_identity.dart';
import './permission.dart';
import './sid.dart';

/// {@template acl_audit_kind}
/// Why an [AclAuditEvent] was produced.
///
/// The kind lets a listener route administrative changes separately from
/// access checks without inspecting the message text.
///
/// ### See Also
/// - [AclAuditEvent]
/// {@endtemplate}
enum AclAuditKind {
  /// An administrator added or re-granted an entry.
  grant,

  /// An administrator removed or denied an entry.
  revoke,

  /// A permission check succeeded and an entry asked for success auditing.
  accessGranted,

  /// A permission check failed and an entry asked for failure auditing.
  accessDenied,
}

/// {@template acl_audit_event}
/// Immutable record of one ACL decision worth reporting.
///
/// Access checks produce [AclAuditKind.accessGranted] or
/// [AclAuditKind.accessDenied] events for matching entries whose audit flags
/// are set. Administrative edits produce [AclAuditKind.grant] or
/// [AclAuditKind.revoke] events. The event deliberately carries no timestamp so
/// it is deterministic and comparable in tests; a listener that needs time can
/// read the clock when it records the event.
///
/// ### Contract and invariants
/// - Value object: kind, object identity, SID and permission define equality.
/// - [permission] is the permission that was checked or edited.
///
/// ### Example
/// ```dart
/// final event = AclAuditEvent(
///   kind: AclAuditKind.accessDenied,
///   objectIdentity: identity,
///   sid: const PrincipalSid('mallory'),
///   permission: const BasicPermission('write'),
/// );
/// ```
///
/// ### See Also
/// - [AclAuditor]
/// {@endtemplate}
final class AclAuditEvent with EqualsAndHashCode {
  /// What happened.
  final AclAuditKind kind;

  /// The object the decision concerned.
  final ObjectIdentity objectIdentity;

  /// The SID that matched, or the SID whose entry was edited.
  final Sid sid;

  /// The permission that was checked or edited.
  final Permission permission;

  /// {@macro acl_audit_event}
  ///
  /// ### Parameters
  /// - [kind]: what happened.
  /// - [objectIdentity]: the object concerned.
  /// - [sid]: the identity involved.
  /// - [permission]: the capability involved.
  const AclAuditEvent({
    required this.kind,
    required this.objectIdentity,
    required this.sid,
    required this.permission,
  });

  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        kind,
        objectIdentity,
        sid,
        permission,
      ];
}

/// {@template acl_auditor}
/// Consumer of [AclAuditEvent]s.
///
/// The evaluator and admin service call an auditor when a matching entry has
/// its audit flags set. Implement it to write a log line, emit a metric or
/// forward to a compliance store. Auditing never changes an authorization
/// decision, and a throwing auditor is the implementation's responsibility to
/// contain.
///
/// ### Contract and invariants
/// - Implementations must be safe to call concurrently.
/// - [record] must return quickly; slow work belongs on a queue.
///
/// ### See Also
/// - [NoOpAclAuditor]
/// {@endtemplate}
abstract interface class AclAuditor {
  /// Records [event].
  ///
  /// ### Parameters
  /// - [event]: the decision or edit to report.
  void record(AclAuditEvent event);
}

/// {@template no_op_acl_auditor}
/// [AclAuditor] that discards every event.
///
/// It is the default so auditing is opt-in and costs nothing until an
/// application installs a real auditor.
/// {@endtemplate}
final class NoOpAclAuditor implements AclAuditor {
  /// {@macro no_op_acl_auditor}
  const NoOpAclAuditor();

  @override
  void record(AclAuditEvent event) {}
}
