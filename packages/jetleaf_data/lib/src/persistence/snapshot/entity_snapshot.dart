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

import '../../mapping/entity_metadata.dart';

/// {@template jetleaf_entity_snapshot}
/// Immutable capture of an entity's mapped values, used for dirty checking.
///
/// It records every column value, the element identities of iterable
/// relationship fields and the entries of `Map` relationship fields. Comparing
/// the live entity against the snapshot decides whether a flush should update
/// it and which collection deltas it should write.
///
/// ### Contract and invariants
/// - Column values are compared with `!=`, which also covers embedded values
///   because embedded columns are expanded into dotted property paths.
/// - Iterable collection elements are compared by identity.
/// - `Map` entries compare keys with `!=` and values with `!=`; a value that is
///   mutated in place through a shared reference is therefore not detected.
/// - The captured maps are private, but [refreshCollection] and
///   [refreshMapCollection] deliberately mutate an entry after a change is
///   processed.
///
/// ### See Also
/// - `AbstractPersistenceContext`
/// {@endtemplate}
final class EntitySnapshot with EqualsAndHashCode {
  /// {@template jetleaf_entity_snapshot_class}
  /// Reflective [Class] descriptor for [EntitySnapshot].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<EntitySnapshot> CLASS = Class<EntitySnapshot>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_snapshot_values}
  /// Captured column values keyed by property name.
  ///
  /// Read by [isDirty] to compare each mapped column against the live entity.
  /// Embedded columns appear under their dotted path, so a change to any leaf
  /// field of an embedded object is detected.
  /// {@endtemplate}
  final Map<String, Object?> _values;

  /// {@template jetleaf_entity_snapshot_collections}
  /// Captured iterable collection elements keyed by relationship property name.
  ///
  /// Read by [getCollectionElements] and [isDirty], and updated by
  /// [refreshCollection]. Only `List`, `Set` and other iterable relationship
  /// values are stored here; `Map` values live in [_mapCollections].
  /// {@endtemplate}
  final Map<String, List<Object>> _collections;

  /// {@template jetleaf_entity_snapshot_map_collections}
  /// Captured `Map` relationship entries keyed by relationship property name.
  ///
  /// Each entry keeps the key and the value reference observed at capture time.
  /// Read by [getMapCollectionEntries] and [isDirty], and updated by
  /// [refreshMapCollection].
  /// {@endtemplate}
  final Map<String, List<MapEntry<Object?, Object?>>> _mapCollections;

  /// {@template jetleaf_entity_snapshot_constructor}
  /// Creates a snapshot from already captured maps.
  ///
  /// ### Parameters
  /// - [_values]: captured column values keyed by property name.
  /// - [_collections]: captured iterable elements keyed by relationship
  ///   property name.
  /// - [_mapCollections]: captured map entries keyed by relationship property
  ///   name.
  ///
  /// Private so the only way to build a snapshot is [EntitySnapshot.capture],
  /// which reads the maps from entity metadata.
  /// {@endtemplate}
  const EntitySnapshot._(this._values, this._collections, this._mapCollections);

  /// {@template jetleaf_entity_snapshot_capture}
  /// Captures the current state of [entity].
  ///
  /// Reads every mapped column value and, for each relationship, the current
  /// collection contents: non-null element identities in iteration order for an
  /// iterable, or key/value entry pairs for a `Map`.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the instance to capture.
  ///
  /// ### Returns
  /// A snapshot that later dirty checks compare against.
  ///
  /// ### Behavior
  /// The snapshot copies the container structure, not the elements. Later
  /// in-place `add`, `remove`, `clear`, reorder or map `put` operations on the
  /// live collection are therefore visible as differences.
  /// {@endtemplate}
  factory EntitySnapshot.capture(EntityMetadata<dynamic> metadata, Object entity) {
    final values = <String, Object?>{};
    for (final column in metadata.getColumns()) {
      values[column.getProperty()] = metadata.readAttribute(entity, column.getProperty());
    }

    final collections = <String, List<Object>>{};
    final mapCollections = <String, List<MapEntry<Object?, Object?>>>{};
    for (final relationship in metadata.getRelationships()) {
      final value = metadata.readAttribute(entity, relationship.getProperty());
      if (value is Map) {
        mapCollections[relationship.getProperty()] = [
          for (final entry in value.entries) MapEntry<Object?, Object?>(entry.key, entry.value),
        ];
        continue;
      }
      if (value is! Iterable) continue;
      collections[relationship.getProperty()] = [
        for (final element in value)
          if (element != null) element as Object,
      ];
    }

    return EntitySnapshot._(values, collections, mapCollections);
  }

  /// {@template jetleaf_entity_snapshot_get_collection_elements}
  /// Returns the element identities captured for the collection [property].
  ///
  /// Used by the persistence context to diff a live iterable to-many collection
  /// against the snapshot.
  ///
  /// ### Parameters
  /// - [property]: relationship property name.
  ///
  /// ### Returns
  /// The elements present when the snapshot was taken, or `null` when
  /// [property] is not a tracked iterable collection. A `Map` field returns
  /// `null`; use [getMapCollectionEntries] for it.
  /// {@endtemplate}
  List<Object>? getCollectionElements(String property) => _collections[property];

