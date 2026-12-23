// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta.dart';

import './repository_cache.dart';
import './transactional_cache_support.dart';

/// {@template jetleaf_cache_eviction_policy}
/// When a repository cache manager invalidates entries after a mutation.
///
/// The policy is consulted by [RepositoryCacheManager.onInsert],
/// [RepositoryCacheManager.onUpdate] and [RepositoryCacheManager.onDelete].
/// A targeted policy keeps cached reads alive across unrelated mutations,
/// while [always] trades hit rate for the simplest possible correctness
/// guarantee.
///
/// ### Values
/// - [onInsert]: evict after inserts only.
/// - [onUpdate]: evict after updates only.
/// - [onDelete]: evict after deletes only.
/// - [always]: evict after any mutation.
///
/// ### See Also
/// - [RepositoryCacheManager]
/// {@endtemplate}
enum CacheEvictionPolicy {
  /// {@template jetleaf_cache_eviction_policy_on_insert}
  /// Evict cached entries when a new entity is inserted.
  ///
  /// [RepositoryCacheManager.onInsert] consults [shouldEvictOnInsert] and
  /// invalidates the entries of the inserted identifier only when it answers
  /// `true`. An insert can change the result of cached queries (a count, or a
  /// find by a filter the new row matches), so it is treated as a mutation of
  /// the entity's region.
  ///
  /// ### See Also
  /// - [always]
  /// - [shouldEvictOnInsert]
  /// {@endtemplate}
  onInsert,

  /// {@template jetleaf_cache_eviction_policy_on_update}
  /// Evict cached entries when an existing entity is updated.
  ///
  /// [RepositoryCacheManager.onUpdate] consults [shouldEvictOnUpdate] and
  /// invalidates the entries of the updated identifier only when it answers
  /// `true`. An update can change both the values cached for the entity and
  /// the rows matched by cached queries.
  ///
  /// ### See Also
  /// - [always]
  /// - [shouldEvictOnUpdate]
  /// {@endtemplate}
  onUpdate,

  /// {@template jetleaf_cache_eviction_policy_on_delete}
  /// Evict cached entries when an entity is deleted.
  ///
  /// [RepositoryCacheManager.onDelete] consults [shouldEvictOnDelete] and
  /// invalidates the entries of the deleted identifier only when it answers
  /// `true`. A delete can leave cached reads pointing at a row that no longer
  /// exists.
  ///
  /// ### See Also
  /// - [always]
  /// - [shouldEvictOnDelete]
  /// {@endtemplate}
  onDelete,

  /// {@template jetleaf_cache_eviction_policy_always}
  /// Evict cached entries after any mutation.
  ///
  /// Answers `true` to [shouldEvictOnInsert], [shouldEvictOnUpdate] and
  /// [shouldEvictOnDelete], so every insert, update and delete invalidates
  /// entries. It trades hit rate for the simplest correctness guarantee.
  ///
  /// ### See Also
  /// - [onInsert]
  /// - [onUpdate]
  /// - [onDelete]
  /// {@endtemplate}
  always;

  /// {@template jetleaf_cache_eviction_policy_should_evict_on_insert}
  /// Returns `true` when an insert must invalidate cached entries.
  ///
  /// ### Returns
  /// `true` for [onInsert] and [always].
  /// {@endtemplate}
  bool shouldEvictOnInsert() => this == onInsert || this == always;

  /// {@template jetleaf_cache_eviction_policy_should_evict_on_update}
  /// Returns `true` when an update must invalidate cached entries.
  ///
  /// ### Returns
  /// `true` for [onUpdate] and [always].
  /// {@endtemplate}
  bool shouldEvictOnUpdate() => this == onUpdate || this == always;

  /// {@template jetleaf_cache_eviction_policy_should_evict_on_delete}
  /// Returns `true` when a delete must invalidate cached entries.
  ///
  /// ### Returns
  /// `true` for [onDelete] and [always].
  /// {@endtemplate}
  bool shouldEvictOnDelete() => this == onDelete || always == this;
}

