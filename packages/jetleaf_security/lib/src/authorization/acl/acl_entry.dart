import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './permission.dart';
import './sid.dart';

/// {@template access_control_entry}
/// One rule in an ACL: a SID, a permission, and whether it is granted.
///
/// An entry is the unit an administrator edits and the unit an evaluator
/// matches. Entries also carry audit flags so a deployment can request that
/// successful or failed uses of the rule be recorded without changing the
/// decision itself.
///
/// ### Contract and invariants
/// - Implementations are immutable value objects.
/// - [granting] is `true` for a grant and `false` for a deny.
/// - The audit flags never change the outcome; they only select which checks
///   are reported.
///
/// ### See Also
/// - [AclEntry]
/// - [Acl]
/// {@endtemplate}
abstract interface class AccessControlEntry {
  /// The security identity this entry applies to.
  Sid obtainSid();

  /// The permission this entry grants or denies.
  Permission obtainPermission();

  /// Whether this entry grants (`true`) or denies (`false`) [permission].
  bool obtainGranting();

  /// Whether successful uses of this entry should be audited.
  bool obtainAuditSuccess();

  /// Whether failed uses of this entry should be audited.
  bool obtainAuditFailure();
}

/// {@template acl_entry}
/// Default [AccessControlEntry] value object.
///
/// Two entries are equal when their SID, permission, granting flag and audit
/// flags are equal, which lets the admin service detect duplicates and lets the
/// repository replace an entry by value.
///
/// ### Example
/// ```dart
/// final entry = AclEntry.grant(
///   sid: const PrincipalSid('alice'),
///   permission: const BasicPermission('read'),
///   auditSuccess: true,
/// );
/// print(entry.granting); // true
/// ```
///
/// ### See Also
/// - [AccessControlEntry]
/// {@endtemplate}
final class AclEntry with EqualsAndHashCode implements AccessControlEntry {
  final Sid sid;
  @override
  Sid obtainSid() => sid;

  final Permission permission;
  @override
  Permission obtainPermission() => permission;

  final bool granting;
  @override
  bool obtainGranting() => granting;

  final bool auditSuccess;
  @override
  bool obtainAuditSuccess() => auditSuccess;

  final bool auditFailure;
  @override
  bool obtainAuditFailure() => auditFailure;

  /// {@macro acl_entry}
  ///
  /// ### Parameters
  /// - [sid]: the identity the entry applies to.
  /// - [permission]: the capability being granted or denied.
  /// - [granting]: `true` to grant, `false` to deny.
  /// - [auditSuccess]: report successful uses; defaults to `false`.
  /// - [auditFailure]: report failed uses; defaults to `false`.
  const AclEntry({
    required this.sid,
    required this.permission,
    required this.granting,
    this.auditSuccess = false,
    this.auditFailure = false,
  });

  /// Creates a granting entry.
  ///
  /// ### Parameters
  /// - [sid]: the identity the entry applies to.
  /// - [permission]: the granted capability.
  /// - [auditSuccess]: report successful uses; defaults to `false`.
  /// - [auditFailure]: report failed uses; defaults to `false`.
  const AclEntry.grant({
    required Sid sid,
    required Permission permission,
    bool auditSuccess = false,
    bool auditFailure = false,
  }) : this(
          sid: sid,
          permission: permission,
          granting: true,
          auditSuccess: auditSuccess,
          auditFailure: auditFailure,
        );

  /// Creates a denying entry.
  ///
  /// A deny always wins over a grant for the same SID and permission within one
  /// ACL.
  ///
  /// ### Parameters
  /// - [sid]: the identity the entry applies to.
  /// - [permission]: the denied capability.
  /// - [auditSuccess]: report successful uses; defaults to `false`.
  /// - [auditFailure]: report failed uses; defaults to `false`.
  const AclEntry.deny({
    required Sid sid,
    required Permission permission,
    bool auditSuccess = false,
    bool auditFailure = false,
  }) : this(
          sid: sid,
          permission: permission,
          granting: false,
          auditSuccess: auditSuccess,
          auditFailure: auditFailure,
        );

  /// Returns a copy with the given fields replaced.
  ///
  /// Audit flags that are not passed keep their current value; the granting
  /// flag is always taken from [granting] when supplied.
  ///
  /// ### Parameters
  /// - [sid]: replacement SID.
  /// - [permission]: replacement permission.
  /// - [granting]: replacement grant/deny flag.
  /// - [auditSuccess]: replacement success-audit flag.
  /// - [auditFailure]: replacement failure-audit flag.
  ///
  /// ### Returns
  /// A new entry; this instance is unchanged.
  AclEntry copyWith({
    Sid? sid,
    Permission? permission,
    bool? granting,
    bool? auditSuccess,
    bool? auditFailure,
  }) =>
      AclEntry(
        sid: sid ?? this.sid,
        permission: permission ?? this.permission,
        granting: granting ?? this.granting,
        auditSuccess: auditSuccess ?? this.auditSuccess,
        auditFailure: auditFailure ?? this.auditFailure,
      );

  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        sid,
        permission,
        granting,
        auditSuccess,
        auditFailure,
      ];
}
