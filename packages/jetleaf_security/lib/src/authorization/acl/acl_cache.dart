import './acl.dart';
import './acl_entry.dart';
import './acl_service.dart';
import './object_identity.dart';
import './sid.dart';

/// {@template acl_cache}
/// Caching seam for ACL lookups.
///
/// A cache stores [Acl] values by [ObjectIdentity] so repeated permission
/// checks on the same object do not hit the backing repository. The default
/// [NoOpAclCache] caches nothing; applications supply a real cache (an LRU map,
/// a distributed cache) without changing the evaluator.
///
/// ### Contract and invariants
/// - [get] returns `null` on a miss and must never throw for an unknown key.
/// - [put] replaces any value for the same identity.
/// - [evict] removes one identity; [clear] removes everything.
/// - Implementations must be safe to call concurrently, or be confined to a
///   single request scope.
///
/// ### See Also
/// - [NoOpAclCache]
/// - [CachingAclService]
/// {@endtemplate}
abstract interface class AclCache {
  /// Returns the cached ACL for [objectIdentity], or `null` on a miss.
  Acl? get(ObjectIdentity objectIdentity);

  /// Stores [acl] under its identity.
  void put(Acl acl);

  /// Removes the ACL for [objectIdentity].
  void evict(ObjectIdentity objectIdentity);

  /// Removes every cached ACL.
  void clear();
}

/// {@template no_op_acl_cache}
/// [AclCache] that stores nothing.
///
/// It is the default so ACL checks always observe the repository exactly, and
/// so a deployment only pays for caching when it deliberately installs one.
/// Every [get] misses; [put], [evict] and [clear] do nothing.
/// {@endtemplate}
final class NoOpAclCache implements AclCache {
  /// {@macro no_op_acl_cache}
  const NoOpAclCache();

  @override
  Acl? get(ObjectIdentity objectIdentity) => null;

  @override
  void put(Acl acl) {}

  @override
  void evict(ObjectIdentity objectIdentity) {}

  @override
  void clear() {}
}

/// {@template caching_acl_service}
/// [AclService] decorator that caches single-ACL reads through an [AclCache].
///
/// [findAcl] and [readAcl] check the cache first and populate it on a miss; the
/// chain and search reads are delegated because they span several identities.
/// Every mutation evicts or refreshes the affected identity so a cached ACL is
/// never stale after an edit made through this service.
///
/// ### Contract and invariants
/// - Caching must be transparent: results equal the delegate's results.
/// - Mutations made directly on the delegate bypass the cache; clear it when
///   mixing both paths.
/// - [readAclChain] is not cached; it is computed from the delegate each call.
///
/// ### Example
/// ```dart
/// final service = CachingAclService(
///   delegate: InMemoryAclService(),
///   cache: myAclCache,
/// );
/// ```
///
/// ### See Also
/// - [AclCache]
/// - [AclService]
/// {@endtemplate}
final class CachingAclService implements AclService {
  /// The service whose results are cached.
  final AclService delegate;

  /// The cache consulted before the delegate.
  final AclCache cache;

  /// {@macro caching_acl_service}
  ///
  /// ### Parameters
  /// - [delegate]: the backing service.
  /// - [cache]: the cache to use; defaults to a [NoOpAclCache], which makes
  ///   this decorator behave exactly like the delegate.
  CachingAclService({required this.delegate, this.cache = const NoOpAclCache()});

  @override
  Acl? findAcl(ObjectIdentity objectIdentity) {
    final cached = cache.get(objectIdentity);
    if (cached != null) return cached;
    final acl = delegate.findAcl(objectIdentity);
    if (acl != null) cache.put(acl);
    return acl;
  }

  @override
  Acl readAcl(ObjectIdentity objectIdentity) {
    final cached = cache.get(objectIdentity);
    if (cached != null) return cached;
    final acl = delegate.readAcl(objectIdentity);
    cache.put(acl);
    return acl;
  }

  @override
  List<Acl> readAclChain(ObjectIdentity objectIdentity) =>
      delegate.readAclChain(objectIdentity);

  @override
  List<Acl> findAclsForSids(Iterable<Sid> sids) => delegate.findAclsForSids(sids);

  @override
  List<ObjectIdentity> findChildren(ObjectIdentity objectIdentity) =>
      delegate.findChildren(objectIdentity);

  @override
  Acl createAcl(ObjectIdentity objectIdentity, Sid owner) {
    final acl = delegate.createAcl(objectIdentity, owner);
    cache.put(acl);
    return acl;
  }

  @override
  void updateAcl(Acl acl) {
    delegate.updateAcl(acl);
    cache.put(acl);
  }

  @override
  void deleteAcl(ObjectIdentity objectIdentity) {
    delegate.deleteAcl(objectIdentity);
    cache.evict(objectIdentity);
  }

  @override
  void updateParent(ObjectIdentity objectIdentity, ObjectIdentity? parent) {
    delegate.updateParent(objectIdentity, parent);
    cache.evict(objectIdentity);
  }

  @override
  Acl insertEntry(ObjectIdentity objectIdentity, AclEntry entry) {
    final acl = delegate.insertEntry(objectIdentity, entry);
    cache.put(acl);
    return acl;
  }

  @override
  Acl updateEntry(ObjectIdentity objectIdentity, AclEntry replacement) {
    final acl = delegate.updateEntry(objectIdentity, replacement);
    cache.put(acl);
    return acl;
  }

  @override
  Acl deleteEntry(ObjectIdentity objectIdentity, AclEntry entry) {
    final acl = delegate.deleteEntry(objectIdentity, entry);
    cache.put(acl);
    return acl;
  }
}