/// {@template jetleaf_repository_cache_key}
/// Composite key addressing one cached repository read.
///
/// It combines the three dimensions that make a cached value unique: the
/// entity type (which repository region it belongs to), the entity identifier
/// and an opaque query key chosen by the caller (for example the normalized
/// method name plus arguments). Two keys are equal exactly when all three
/// components are equal.
///
/// [DefaultRepositoryCacheManager] normalizes the entity type to the region's
/// qualified name before building a key, so the same entity passed as a
/// [Type], a [Class] or an equivalent string always addresses the same
/// entries. Components are stored by reference: pass immutable values, or the
/// key's hash can change after it was inserted into a cache.
///
/// ### Example
/// ```dart
/// final key = RepositoryCacheKey(User, 42, 'findByEmail:a@b.c');
/// ```
///
/// ### See Also
/// - [RepositoryCacheManager]
/// {@endtemplate}
final class RepositoryCacheKey with EqualsAndHashCode {
  /// {@template jetleaf_repository_cache_key_class}
  /// Reflective [Class] handle for [RepositoryCacheKey].
  /// {@endtemplate}
  static final Class<RepositoryCacheKey> CLASS = Class<RepositoryCacheKey>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_cache_key_entity_type}
  /// The entity type or repository identity this entry belongs to.
  ///
  /// It selects the cache region: the manager groups entries by this value, so
  /// two keys with different entity types never collide even when the id and
  /// query key match. Usually a type token such as `User`.
  /// {@endtemplate}
  final Object _entityType;

  /// {@template jetleaf_repository_cache_key_id}
  /// The entity identifier, or another value that scopes the read.
  ///
  /// For per-entity reads it is the primary key. For queries that do not target
  /// one row it is whatever discriminator the caller chose, as long as it is
  /// stable and part of the key.
  /// {@endtemplate}
  final Object _id;

  /// {@template jetleaf_repository_cache_key_query_key}
  /// Opaque key describing the query that produced the cached value.
  ///
  /// Typically the normalized method name plus its arguments. The manager never
  /// interprets it; it only compares it for equality.
  /// {@endtemplate}
  final Object _queryKey;

  /// {@template jetleaf_repository_cache_key_constructor}
  /// Creates a composite cache key.
  ///
  /// All three components are required and stored by reference. They are
  /// compared with [EqualsAndHashCode], so each component must have stable
  /// equality for lookups to hit.
  ///
  /// ### Parameters
  /// - [entityType]: the repository/entity identity, which selects the region.
  /// - [id]: the entity identifier or another scoping value.
  /// - [queryKey]: an opaque query discriminator.
  /// {@endtemplate}
  const RepositoryCacheKey(this._entityType, this._id, this._queryKey);

  /// {@template jetleaf_repository_cache_key_get_entity_type}
  /// Returns the entity type component.
  ///
  /// ### Returns
  /// The value passed as `entityType` to the constructor.
  /// {@endtemplate}
  Object getEntityType() => _entityType;

  /// {@template jetleaf_repository_cache_key_get_id}
  /// Returns the identifier component.
  ///
  /// ### Returns
  /// The value passed as `id` to the constructor.
  /// {@endtemplate}
  Object getId() => _id;

  /// {@template jetleaf_repository_cache_key_get_query_key}
  /// Returns the query discriminator component.
  ///
  /// ### Returns
  /// The value passed as `queryKey` to the constructor.
  /// {@endtemplate}
  Object getQueryKey() => _queryKey;

  @override
  List<Object?> equalizedProperties() => [_entityType, _id, _queryKey];
}

/// {@template jetleaf_cache_statistics}
/// Immutable snapshot of a [RepositoryCacheManager]'s counters.
///
/// Statistics are a point-in-time value: the manager hands out a new snapshot
/// on every [RepositoryCacheManager.getStatistics] call, so a stored snapshot
/// never changes underneath the caller. Derived values such as
/// [getHitRate] are computed from the counters.
///
/// ### See Also
/// - [RepositoryCacheManager]
/// {@endtemplate}
@internal
final class CacheStatistics with EqualsAndHashCode {
  /// {@template jetleaf_cache_statistics_class}
  /// Reflective [Class] handle for [CacheStatistics].
  /// {@endtemplate}
  static final Class<CacheStatistics> CLASS = Class<CacheStatistics>(null, PackageNames.DATA);

