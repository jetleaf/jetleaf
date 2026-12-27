import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './acl_entry.dart';
import './object_identity.dart';
import './sid.dart';

/// {@template acl}
/// Access control list for one domain object.
///
/// An ACL ties an [objectIdentity] to its [owner] and a list of [entries]. The
/// optional [parent] identity lets a child object inherit the rules of a
/// container: when no entry matches on the child, the evaluator continues with
/// the parent ACL. Inheritance is resolved by following identities, not by
/// copying entries, so updating the parent immediately affects every child.
///
/// ### Contract and invariants
/// - Immutable value object; edit it with [copyWith] and store the result.
/// - [entries] is an unmodifiable snapshot taken at construction.
/// - The owner is an implicit grantee: an owner matches any permission unless
///   an explicit entry for that owner denies it first.
/// - A [parent] cycle is tolerated by readers, which stop when an identity
///   repeats.
///
/// ### Example
/// ```dart
/// final acl = Acl(
///   objectIdentity: const SimpleObjectIdentity(type: 'report', identifier: 7),
///   owner: const PrincipalSid('alice'),
///   entries: [
///     AclEntry.grant(
///       sid: const AuthoritySid('ROLE_AUDITOR'),
///       permission: const BasicPermission('read'),
///     ),
///   ],
/// );
/// ```
///
/// ### See Also
/// - [AclEntry]
/// - [AclRepository]
/// {@endtemplate}
final class Acl with EqualsAndHashCode {
  /// Identity of the protected object.
  final ObjectIdentity objectIdentity;

  /// SID that owns the object and receives implicit access.
  final Sid owner;

  /// Entries stored directly on this ACL, in insertion order.
  final List<AclEntry> entries;

  /// Identity of the ACL to consult when no entry matches, if any.
  final ObjectIdentity? parent;

  /// {@macro acl}
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  /// - [owner]: the owning SID.
  /// - [entries]: the initial entries; copied into an unmodifiable list.
  /// - [parent]: optional parent identity for inheritance.
  Acl({
    required this.objectIdentity,
    required this.owner,
    Iterable<AclEntry> entries = const [],
    this.parent,
  }) : entries = List.unmodifiable(entries);

  /// Returns a copy with the supplied fields replaced.
  ///
  /// Passing [parent] replaces the parent; pass [removeParent] to clear it,
  /// because a `null` [parent] argument means "keep the current parent".
  ///
  /// ### Parameters
  /// - [owner]: replacement owner.
  /// - [entries]: replacement entry list.
  /// - [parent]: replacement parent identity.
  /// - [removeParent]: when `true`, clears the parent regardless of [parent].
  ///
  /// ### Returns
  /// A new ACL; this instance is unchanged.
  Acl copyWith({
    Sid? owner,
    Iterable<AclEntry>? entries,
    ObjectIdentity? parent,
    bool removeParent = false,
  }) =>
      Acl(
        objectIdentity: objectIdentity,
        owner: owner ?? this.owner,
        entries: entries ?? this.entries,
        parent: removeParent ? null : (parent ?? this.parent),
      );

  /// Finds an entry for [sid] whose permission name is [permissionName].
  ///
  /// The first matching entry in [entries] wins. Matching compares the SID by
  /// value and the permission by [Permission.obtainName], so a cumulative permission
  /// and a basic permission with the same name are treated as the same slot.
  ///
  /// ### Parameters
  /// - [sid]: the identity to match.
  /// - [permissionName]: the permission name to match.
  ///
  /// ### Returns
  /// The matching entry, or `null` when none is stored.
  AclEntry? entryFor(Sid sid, String permissionName) {
    for (final entry in entries) {
      if (entry.sid == sid && entry.permission.obtainName() == permissionName) {
        return entry;
      }
    }
    return null;
  }

  /// Whether [entries] is empty.
  bool isEmpty() => entries.isEmpty;

  /// Whether [entries] is not empty.
  bool isNotEmpty() => entries.isNotEmpty;

  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        objectIdentity,
        owner,
        entries,
        parent,
      ];
}
