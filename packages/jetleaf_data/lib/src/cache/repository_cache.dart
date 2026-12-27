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

import 'dart:collection';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_repository_cache}
/// Lowest-level key/value store used by the repository cache subsystem.
///
/// A [RepositoryCache] is one *region*: a namespace of entries owned by a
/// single repository (or entity type). The contract is deliberately tiny so
/// that an in-memory map, a distributed cache or a test double can all satisfy
/// it, while higher layers ([RepositoryCacheManager]) add key composition,
/// eviction policy and statistics on top.
///
/// Keys and values are arbitrary objects. The cache stores values by
/// reference and performs no copying or serialization; callers that need
/// isolation must hand in immutable values.
///
/// ### Contract and invariants
/// - [get] returns the stored value, or `null` when the key is absent.
/// - [contains] distinguishes an absent key from a key mapped to `null`.
/// - [put] replaces any existing value for the same key.
/// - [evict] removes a single entry and returns it; [evictAll] clears the
///   region.
/// - [getKeys] returns a snapshot of the current keys, safe to iterate while
///   evicting.
///
/// ### See Also
/// - [DefaultRepositoryCache]
/// - [RepositoryCacheManager]
/// {@endtemplate}
abstract interface class RepositoryCache {
  /// {@template jetleaf_repository_cache_class}
  /// Reflective [Class] handle for [RepositoryCache].
  ///
  /// [Class] is Jetleaf's runtime type descriptor; this handle carries
  /// [PackageNames.DATA] so the container and reflection utilities can locate
  /// the declaration without a live instance.
  /// {@endtemplate}
  static final Class<RepositoryCache> CLASS = Class<RepositoryCache>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_cache_get}
  /// Returns the value stored under [key], or `null` when absent.
  ///
  /// A `null` result is ambiguous on its own because a key may legally be
  /// mapped to `null`; use [contains] first when that distinction matters.
  ///
  /// ### Parameters
  /// - [key]: the entry key, usually a composed repository cache key.
  ///
  /// ### Returns
  /// The stored value, or `null`.
  /// {@endtemplate}
  Object? get(Object key);

  /// {@template jetleaf_repository_cache_put}
  /// Stores [value] under [key], replacing any previous entry.
  ///
  /// Bounded implementations may evict another entry to make room; the
  /// eviction is invisible to the caller.
  ///
  /// ### Parameters
  /// - [key]: the entry key.
  /// - [value]: the value to store.
  /// {@endtemplate}
  void put(Object key, Object? value);

  /// {@template jetleaf_repository_cache_evict}
  /// Removes the entry stored under [key] and returns its value.
  ///
  /// ### Parameters
  /// - [key]: the entry to remove.
  ///
  /// ### Returns
  /// The removed value, or `null` when the key was absent.
  /// {@endtemplate}
  Object? evict(Object key);

  /// {@template jetleaf_repository_cache_evict_all}
  /// Removes every entry in this region.
  ///
  /// Used when a region is invalidated wholesale, for example after a schema
  /// change or during a full flush.
  /// {@endtemplate}
  void evictAll();

  /// {@template jetleaf_repository_cache_contains}
  /// Returns `true` when [key] is present, even if its value is `null`.
  ///
  /// ### Parameters
  /// - [key]: the entry to test.
  ///
  /// ### Returns
  /// `true` when an entry exists for [key].
  /// {@endtemplate}
  bool contains(Object key);

  /// {@template jetleaf_repository_cache_get_size}
  /// Returns the number of entries currently held.
  ///
  /// For a bounded cache this never exceeds the configured maximum.
  ///
  /// ### Returns
  /// The entry count, never negative.
  /// {@endtemplate}
  int getSize();

  /// {@template jetleaf_repository_cache_get_keys}
  /// Returns a snapshot of the keys currently stored.
  ///
  /// The returned iterable is detached from the cache, so it is safe to
  /// iterate while evicting entries. Order is implementation-defined; the
  /// default implementation returns insertion order.
  ///
  /// ### Returns
  /// A list of the current keys.
  /// {@endtemplate}
  List<Object> getKeys();
}