  /// {@template jetleaf_cache_statistics_hits_field}
  /// Number of lookups that found a value.
  ///
  /// Incremented by [RepositoryCacheManager.get] on a hit and returned by
  /// [getHits]. It participates in [getHitRate].
  /// {@endtemplate}
  final int _hits;

  /// {@template jetleaf_cache_statistics_misses_field}
  /// Number of lookups that found nothing.
  ///
  /// Incremented by [RepositoryCacheManager.get] on a miss and returned by
  /// [getMisses]. Together with [_hits] it forms [getRequests].
  /// {@endtemplate}
  final int _misses;

  /// {@template jetleaf_cache_statistics_puts_field}
  /// Number of entries written.
  ///
  /// Incremented by [RepositoryCacheManager.put] and returned by [getPuts].
  /// {@endtemplate}
  final int _puts;

  /// {@template jetleaf_cache_statistics_evictions_field}
  /// Number of entries removed by eviction.
  ///
  /// Incremented by the manager's eviction paths and returned by
  /// [getEvictions].
  /// {@endtemplate}
  final int _evictions;

  /// {@template jetleaf_cache_statistics_constructor}
  /// Creates a statistics snapshot.
  ///
  /// Every counter defaults to zero, so `const CacheStatistics()` is an empty
  /// snapshot. The values are copied into private fields; the snapshot does not
  /// change when the manager's counters move on.
  ///
  /// ### Parameters
  /// - [hits]: cache lookups that found a value.
  /// - [misses]: cache lookups that found nothing.
  /// - [puts]: entries written.
  /// - [evictions]: entries removed by eviction.
  /// {@endtemplate}
  const CacheStatistics({
    int hits = 0,
    int misses = 0,
    int puts = 0,
    int evictions = 0,
  })  : _hits = hits,
        _misses = misses,
        _puts = puts,
        _evictions = evictions;

  /// {@template jetleaf_cache_statistics_get_hits}
  /// Returns the number of successful lookups.
  ///
  /// ### Returns
  /// The hits counter captured at snapshot time.
  /// {@endtemplate}
  int getHits() => _hits;

  /// {@template jetleaf_cache_statistics_get_misses}
  /// Returns the number of unsuccessful lookups.
  ///
  /// ### Returns
  /// The misses counter captured at snapshot time.
  /// {@endtemplate}
  int getMisses() => _misses;

  /// {@template jetleaf_cache_statistics_get_puts}
  /// Returns the number of entries written.
  ///
  /// ### Returns
  /// The puts counter captured at snapshot time.
  /// {@endtemplate}
  int getPuts() => _puts;

  /// {@template jetleaf_cache_statistics_get_evictions}
  /// Returns the number of entries evicted.
  ///
  /// ### Returns
  /// The evictions counter captured at snapshot time.
  /// {@endtemplate}
  int getEvictions() => _evictions;

  /// {@template jetleaf_cache_statistics_get_requests}
  /// Returns the total number of lookups (`hits + misses`).
  ///
  /// It is the denominator of [getHitRate], computed rather than stored so it
  /// always agrees with [getHits] and [getMisses].
  ///
  /// ### Returns
  /// The sum of hits and misses.
  /// {@endtemplate}
  int getRequests() => _hits + _misses;

  /// {@template jetleaf_cache_statistics_get_hit_rate}
  /// Returns the hit ratio, between `0.0` and `1.0`.
  ///
  /// ### Returns
  /// `hits / requests`, or `0.0` when no lookup has happened yet.
  /// {@endtemplate}
  double getHitRate() {
    final requests = getRequests();
    return requests == 0 ? 0.0 : _hits / requests;
  }

  @override
  List<Object?> equalizedProperties() => [_hits, _misses, _puts, _evictions];
}

