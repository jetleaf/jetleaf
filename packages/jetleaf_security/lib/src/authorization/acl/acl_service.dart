import 'package:jetleaf_core/lang.dart'
    show IllegalArgumentException, IllegalStateException;

import './acl.dart';
import './acl_entry.dart';
import './acl_repository.dart';
import './object_identity.dart';
import './sid.dart';

/// {@template acl_service}
/// Application-facing operations over [AclRepository].
///
/// The service adds the rules a repository does not carry: an ACL must exist
/// before it is read or updated, entries are unique per SID and permission
/// name, and setting a parent rejects cycles. It is the collaborator the
/// permission evaluator, the admin service and caching decorators depend on.
///
/// ### Contract and invariants
/// - [readAcl] throws [IllegalStateException] when no ACL exists.
/// - [findAcl] returns `null` instead of throwing.
/// - [createAcl] throws [IllegalArgumentException] when the identity is taken.
/// - [insertEntry] rejects a duplicate SID and permission name.
/// - [updateEntry] and [deleteEntry] throw [IllegalStateException] when the
///   entry is absent.
/// - [updateParent] throws [IllegalArgumentException] when the new parent would
///   create a cycle.
///
/// ### See Also
/// - [InMemoryAclService]
/// - [CachingAclService]
/// {@endtemplate}
abstract interface class AclService {
  /// Finds an ACL without throwing.
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  ///
  /// ### Returns
  /// The ACL, or `null` when none exists.
  Acl? findAcl(ObjectIdentity objectIdentity);

  /// Reads an ACL or throws when it does not exist.
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  ///
  /// ### Returns
  /// The stored ACL.
  Acl readAcl(ObjectIdentity objectIdentity);

  /// Returns the inheritance chain for [objectIdentity], nearest first.
  ///
  /// ### Parameters
  /// - [objectIdentity]: the starting object.
  ///
  /// ### Returns
  /// A possibly empty list; no exception is raised for an unknown identity.
  List<Acl> readAclChain(ObjectIdentity objectIdentity);

  /// Finds every ACL mentioning any of [sids].
  ///
  /// ### Parameters
  /// - [sids]: identities to search for.
  ///
  /// ### Returns
  /// A de-duplicated list ordered by first occurrence.
  List<Acl> findAclsForSids(Iterable<Sid> sids);

  /// Finds the direct children of [objectIdentity].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the parent object.
  ///
  /// ### Returns
  /// ACLs whose parent is [objectIdentity].
  List<ObjectIdentity> findChildren(ObjectIdentity objectIdentity);

  /// Creates an empty ACL owned by [owner].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  /// - [owner]: the owning SID.
  ///
  /// ### Returns
  /// The stored ACL.
  Acl createAcl(ObjectIdentity objectIdentity, Sid owner);

  /// Replaces an existing ACL.
  ///
  /// ### Parameters
  /// - [acl]: the new value.
  void updateAcl(Acl acl);

  /// Deletes an ACL and detaches its children.
  ///
  /// ### Parameters
  /// - [objectIdentity]: the ACL to remove.
  void deleteAcl(ObjectIdentity objectIdentity);

  /// Sets or clears the parent of an ACL.
  ///
  /// ### Parameters
  /// - [objectIdentity]: the child ACL.
  /// - [parent]: the new parent, or `null` to clear it.
  void updateParent(ObjectIdentity objectIdentity, ObjectIdentity? parent);

  /// Adds an entry.
  ///
  /// ### Parameters
  /// - [objectIdentity]: the ACL to edit.
  /// - [entry]: the entry to add.
  ///
  /// ### Returns
  /// The updated ACL.
  Acl insertEntry(ObjectIdentity objectIdentity, AclEntry entry);

  /// Replaces the entry with the same SID and permission name.
  ///
  /// ### Parameters
  /// - [objectIdentity]: the ACL to edit.
  /// - [replacement]: the new entry; its SID and permission name select the
  ///   entry to replace.
  ///
  /// ### Returns
  /// The updated ACL.
  Acl updateEntry(ObjectIdentity objectIdentity, AclEntry replacement);

  /// Removes [entry].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the ACL to edit.
  /// - [entry]: the entry to remove, matched by value.
  ///
  /// ### Returns
  /// The updated ACL.
  Acl deleteEntry(ObjectIdentity objectIdentity, AclEntry entry);
}

/// {@template in_memory_acl_service}
/// Default [AclService] backed by an [AclRepository].
///
/// When no repository is supplied it creates an [InMemoryAclRepository], which
/// makes the service usable in tests and single-process deployments without
/// further setup. All validation described by [AclService] is implemented here
/// so any repository gets the same rules.
///
/// ### Example
/// ```dart
/// final service = InMemoryAclService();
/// final acl = service.createAcl(
///   const SimpleObjectIdentity(type: 'report', identifier: 7),
///   const PrincipalSid('alice'),
/// );
/// service.insertEntry(acl.objectIdentity, AclEntry.grant(
///   sid: const AuthoritySid('ROLE_AUDITOR'),
///   permission: const BasicPermission('read'),
/// ));
/// ```
///
/// ### See Also
/// - [AclService]
/// - [InMemoryAclRepository]
/// {@endtemplate}
final class InMemoryAclService implements AclService {
  /// Storage used by this service.
  final AclRepository repository;