/// {@template jetleaf_default_repository_cache}
/// In-memory [RepositoryCache] backed by a [LinkedHashMap].
///
/// With no maximum the cache grows without bound. When [maxEntries] is set it
/// behaves as a least-recently-used cache: [get] and [put] refresh an entry's
/// recency, and inserting beyond the limit evicts the least recently used
/// entry. This makes it suitable as a per-request or per-repository cache
/// where memory must stay bounded.
///
/// When [ttl] is set every entry expires a fixed duration after it was written.
/// Expiry is lazy: an expired entry is removed the next time it is accessed or
/// when [getSize] or [getKeys] sweep the region, and the removal counts as an
/// eviction. A non-positive [ttl] disables expiry.
///
/// The region also keeps its own counters (hits, misses, puts, evictions),
/// exposed through [getHits], [getMisses], [getPuts] and [getEvictions], so a
/// [RepositoryCacheManager] can report statistics per entity type instead of
/// only in aggregate.
///
/// ### Threading
/// Dart isolates run single-threaded and every method here is synchronous, so
/// no locking is performed: an operation cannot interleave with another one.
/// Do not share one instance across isolates without external
/// synchronization.
///
/// ### Example
/// ```dart
/// final cache = DefaultRepositoryCache(maxEntries: 2);
/// cache.put('a', 1);
/// cache.put('b', 2);
/// cache.get('a');      // refreshes 'a'
/// cache.put('c', 3);   // evicts 'b'
/// print(cache.contains('b')); // false
/// ```
///
/// ### See Also
/// - [RepositoryCache]
/// {@endtemplate}
final class DefaultRepositoryCache implements RepositoryCache {
  /// {@template jetleaf_default_repository_cache_class}
  /// Reflective [Class] handle for [DefaultRepositoryCache].
  ///
  /// Carries [PackageNames.DATA]; it describes the type, not a usable
  /// instance.
  /// {@endtemplate}
  static final Class<DefaultRepositoryCache> CLASS = Class<DefaultRepositoryCache>(null, PackageNames.DATA);

  /// {@template jetleaf_default_repository_cache_max_entries}
  /// Optional upper bound on entries, or `null` for an unbounded cache.
  ///
  /// A non-positive value is treated as no bound. Read through
  /// [getMaxEntries].
  /// {@endtemplate}
  final int? _maxEntries;

  /// {@template jetleaf_default_repository_cache_ttl}
  /// Optional time-to-live applied to every written entry.
  ///
  /// `null` or a non-positive duration means entries never expire. Read
  /// through [getTtl].
  /// {@endtemplate}
  final Duration? _ttl;

  /// {@template jetleaf_default_repository_cache_clock}
  /// Source of the current time used to evaluate expiry.
  ///
  /// Defaults to [DateTime.now]; tests pass a controllable clock to exercise
  /// [ttl] without waiting.
  /// {@endtemplate}
  final DateTime Function() _clock;

  /// {@template jetleaf_default_repository_cache_entries}
  /// Backing storage in least-to-most-recently-used order.
  ///
  /// [LinkedHashMap] preserves insertion order, so removing and reinserting a
  /// key on access turns the first key into the least recently used one.
  /// {@endtemplate}
  final LinkedHashMap<Object, _CacheEntry> _entries = LinkedHashMap<Object, _CacheEntry>();

  /// Running count of successful lookups.
  int _hits = 0;

  /// Running count of unsuccessful lookups.
  int _misses = 0;

  /// Running count of written entries.
  int _puts = 0;

  /// Running count of removed entries, whether by LRU pressure, expiry or an
  /// explicit eviction.
  int _evictions = 0;

  /// {@template jetleaf_default_repository_cache_constructor}
  /// Creates an in-memory cache.
  ///
  /// ### Parameters
  /// - [maxEntries]: optional LRU bound. `null` (the default) or a
  ///   non-positive value leaves the cache unbounded.
  /// - [ttl]: optional entry lifetime. `null` (the default) or a non-positive
  ///   duration disables expiry.
  /// - [clock]: current-time source for expiry checks. Defaults to
  ///   [DateTime.now]; inject a fake in tests.
  /// {@endtemplate}
  DefaultRepositoryCache({int? maxEntries, Duration? ttl, DateTime Function()? clock})
      : _maxEntries = (maxEntries != null && maxEntries > 0) ? maxEntries : null,
        _ttl = (ttl != null && ttl > Duration.zero) ? ttl : null,
        _clock = clock ?? DateTime.now;