/// {@template jetleaf_repository_cache_manager}
/// Manages one [RepositoryCache] region per repository plus hit/miss
/// statistics and mutation-driven eviction.
///
/// It is the layer repositories talk to. Instead of dealing with raw cache
/// regions, a repository looks values up by entity type, identifier and query
/// key; the manager composes a [RepositoryCacheKey], picks the matching
/// region and records whether the lookup hit or missed. After a write the
/// repository reports the mutation ([onInsert], [onUpdate], [onDelete]) and
/// the manager invalidates entries according to its [CacheEvictionPolicy].
///
/// Entity types are normalized to a region name before they become part of a
/// key. A [Class] contributes its qualified name, a [Type] is resolved through
/// the runtime when possible, and anything else uses `toString()`. Passing the
/// same entity as a type token or a string therefore cannot create two regions
/// or two keys for one entity.
///
/// Implementations backed by [DefaultRepositoryCacheManager] are also
/// transaction aware: reads and invalidations made inside a Jetleaf 
/// transaction stay buffered until the transaction commits, and are discarded
/// on rollback.
///
/// ### Contract and invariants
/// - Every entity type gets exactly one region, created lazily by
///   [getRegion].
/// - [get] increments the hit or miss counter exactly once per call.
/// - [evict], [evictEntity], [evictRegion] and [evictAll] increment the
///   eviction counter by the number of entries actually removed.
/// - Statistics are cumulative until [resetStatistics].
///
/// ### See Also
/// - [DefaultRepositoryCacheManager]
/// - [RepositoryCache]
/// - [CacheEvictionPolicy]
/// {@endtemplate}
abstract interface class RepositoryCacheManager {
  /// {@template jetleaf_repository_cache_manager_class}
  /// Reflective [Class] handle for [RepositoryCacheManager].
  /// {@endtemplate}
  static final Class<RepositoryCacheManager> CLASS = Class<RepositoryCacheManager>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_cache_manager_get_region}
  /// Returns the cache region for [entityType], creating it when absent.
  ///
  /// ### Parameters
  /// - [entityType]: the repository or entity identity that owns the region.
  ///
  /// ### Returns
  /// The region, never `null`.
  /// {@endtemplate}
  RepositoryCache getRegion(Object entityType);

  /// {@template jetleaf_repository_cache_manager_get}
  /// Looks up a cached value and records a hit or a miss.
  ///
  /// ### Parameters
  /// - [entityType]: the owning repository/entity identity.
  /// - [id]: the entity identifier.
  /// - [queryKey]: the query discriminator.
  ///
  /// ### Returns
  /// The cached value, or `null` on a miss.
  /// {@endtemplate}
  Object? get(Object entityType, Object id, Object queryKey);

  /// {@template jetleaf_repository_cache_manager_put}
  /// Stores [value] under the composed key and records the write.
  ///
  /// The key is built from [entityType], [id] and [queryKey], exactly like
  /// [get], and the region is created if needed. The puts counter is
  /// incremented once per call.
  ///
  /// ### Parameters
  /// - [entityType]: the owning repository/entity identity.
  /// - [id]: the entity identifier.
  /// - [queryKey]: the query discriminator.
  /// - [value]: the value to cache.
  /// {@endtemplate}
  void put(Object entityType, Object id, Object queryKey, Object value);

  /// {@template jetleaf_repository_cache_manager_contains}
  /// Returns `true` when an entry exists for the composed key.
  ///
  /// Unlike [get] it does not change the statistics.
  /// {@endtemplate}
  bool contains(Object entityType, Object id, Object queryKey);

  /// {@template jetleaf_repository_cache_manager_evict}
  /// Removes one entry and returns its value.
  ///
  /// ### Returns
  /// The removed value, or `null` when absent.
  /// {@endtemplate}
  Object? evict(Object entityType, Object id, Object queryKey);

  /// {@template jetleaf_repository_cache_manager_evict_entity}
  /// Removes every entry of [entityType] whose identifier equals [id].
  ///
  /// This is the invalidation used after a write to one entity: all queries
  /// cached for that identifier become stale together.
  /// {@endtemplate}
  void evictEntity(Object entityType, Object id);

  /// {@template jetleaf_repository_cache_manager_evict_region}
  /// Discards the whole region for [entityType].
  ///
  /// Subsequent lookups recreate an empty region.
  /// {@endtemplate}
  void evictRegion(Object entityType);

  /// {@template jetleaf_repository_cache_manager_evict_all}
  /// Discards every region and entry.
  ///
  /// Used for a full flush, for example between requests or in tests. The
  /// eviction counter grows by the number of entries removed, and later lookups
  /// recreate regions on demand.
  /// {@endtemplate}
  void evictAll();

  /// {@template jetleaf_repository_cache_manager_get_statistics}
  /// Returns a snapshot of the current counters.
  ///
  /// The snapshot is immutable and detached: later cache activity does not
  /// change it. Use [resetStatistics] to start counting again.
  ///
  /// ### Returns
  /// A [CacheStatistics] with the hits, misses, puts and evictions so far.
  /// {@endtemplate}
  CacheStatistics getStatistics();

  /// {@template jetleaf_repository_cache_manager_reset_statistics}
  /// Resets all counters to zero without touching cached entries.
  ///
  /// Cached values stay available; only the counters returned by
  /// [getStatistics] restart.
  /// {@endtemplate}
  void resetStatistics();

  /// {@template jetleaf_repository_cache_manager_get_eviction_policy}
  /// Returns the policy applied to mutation notifications.
  ///
  /// It decides whether [onInsert], [onUpdate] and [onDelete] actually evict.
  ///
  /// ### Returns
  /// The configured [CacheEvictionPolicy].
  /// {@endtemplate}
  CacheEvictionPolicy getEvictionPolicy();

  /// {@template jetleaf_repository_cache_manager_on_insert}
  /// Invalidates entries for a newly inserted entity when the policy says so.
  ///
  /// The repository calls it after a successful insert. Entries are removed
  /// only when [getEvictionPolicy] answers `true` for an insert; otherwise the
  /// call is a no-op.
  ///
  /// ### Parameters
  /// - [entityType]: the entity type.
  /// - [id]: the identifier of the inserted entity.
  /// {@endtemplate}
  void onInsert(Object entityType, Object id);

  /// {@template jetleaf_repository_cache_manager_on_update}
  /// Invalidates entries for an updated entity when the policy says so.
  ///
  /// The repository calls it after a successful update. Entries are removed
  /// only when [getEvictionPolicy] answers `true` for an update.
  ///
  /// ### Parameters
  /// - [entityType]: the entity type.
  /// - [id]: the identifier of the updated entity.
  /// {@endtemplate}
  void onUpdate(Object entityType, Object id);

  /// {@template jetleaf_repository_cache_manager_on_delete}
  /// Invalidates entries for a deleted entity when the policy says so.
  ///
  /// The repository calls it after a successful delete. Entries are removed
  /// only when [getEvictionPolicy] answers `true` for a delete.
  ///
  /// ### Parameters
  /// - [entityType]: the entity type.
  /// - [id]: the identifier of the deleted entity.
  /// {@endtemplate}
  void onDelete(Object entityType, Object id);
}

