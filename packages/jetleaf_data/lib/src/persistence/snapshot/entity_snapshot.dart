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

import 'package:jetleaf_core/lang.dart';

import '../../mapping/entity_metadata.dart';

/// {@template jetleaf_entity_snapshot}
/// Immutable capture of an entity's mapped values, used for dirty checking.
///
/// It records every column value plus the element identities of collection
/// relationship fields. Comparing the live entity against the snapshot decides
/// whether a flush should update it.
///
/// ### Contract and invariants
/// - Column values are compared with `!=`; collection elements by identity.
/// - The captured maps are private, but [refreshCollection] deliberately mutates
///   the collection entry after a change is processed.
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
  /// {@endtemplate}
  final Map<String, Object?> _values;
  /// {@template jetleaf_entity_snapshot_collections}
  /// Captured collection elements keyed by relationship property name.
  ///
  /// Read by [getCollectionElements] and [isDirty], and updated by
  /// [refreshCollection]. Only iterable relationship values are stored.
  /// {@endtemplate}
  final Map<String, List<Object>> _collections;

  /// {@template jetleaf_entity_snapshot_constructor}
  /// Creates a snapshot from already captured maps.
  ///
  /// ### Parameters
  /// - [_values]: captured column values keyed by property name.
  /// - [_collections]: captured collection elements keyed by relationship
  ///   property name.
  ///
  /// Private so the only way to build a snapshot is [EntitySnapshot.capture],
  /// which reads the
  /// maps from entity metadata.
  /// {@endtemplate}
  const EntitySnapshot._(this._values, this._collections);

  /// {@template jetleaf_entity_snapshot_capture}
  /// Captures the current state of [entity].
  ///
  /// Reads every mapped column value and, for each relationship holding an
  /// iterable, the non-null element identities in iteration order.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the instance to capture.
  ///
  /// ### Returns
  /// A snapshot that later dirty checks compare against.
  /// {@endtemplate}
  factory EntitySnapshot.capture(EntityMetadata<dynamic> metadata, Object entity) {
    final values = <String, Object?>{};
    for (final column in metadata.getColumns()) {
      values[column.getProperty()] = metadata.readAttribute(entity, column.getProperty());
    }

    final collections = <String, List<Object>>{};
    for (final relationship in metadata.getRelationships()) {
      final value = metadata.readAttribute(entity, relationship.getProperty());
      if (value is! Iterable) continue;
      collections[relationship.getProperty()] = [
        for (final element in value)
          if (element != null) element as Object,
      ];
    }

    return EntitySnapshot._(values, collections);
  }

  /// {@template jetleaf_entity_snapshot_get_collection_elements}
  /// Returns the element identities captured for the collection [property].
  ///
  /// Used by the persistence context to diff a live to-many collection against
  /// the snapshot.
  ///
  /// ### Parameters
  /// - [property]: relationship property name.
  ///
  /// ### Returns
  /// The elements present when the snapshot was taken, or `null` when
  /// [property] is not a tracked collection.
  /// {@endtemplate}
  List<Object>? getCollectionElements(String property) => _collections[property];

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
    _collections[property] = List<Object>.of(elements);
  }

  /// {@template jetleaf_entity_snapshot_is_dirty}
  /// Returns `true` when [entity] no longer matches this snapshot.
  ///
  /// Compares every mapped column with `!=` and every collection by length and
  /// element identity, in order.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the live instance to compare.
  ///
  /// ### Returns
  /// `true` on the first difference, `false` when everything matches.
  ///
  /// ### Notes
  /// A relationship that is no longer iterable is skipped, so turning a
  /// collection into `null` is not reported as dirty here.
  /// {@endtemplate}
  bool isDirty(EntityMetadata<dynamic> metadata, Object entity) {
    for (final column in metadata.getColumns()) {
      final current = metadata.readAttribute(entity, column.getProperty());
      if (current != _values[column.getProperty()]) return true;
    }

    for (final relationship in metadata.getRelationships()) {
      final value = metadata.readAttribute(entity, relationship.getProperty());
      if (value is! Iterable) continue;

      final before = _collections[relationship.getProperty()];
      final after = [
        for (final element in value)
          if (element != null) element as Object,
      ];

      if (before == null || before.length != after.length) return true;
      for (var i = 0; i < before.length; i++) {
        if (!identical(before[i], after[i])) return true;
      }
    }

    return false;
  }

  @override
  List<Object?> equalizedProperties() => [_values, _collections];
}