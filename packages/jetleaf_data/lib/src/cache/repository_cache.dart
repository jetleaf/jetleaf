// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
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
  /// [Class] is JetLeaf's runtime type descriptor; this handle carries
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
/// ### Threading
/// Dart isolates run single-threaded, so no locking is performed. Do not share
/// one instance across isolates without external synchronization.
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

  /// {@template jetleaf_default_repository_cache_entries}
  /// Backing storage in least-to-most-recently-used order.
  ///
  /// [LinkedHashMap] preserves insertion order, so removing and reinserting a
  /// key on access turns the first key into the least recently used one.
  /// {@endtemplate}
  final LinkedHashMap<Object, Object?> _entries = LinkedHashMap<Object, Object?>();

  /// {@template jetleaf_default_repository_cache_constructor}
  /// Creates an in-memory cache.
  ///
  /// ### Parameters
  /// - [maxEntries]: optional LRU bound. `null` (the default) or a
  ///   non-positive value leaves the cache unbounded.
  /// {@endtemplate}
  DefaultRepositoryCache({int? maxEntries}) : _maxEntries = (maxEntries != null && maxEntries > 0) ? maxEntries : null;

  /// {@template jetleaf_default_repository_cache_get_max_entries}
  /// Returns the configured LRU bound, or `null` when unbounded.
  ///
  /// ### Returns
  /// The positive maximum, or `null`.
  /// {@endtemplate}
  int? getMaxEntries() => _maxEntries;

  @override
  Object? get(Object key) {
    if (!_entries.containsKey(key)) {
      return null;
    }

    final value = _entries.remove(key);
    _entries[key] = value;
    return value;
  }

  @override
  void put(Object key, Object? value) {
    _entries.remove(key);
    _entries[key] = value;

    final max = _maxEntries;
    if (max != null) {
      while (_entries.length > max) {
        _entries.remove(_entries.keys.first);
      }
    }
  }

  @override
  Object? evict(Object key) => _entries.remove(key);

  @override
  void evictAll() => _entries.clear();

  @override
  bool contains(Object key) => _entries.containsKey(key);

  @override
  int getSize() => _entries.length;

  @override
  List<Object> getKeys() => List<Object>.of(_entries.keys);
}