/// {@template jetleaf_default_repository_cache_manager}
/// Default [RepositoryCacheManager] backed by [DefaultRepositoryCache]
/// regions.
///
/// Each region is an independent LRU cache (when [maxEntriesPerRegion] is
/// set) and can carry its own TTL, so a hot repository cannot evict entries
/// belonging to a cold one. Statistics and eviction policy live on the manager,
/// shared by all regions, and [getRegionStatistics] exposes the counters of
/// one region.
///
/// When [transactionAware] is `true` (the default), operations made inside a
/// Jetleaf transaction are buffered per [TransactionContext] and replayed only
/// after commit. A read-your-writes lookup inside the transaction sees the
/// buffered value, while a lookup invalidated by an uncommitted write is a miss
/// even though the shared region still holds the old entry. Rollback discards
/// the buffer, leaving the shared cache untouched.
///
/// ### Example
/// ```dart
/// final manager = DefaultRepositoryCacheManager(
///   evictionPolicy: CacheEvictionPolicy.onUpdate,
///   maxEntriesPerRegion: 500,
/// );
///
/// manager.put(User, 1, 'findById', user);
/// manager.get(User, 1, 'findById'); // hit
/// manager.onUpdate(User, 1);        // evicts User#1 entries
/// manager.get(User, 1, 'findById'); // miss
/// ```
///
/// ### See Also
/// - [RepositoryCacheManager]
/// - [DefaultRepositoryCache]
/// {@endtemplate}
final class DefaultRepositoryCacheManager implements RepositoryCacheManager {
  /// {@template jetleaf_default_repository_cache_manager_class}
  /// Reflective [Class] handle for [DefaultRepositoryCacheManager].
  /// {@endtemplate}
  static final Class<DefaultRepositoryCacheManager> CLASS = Class<DefaultRepositoryCacheManager>(null, PackageNames.DATA);