  /// {@template jetleaf_default_repository_cache_get_max_entries}
  /// Returns the configured LRU bound, or `null` when unbounded.
  ///
  /// ### Returns
  /// The positive maximum, or `null`.
  /// {@endtemplate}
  int? getMaxEntries() => _maxEntries;

  /// {@template jetleaf_default_repository_cache_get_ttl}
  /// Returns the configured entry lifetime, or `null` when entries never
  /// expire.
  /// {@endtemplate}
  Duration? getTtl() => _ttl;

  /// {@template jetleaf_default_repository_cache_get_hits}
  /// Returns the number of lookups that found a live entry.
  /// {@endtemplate}
  int getHits() => _hits;

  /// {@template jetleaf_default_repository_cache_get_misses}
  /// Returns the number of lookups that found nothing or an expired entry.
  /// {@endtemplate}
  int getMisses() => _misses;

  /// {@template jetleaf_default_repository_cache_get_puts}
  /// Returns the number of entries written.
  /// {@endtemplate}
  int getPuts() => _puts;

  /// {@template jetleaf_default_repository_cache_get_evictions}
  /// Returns the number of entries removed by LRU pressure, expiry or an
  /// explicit eviction.
  /// {@endtemplate}
  int getEvictions() => _evictions;

  /// {@template jetleaf_default_repository_cache_reset_statistics}
  /// Resets the region counters without touching the entries.
  /// {@endtemplate}
  void resetStatistics() {
    _hits = 0;
    _misses = 0;
    _puts = 0;
    _evictions = 0;
  }

  /// Whether [entry] has expired at the current clock time.
  bool _isExpired(_CacheEntry entry) {
    final expiresAt = entry.expiresAt;
    return expiresAt != null && !_clock().isBefore(expiresAt);
  }

  /// Removes every expired entry and counts each removal as an eviction.
  void _purgeExpired() {
    if (_ttl == null) {
      return;
    }

    final now = _clock();
    final expired = <Object>[
      for (final entry in _entries.entries)
        if (entry.value.expiresAt != null && !now.isBefore(entry.value.expiresAt!)) entry.key,
    ];
    for (final key in expired) {
      _entries.remove(key);
      _evictions++;
    }
  }

  @override
  Object? get(Object key) {
    final entry = _entries[key];
    if (entry == null) {
      _misses++;
      return null;
    }

    if (_isExpired(entry)) {
      _entries.remove(key);
      _evictions++;
      _misses++;
      return null;
    }

    _entries.remove(key);
    _entries[key] = entry;
    _hits++;
    return entry.value;
  }

  @override
  void put(Object key, Object? value) {
    final existing = _entries.remove(key);
    if (existing != null && _isExpired(existing)) {
      _evictions++;
    }

    final ttl = _ttl;
    _entries[key] = _CacheEntry(value, ttl == null ? null : _clock().add(ttl));
    _puts++;

    final max = _maxEntries;
    if (max != null) {
      while (_entries.length > max) {
        _entries.remove(_entries.keys.first);
        _evictions++;
      }
    }
  }

  @override
  Object? evict(Object key) {
    final entry = _entries.remove(key);
    if (entry != null) {
      _evictions++;
    }
    return entry?.value;
  }

  @override
  void evictAll() {
    _evictions += _entries.length;
    _entries.clear();
  }

  @override
  bool contains(Object key) {
    final entry = _entries[key];
    if (entry == null) {
      _misses++;
      return false;
    }

    if (_isExpired(entry)) {
      _entries.remove(key);
      _evictions++;
      _misses++;
      return false;
    }

    return true;
  }

  @override
  int getSize() {
    _purgeExpired();
    return _entries.length;
  }

  @override
  List<Object> getKeys() {
    _purgeExpired();
    return List<Object>.of(_entries.keys);
  }
}

/// {@template jetleaf_cache_entry}
/// One value stored by [DefaultRepositoryCache], with its optional expiry.
///
/// ### See Also
/// - [DefaultRepositoryCache]
/// {@endtemplate}
final class _CacheEntry {
  /// The stored value.
  final Object? value;

  /// When the entry expires, or `null` when it never does.
  final DateTime? expiresAt;

  const _CacheEntry(this.value, this.expiresAt);
}