  /// {@template jetleaf_entity_snapshot_get_map_collection_entries}
  /// Returns the entries captured for the `Map` collection [property].
  ///
  /// Used by the persistence context to diff a live map against the snapshot
  /// and to tell additions, removals and value updates apart.
  ///
  /// ### Parameters
  /// - [property]: relationship property name.
  ///
  /// ### Returns
  /// The key/value entries present when the snapshot was taken, or `null` when
  /// [property] is not a tracked map collection.
  /// {@endtemplate}
  List<MapEntry<Object?, Object?>>? getMapCollectionEntries(String property) =>
      _mapCollections[property];

  /// {@template jetleaf_entity_snapshot_refresh_collection}
  /// Replaces the captured elements of the collection [property].
  ///
  /// Used after the persistence context has processed a collection change, so
  /// the same change is not registered twice while the rest of the snapshot
  /// (and therefore ordinary dirty checking) stays intact.
  ///
  /// ### Parameters
  /// - [property]: relationship property name.
  /// - [elements]: the new element identities; copied into a fresh list.
  ///
  /// ### Behavior
  /// Adds the entry when [property] was not captured before.
  /// {@endtemplate}
  void refreshCollection(String property, Iterable<Object> elements) {
    _mapCollections.remove(property);
    _collections[property] = List<Object>.of(elements);
  }

  /// {@template jetleaf_entity_snapshot_refresh_map_collection}
  /// Replaces the captured entries of the `Map` collection [property].
  ///
  /// The map counterpart of [refreshCollection]: after a map delta is
  /// processed, the captured entries are replaced so the next flush sees no
  /// change. Keys and values are copied into fresh entries; the values are still
  /// references.
  ///
  /// ### Parameters
  /// - [property]: relationship property name.
  /// - [entries]: the new key/value entries.
  /// {@endtemplate}
  void refreshMapCollection(String property, Iterable<MapEntry<Object?, Object?>> entries) {
    _collections.remove(property);
    _mapCollections[property] = [
      for (final entry in entries) MapEntry<Object?, Object?>(entry.key, entry.value),
    ];
  }

  /// {@template jetleaf_entity_snapshot_is_dirty}
  /// Returns `true` when [entity] no longer matches this snapshot.
  ///
  /// Compares every mapped column with `!=`, every iterable collection by
  /// contents (order-sensitive for `List`, order-insensitive for `Set`) and
  /// every map collection by key and value.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the live instance to compare.
  ///
  /// ### Returns
  /// `true` on the first difference, `false` when everything matches.
  ///
  /// ### Notes
  /// A relationship that is no longer iterable or map-like is reported dirty
  /// only when it was captured before, so nulling a collection is detected.
  /// {@endtemplate}
  bool isDirty(EntityMetadata<dynamic> metadata, Object entity) {
    for (final column in metadata.getColumns()) {
      final current = metadata.readAttribute(entity, column.getProperty());
      if (current != _values[column.getProperty()]) return true;
    }

    for (final relationship in metadata.getRelationships()) {
      final property = relationship.getProperty();
      final value = metadata.readAttribute(entity, property);

      if (value is Map) {
        if (_collections.containsKey(property)) return true;
        final before = _mapCollections[property];
        if (before == null || before.length != value.length) return true;
        for (final entry in value.entries) {
          final match = _entryForKey(before, entry.key);
          if (match == null) return true;
          if (entry.value != match.value) return true;
        }
        continue;
      }

      if (value is! Iterable) {
        if (_collections.containsKey(property) || _mapCollections.containsKey(property)) return true;
        continue;
      }

      if (_mapCollections.containsKey(property)) return true;
      final before = _collections[property];
      final after = [
        for (final element in value)
          if (element != null) element as Object,
      ];

      if (before == null || before.length != after.length) return true;
      if (value is Set) {
        final remaining = List<Object>.of(before);
        for (final element in after) {
          final index = remaining.indexWhere((candidate) => identical(candidate, element));
          if (index < 0) return true;
          remaining.removeAt(index);
        }
        continue;
      }

      for (var i = 0; i < before.length; i++) {
        if (!identical(before[i], after[i])) return true;
      }
    }

    return false;
  }

  /// {@template jetleaf_entity_snapshot_entry_for_key}
  /// Finds the captured entry whose key equals [key].
  ///
  /// Map keys follow `Map` semantics (`==`), so the lookup uses `==` rather
  /// than identity. Returns `null` when the key is absent.
  ///
  /// ### Parameters
  /// - [entries]: captured entries to search.
  /// - [key]: the key to match.
  /// {@endtemplate}
  MapEntry<Object?, Object?>? _entryForKey(
    List<MapEntry<Object?, Object?>> entries,
    Object? key,
  ) {
    for (final entry in entries) {
      if (entry.key == key) return entry;
    }
    return null;
  }

  @override
  List<Object?> equalizedProperties() => [_values, _collections, _mapCollections];
}