  /// {@template jetleaf_default_repository_cache_manager_regions_field}
  /// One cache region per entity type, keyed by the normalized region name.
  ///
  /// Regions are created lazily by [getRegion] and dropped by [evictRegion]
  /// and [evictAll]. Each region is an independent [DefaultRepositoryCache],
  /// so eviction in one repository cannot remove another's entries.
  /// {@endtemplate}
  final Map<String, RepositoryCache> _regions = <String, RepositoryCache>{};

  /// {@template jetleaf_default_repository_cache_manager_eviction_policy_field}
  /// Policy consulted by [onInsert], [onUpdate] and [onDelete].
  ///
  /// Returned by [getEvictionPolicy] and fixed at construction.
  /// {@endtemplate}
  final CacheEvictionPolicy _evictionPolicy;

  /// {@template jetleaf_default_repository_cache_manager_max_entries_per_region_field}
  /// Optional LRU bound handed to every region created by [getRegion].
  ///
  /// `null` leaves regions unbounded.
  /// {@endtemplate}
  final int? _maxEntriesPerRegion;

  /// {@template jetleaf_default_repository_cache_manager_ttl_per_region_field}
  /// Optional entry lifetime handed to every region created by [getRegion].
  ///
  /// `null` disables expiry.
  /// {@endtemplate}
  final Duration? _ttlPerRegion;

  /// {@template jetleaf_default_repository_cache_manager_clock_field}
  /// Current-time source shared by every region.
  ///
  /// Defaults to [DateTime.now]; tests inject a fake clock to exercise TTL.
  /// {@endtemplate}
  final DateTime Function() _clock;

  /// {@template jetleaf_default_repository_cache_manager_transaction_support_field}
  /// Buffers operations while a transaction is active.
  ///
  /// It is disabled when the manager is constructed with
  /// `transactionAware: false`, in which case every operation applies
  /// immediately.
  /// {@endtemplate}
  final TransactionalCacheSupport _transactionSupport;

  /// {@template jetleaf_default_repository_cache_manager_hits_field}
  /// Running count of [get] calls that found a value.
  ///
  /// Exposed through [getStatistics] and reset by [resetStatistics].
  /// {@endtemplate}
  int _hits = 0;

  /// {@template jetleaf_default_repository_cache_manager_misses_field}
  /// Running count of [get] calls that found nothing.
  ///
  /// Exposed through [getStatistics] and reset by [resetStatistics].
  /// {@endtemplate}
  int _misses = 0;

  /// {@template jetleaf_default_repository_cache_manager_puts_field}
  /// Running count of entries written by [put].
  ///
  /// Exposed through [getStatistics] and reset by [resetStatistics].
  /// {@endtemplate}
  int _puts = 0;

  /// {@template jetleaf_default_repository_cache_manager_evictions_field}
  /// Running count of entries removed by the eviction paths.
  ///
  /// Exposed through [getStatistics] and reset by [resetStatistics].
  /// {@endtemplate}
  int _evictions = 0;

  /// {@template jetleaf_default_repository_cache_manager_constructor}
  /// Creates the manager.
  ///
  /// ### Parameters
  /// - [evictionPolicy]: when mutations invalidate entries. Defaults to
  ///   [CacheEvictionPolicy.onUpdate], the safest common choice.
  /// - [maxEntriesPerRegion]: optional LRU bound applied to each region.
  ///   `null` (the default) leaves regions unbounded.
  /// - [ttlPerRegion]: optional entry lifetime applied to each region.
  ///   `null` (the default) disables expiry.
  /// - [transactionAware]: whether operations are buffered until the active
  ///   transaction commits. Defaults to `true`.
  /// - [clock]: current-time source for TTL. Defaults to [DateTime.now].
  /// {@endtemplate}
  DefaultRepositoryCacheManager({
    CacheEvictionPolicy evictionPolicy = CacheEvictionPolicy.onUpdate,
    int? maxEntriesPerRegion,
    Duration? ttlPerRegion,
    bool transactionAware = true,
    DateTime Function()? clock,
  })  : _evictionPolicy = evictionPolicy,
        _maxEntriesPerRegion = maxEntriesPerRegion,
        _ttlPerRegion = ttlPerRegion,
        _clock = clock ?? DateTime.now,
        _transactionSupport = TransactionalCacheSupport(
          name: 'DefaultRepositoryCacheManager',
          enabled: transactionAware,
        );

