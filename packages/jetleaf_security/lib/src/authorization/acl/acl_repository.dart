import 'package:jetleaf_core/lang.dart'
    show IllegalArgumentException, IllegalStateException;

import './acl.dart';
import './object_identity.dart';
import './sid.dart';

/// {@template acl_repository}
/// Persistence contract for [Acl] records.
///
/// The repository owns storage only: it does not evaluate permissions, enforce
/// authorization or merge inheritance. It answers lookups by object identity
/// and by SID, and it returns the parent chain so the evaluator can apply
/// inheritance in order. Replace it to back ACLs with a database, a cache or an
/// external policy store.
///
/// ### Contract and invariants
/// - An object identity addresses at most one ACL.
/// - [findByObjectIdentity] returns `null` for an unknown identity instead of
///   throwing.
/// - [findAclChain] returns the ACL for the identity followed by its ancestors,
///   nearest first, and stops if a parent cycle is detected.
/// - Mutating methods are documented per implementation; the in-memory default
///   uses Jetleaf exceptions for duplicates and missing records.
///
/// ### See Also
/// - [InMemoryAclRepository]
/// - [AclService]
/// {@endtemplate}
abstract interface class AclRepository {
  /// Finds the ACL stored for [objectIdentity].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the protected object.
  ///
  /// ### Returns
  /// The stored ACL, or `null` when none exists.
  Acl? findByObjectIdentity(ObjectIdentity objectIdentity);

  /// Finds every ACL that mentions [sid] as owner or in an entry.
  ///
  /// ### Parameters
  /// - [sid]: the identity to search for.
  ///
  /// ### Returns
  /// A possibly empty list; the in-memory default returns it in insertion
  /// order.
  List<Acl> findBySid(Sid sid);

  /// Finds the ACLs whose parent is [parent].
  ///
  /// ### Parameters
  /// - [parent]: the parent identity.
  ///
  /// ### Returns
  /// Direct children only, not the whole subtree.
  List<Acl> findChildren(ObjectIdentity parent);

  /// Returns the inheritance chain for [objectIdentity] (see the contract).
  ///
  /// ### Parameters
  /// - [objectIdentity]: the starting object.
  ///
  /// ### Returns
  /// Nearest-first ACLs; empty when the identity is unknown.
  List<Acl> findAclChain(ObjectIdentity objectIdentity);

  /// Stores a new ACL.
  ///
  /// ### Parameters
  /// - [acl]: the ACL to add.
  void save(Acl acl);

  /// Replaces an existing ACL.
  ///
  /// ### Parameters
  /// - [acl]: the new value, matched by [Acl.objectIdentity].
  void update(Acl acl);

  /// Removes the ACL for [objectIdentity].
  ///
  /// ### Parameters
  /// - [objectIdentity]: the ACL to remove; unknown identities are ignored.
  void delete(ObjectIdentity objectIdentity);
}

/// {@template in_memory_acl_repository}
/// In-memory [AclRepository] backed by a map keyed by [ObjectIdentity].
///
/// It is intended for tests, demos and single-process deployments. The map is
/// not synchronized, so populate it before sharing it across concurrent
/// requests or guard external mutation.
///
/// ### Contract and invariants
/// - Keys rely on the value equality of the supplied [ObjectIdentity].
/// - [save] throws [IllegalArgumentException] when an ACL already exists for the
///   identity.
/// - [update] throws [IllegalStateException] when no ACL exists.
/// - [delete] also detaches children, clearing their parent so they do not
///   dangle.
///
/// ### Example
/// ```dart
/// final repository = InMemoryAclRepository();
/// repository.save(acl);
/// print(repository.findByObjectIdentity(acl.objectIdentity)?.owner);
/// ```
///
/// ### See Also
/// - [AclRepository]
/// {@endtemplate}
final class InMemoryAclRepository implements AclRepository {
  final Map<ObjectIdentity, Acl> _acls = {};

  /// {@macro in_memory_acl_repository}
  InMemoryAclRepository();

  @override
  Acl? findByObjectIdentity(ObjectIdentity objectIdentity) => _acls[objectIdentity];

  @override
  List<Acl> findBySid(Sid sid) => List.unmodifiable(
        _acls.values.where(
          (acl) =>
              acl.owner == sid || acl.entries.any((entry) => entry.sid == sid),
        ),
      );

  @override
  List<Acl> findChildren(ObjectIdentity parent) => List.unmodifiable(
        _acls.values.where((acl) => acl.parent == parent),
      );

  @override
  List<Acl> findAclChain(ObjectIdentity objectIdentity) {
    final chain = <Acl>[];
    final seen = <ObjectIdentity>{};
    var current = _acls[objectIdentity];
    while (current != null && seen.add(current.objectIdentity)) {
      chain.add(current);
      final parent = current.parent;
      current = parent == null ? null : _acls[parent];
    }
    return List.unmodifiable(chain);
  }

  @override
  void save(Acl acl) {
    if (_acls.containsKey(acl.objectIdentity)) {
      throw IllegalArgumentException(
        'An ACL already exists for ${acl.objectIdentity}.',
      );
    }
    _acls[acl.objectIdentity] = acl;
  }

  @override
  void update(Acl acl) {
    if (!_acls.containsKey(acl.objectIdentity)) {
      throw IllegalStateException(
        'No ACL exists for ${acl.objectIdentity} to update.',
      );
    }
    _acls[acl.objectIdentity] = acl;
  }

  @override
  void delete(ObjectIdentity objectIdentity) {
    _acls.remove(objectIdentity);
    final orphans = _acls.values
        .where((acl) => acl.parent == objectIdentity)
        .map((acl) => acl.copyWith(removeParent: true))
        .toList(growable: false);
    for (final orphan in orphans) {
      _acls[orphan.objectIdentity] = orphan;
    }
  }
}