  /// {@macro in_memory_acl_service}
  ///
  /// ### Parameters
  /// - [repository]: storage to use; defaults to an [InMemoryAclRepository].
  InMemoryAclService([AclRepository? repository])
      : repository = repository ?? InMemoryAclRepository();

  @override
  Acl? findAcl(ObjectIdentity objectIdentity) =>
      repository.findByObjectIdentity(objectIdentity);

  @override
  Acl readAcl(ObjectIdentity objectIdentity) {
    final acl = repository.findByObjectIdentity(objectIdentity);
    if (acl == null) {
      throw IllegalStateException('No ACL exists for $objectIdentity.');
    }
    return acl;
  }

  @override
  List<Acl> readAclChain(ObjectIdentity objectIdentity) =>
      repository.findAclChain(objectIdentity);

  @override
  List<Acl> findAclsForSids(Iterable<Sid> sids) {
    final seen = <ObjectIdentity>{};
    final result = <Acl>[];
    for (final sid in sids) {
      for (final acl in repository.findBySid(sid)) {
        if (seen.add(acl.objectIdentity)) result.add(acl);
      }
    }
    return List.unmodifiable(result);
  }

  @override
  List<ObjectIdentity> findChildren(ObjectIdentity objectIdentity) =>
      List.unmodifiable(
        repository.findChildren(objectIdentity).map((acl) => acl.objectIdentity),
      );

  @override
  Acl createAcl(ObjectIdentity objectIdentity, Sid owner) {
    if (repository.findByObjectIdentity(objectIdentity) != null) {
      throw IllegalArgumentException('An ACL already exists for $objectIdentity.');
    }
    final acl = Acl(objectIdentity: objectIdentity, owner: owner);
    repository.save(acl);
    return acl;
  }

  @override
  void updateAcl(Acl acl) => repository.update(acl);

  @override
  void deleteAcl(ObjectIdentity objectIdentity) {
    if (repository.findByObjectIdentity(objectIdentity) == null) {
      throw IllegalStateException('No ACL exists for $objectIdentity.');
    }
    repository.delete(objectIdentity);
  }

  @override
  void updateParent(ObjectIdentity objectIdentity, ObjectIdentity? parent) {
    final acl = readAcl(objectIdentity);
    if (parent != null && parent == objectIdentity) {
      throw IllegalArgumentException('An ACL cannot be its own parent.');
    }
    if (parent != null && _isAncestor(objectIdentity, parent)) {
      throw IllegalArgumentException(
        'Setting $parent as parent of $objectIdentity would create a cycle.',
      );
    }
    repository.update(acl.copyWith(parent: parent, removeParent: parent == null));
  }

  @override
  Acl insertEntry(ObjectIdentity objectIdentity, AclEntry entry) {
    final acl = readAcl(objectIdentity);
    if (acl.entryFor(entry.sid, entry.permission.obtainName()) != null) {
      throw IllegalArgumentException(
        'An entry for ${entry.sid} and ${entry.permission.obtainName()} already exists.',
      );
    }
    final updated = acl.copyWith(entries: [...acl.entries, entry]);
    repository.update(updated);
    return updated;
  }

  @override
  Acl updateEntry(ObjectIdentity objectIdentity, AclEntry replacement) {
    final acl = readAcl(objectIdentity);
    var replaced = false;
    final entries = acl.entries.map((entry) {
      if (!replaced &&
          entry.sid == replacement.sid &&
          entry.permission.obtainName() == replacement.permission.obtainName()) {
        replaced = true;
        return replacement;
      }
      return entry;
    }).toList(growable: false);
    if (!replaced) {
      throw IllegalStateException(
        'No entry for ${replacement.sid} and ${replacement.permission.obtainName()} exists.',
      );
    }
    final updated = acl.copyWith(entries: entries);
    repository.update(updated);
    return updated;
  }

  @override
  Acl deleteEntry(ObjectIdentity objectIdentity, AclEntry entry) {
    final acl = readAcl(objectIdentity);
    final entries = acl.entries.where((candidate) => candidate != entry).toList(growable: false);
    if (entries.length == acl.entries.length) {
      throw IllegalStateException('The entry $entry does not exist on $objectIdentity.');
    }
    final updated = acl.copyWith(entries: entries);
    repository.update(updated);
    return updated;
  }

  /// Whether [candidate] appears in the parent chain above [start].
  ///
  /// Walks from [start] upward with a visited set so an existing cycle cannot
  /// loop forever.
  bool _isAncestor(ObjectIdentity candidate, ObjectIdentity start) {
    final seen = <ObjectIdentity>{};
    var current = repository.findByObjectIdentity(start)?.parent;
    while (current != null && seen.add(current)) {
      if (current == candidate) return true;
      current = repository.findByObjectIdentity(current)?.parent;
    }
    return false;
  }
}