  /// {@template jetleaf_default_repository_cache_manager_region_name}
  /// Returns the region key for [entityType].
  ///
  /// A [Class] contributes its qualified name, a [Type] is resolved through
  /// the runtime when the registry knows it (falling back to
  /// `entityType.toString()`), and any other object uses `toString()`.
  ///
  /// ### Parameters
  /// - [entityType]: the entity/repository identity.
  ///
  /// ### Returns
  /// The canonical region name.
  ///
  /// ### Notes
  /// Two distinct objects with the same string form share one region. That is
  /// intentional for type tokens such as `User`, and it is why callers should
  /// pass stable identities.
  /// {@endtemplate}
  String _regionName(Object entityType) {
    if (entityType is Class) return entityType.getQualifiedName();
    if (entityType is Type) {
      try {
        return Class.forType<dynamic>(entityType).getQualifiedName();
      } on Object {
        return entityType.toString();
      }
    }
    return entityType.toString();
  }

  /// {@template jetleaf_default_repository_cache_manager_get_region_name}
  /// Returns the canonical region name for [entityType].
  ///
  /// Exposed so callers can build a matching [RepositoryCacheKey] or inspect
  /// [getRegionNames] without guessing how a type token is normalized.
  /// {@endtemplate}
  String getRegionName(Object entityType) => _regionName(entityType);

  @override
  RepositoryCache getRegion(Object entityType) => _regions.putIfAbsent(
        _regionName(entityType),
        () => DefaultRepositoryCache(
          maxEntries: _maxEntriesPerRegion,
          ttl: _ttlPerRegion,
          clock: _clock,
        ),
      );

  /// {@template jetleaf_default_repository_cache_manager_get_region_names}
  /// Returns the names of all regions created so far.
  ///
  /// A [Class] or [Type] region is named by its qualified name when the
  /// runtime can resolve it, so same-named types from different libraries do
  /// not share a region.
  /// {@endtemplate}
  List<String> getRegionNames() => _regions.keys.toList(growable: false);

  /// {@template jetleaf_default_repository_cache_manager_get_region_statistics}
  /// Returns the counters of the region for [entityType].
  ///
  /// Regions created by this manager are [DefaultRepositoryCache] instances and
  /// report their own hits, misses, puts and evictions. A custom region
  /// implementation that does not expose counters yields an empty snapshot.
  ///
  /// ### Returns
  /// A detached [CacheStatistics] snapshot.
  /// {@endtemplate}
  CacheStatistics getRegionStatistics(Object entityType) {
    final region = _regions[_regionName(entityType)];
    if (region is DefaultRepositoryCache) {
      return CacheStatistics(
        hits: region.getHits(),
        misses: region.getMisses(),
        puts: region.getPuts(),
        evictions: region.getEvictions(),
      );
    }
    return const CacheStatistics();
  }

  /// Composes the key for one read, normalizing the entity type.
  RepositoryCacheKey _key(Object entityType, Object id, Object queryKey) =>
      RepositoryCacheKey(_regionName(entityType), id, queryKey);

  @override
  Object? get(Object entityType, Object id, Object queryKey) {
    final key = _key(entityType, id, queryKey);
    final state = _transactionSupport.currentState;
    if (state != null) {
      final pending = state.resolve(key);
      if (pending.isHit()) {
        _hits++;
        return pending.getValue();
      }
      if (pending.isMiss()) {
        _misses++;
        return null;
      }
    }

    final region = getRegion(entityType);
    if (region.contains(key)) {
      _hits++;
      return region.get(key);
    }

    _misses++;
    return null;
  }

  @override
  void put(Object entityType, Object id, Object queryKey, Object value) {
    final key = _key(entityType, id, queryKey);
    final state = _transactionSupport.currentState;
    if (state != null) {
      state.put(key, value, () {
        getRegion(entityType).put(key, value);
        _puts++;
      });
      return;
    }

    if (_transactionSupport.shouldBypassPublishing()) {
      return;
    }

    getRegion(entityType).put(key, value);
    _puts++;
  }

  @override
  bool contains(Object entityType, Object id, Object queryKey) {
    final key = _key(entityType, id, queryKey);
    final state = _transactionSupport.currentState;
    if (state != null) {
      final pending = state.resolve(key);
      if (pending.isDecided()) {
        return pending.isHit();
      }
    }
    return getRegion(entityType).contains(key);
  }

  @override
  Object? evict(Object entityType, Object id, Object queryKey) {
    final key = _key(entityType, id, queryKey);
    final regionName = _regionName(entityType);
    final state = _transactionSupport.currentState;
    if (state != null) {
      final pending = state.resolve(key);
      Object? previous;
      if (pending.isHit()) {
        previous = pending.getValue();
      } else if (!pending.isMiss()) {
        final region = _regions[regionName];
        previous = (region != null && region.contains(key)) ? region.get(key) : null;
      }

      state.evict((candidate) => candidate == key, () {
        final region = _regions[regionName];
        if (region != null && region.contains(key)) {
          region.evict(key);
          _evictions++;
        }
      });
      return previous;
    }

    final region = getRegion(entityType);
    final existed = region.contains(key);
    final value = region.evict(key);
    if (existed) {
      _evictions++;
    }
    return value;
  }

  /// Removes every entry of [regionName] accepted by [predicate].
  void _evictMatching(String regionName, bool Function(RepositoryCacheKey key) predicate) {
    final region = _regions[regionName];
    if (region == null) {
      return;
    }

    for (final key in region.getKeys()) {
      if (key is RepositoryCacheKey && predicate(key)) {
        region.evict(key);
        _evictions++;
      }
    }
  }

  @override
  void evictEntity(Object entityType, Object id) {
    final regionName = _regionName(entityType);
    bool matches(RepositoryCacheKey key) =>
        key.getEntityType() == regionName && key.getId() == id;

    final state = _transactionSupport.currentState;
    if (state != null) {
      state.evict(
        (candidate) => candidate is RepositoryCacheKey && matches(candidate),
        () => _evictMatching(regionName, matches),
      );
      return;
    }

    _evictMatching(regionName, matches);
  }

  @override
  void evictRegion(Object entityType) {
    final regionName = _regionName(entityType);
    final state = _transactionSupport.currentState;
    if (state != null) {
      state.evict(
        (candidate) => candidate is RepositoryCacheKey && candidate.getEntityType() == regionName,
        () => _evictRegionNow(regionName),
      );
      return;
    }

    _evictRegionNow(regionName);
  }

  /// Drops one region and counts its entries as evicted.
  void _evictRegionNow(String regionName) {
    final region = _regions.remove(regionName);
    if (region != null) {
      _evictions += region.getSize();
    }
  }

  @override
  void evictAll() {
    final state = _transactionSupport.currentState;
    if (state != null) {
      state.evict((_) => true, _evictAllNow);
      return;
    }

    _evictAllNow();
  }

  /// Drops every region and counts their entries as evicted.
  void _evictAllNow() {
    for (final region in _regions.values) {
      _evictions += region.getSize();
      region.evictAll();
    }
    _regions.clear();
  }

  @override
  CacheStatistics getStatistics() => CacheStatistics(
        hits: _hits,
        misses: _misses,
        puts: _puts,
        evictions: _evictions,
      );

  @override
  void resetStatistics() {
    _hits = 0;
    _misses = 0;
    _puts = 0;
    _evictions = 0;
  }

  @override
  CacheEvictionPolicy getEvictionPolicy() => _evictionPolicy;

  @override
  void onInsert(Object entityType, Object id) {
    if (_evictionPolicy.shouldEvictOnInsert()) {
      evictEntity(entityType, id);
    }
  }

  @override
  void onUpdate(Object entityType, Object id) {
    if (_evictionPolicy.shouldEvictOnUpdate()) {
      evictEntity(entityType, id);
    }
  }

  @override
  void onDelete(Object entityType, Object id) {
    if (_evictionPolicy.shouldEvictOnDelete()) {
      evictEntity(entityType, id);
    }
  }
}
