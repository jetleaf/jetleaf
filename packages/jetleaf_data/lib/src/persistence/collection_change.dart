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

import '../mapping/entity_metadata.dart';
import '../mapping/relationship_metadata.dart';

/// {@template jetleaf_collection_change}
/// Describes how a managed to-many association changed between the snapshot
/// and the live entity.
///
/// The persistence context produces one instance per changed collection: it
/// records the owner ([getOwner]), the relationship that changed
/// ([getRelationship]), and the elements added to, removed from or updated in
/// the collection. Iterable elements are compared by identity, matching the
/// snapshot semantics, so two equal but distinct instances are treated as
/// different elements. `Map` entries compare keys with `==` and values with
/// `!=`.
///
/// ### Contract and invariants
/// - A change is only created when at least one delta list is non-empty or
///   [isReordered] is `true`.
/// - [getAdded] and [getRemoved] preserve the order of the live collection and
///   the snapshot, respectively.
/// - [getAddedEntries], [getRemovedEntries] and [getUpdatedEntries] describe
///   `Map` collections; a map-driven change leaves [getAdded] and [getRemoved]
///   empty.
/// - Every list is unmodifiable.
///
/// ### See Also
/// - `PersistenceContext.getCollectionChanges`
/// - `ConfigurablePersistenceContext.processCollectionChanges`
/// {@endtemplate}
final class CollectionChange with EqualsAndHashCode {
  /// {@template jetleaf_collection_change_class}
  /// Reflective [Class] descriptor for [CollectionChange].
  ///
  /// A `Class` handle carries a runtime type together with the package that
  /// owns it, so framework code can compare, register and look up types
  /// without `dart:mirrors`. The type argument is left `null` because the
  /// descriptor is created before any generic parameter is bound.
  ///
  /// ### Notes
  /// - The field is a shared singleton; compare with `identical` when you need
  ///   the exact descriptor rather than an equal one.
  /// - [PackageNames.DATA] marks this type as belonging to `jetleaf_data`.
  /// {@endtemplate}
  static final Class<CollectionChange> CLASS = Class<CollectionChange>(null, PackageNames.DATA);

  /// {@template jetleaf_collection_change_owner_metadata}
  /// Mapping of the entity type that owns the changed collection.
  ///
  /// The context uses it to resolve the relationship target and to decide where
  /// a child's foreign key belongs. It is never `null`: a change is only built
  /// from a tracked entity entry, and every entry carries metadata.
  ///
  /// ### See Also
  /// - [getOwnerMetadata]
  /// {@endtemplate}
  final EntityMetadata<dynamic> _ownerMetadata;

  /// {@template jetleaf_collection_change_owner}
  /// The owning entity instance whose collection changed.
  ///
  /// It is the live object held by the persistence context, not a copy, so the
  /// context can read the current collection and write back foreign keys on the
  /// child entities.
  ///
  /// ### See Also
  /// - [getOwner]
  /// {@endtemplate}
  final Object _owner;

  /// {@template jetleaf_collection_change_relationship}
  /// The to-many association that changed on the owner.
  ///
  /// It supplies the property name, the target entity type and the mapping
  /// details (`mappedBy`, join column, orphan removal) that decide how added
  /// and removed children are linked or unlinked.
  ///
  /// ### See Also
  /// - [getRelationship]
  /// {@endtemplate}
  final RelationshipMetadata _relationship;

  /// {@template jetleaf_collection_change_added}
  /// Elements present in the live collection but absent from the snapshot.
  ///
  /// The list preserves live collection order and is unmodifiable. Elements are
  /// matched by identity, so two equal but distinct instances count as
  /// different elements.
  ///
  /// ### See Also
  /// - [getAdded]
  /// {@endtemplate}
  final List<Object> _added;

  /// {@template jetleaf_collection_change_removed}
  /// Elements present in the snapshot but gone from the live collection.
  ///
  /// The list preserves snapshot order and is unmodifiable. It is the leftover
  /// of the snapshot after identity-matching each live element, so it never
  /// contains an element that is also in [getAdded].
  ///
  /// ### See Also
  /// - [getRemoved]
  /// {@endtemplate}
  final List<Object> _removed;

  /// {@template jetleaf_collection_change_added_entries}
  /// `Map` entries whose key is new in the live collection.
  ///
  /// Each entry keeps the live key and value references. Unmodifiable.
  ///
  /// ### See Also
  /// - [getAddedEntries]
  /// {@endtemplate}
  final List<MapEntry<Object?, Object?>> _addedEntries;

  /// {@template jetleaf_collection_change_removed_entries}
  /// `Map` entries whose key disappeared from the live collection.
  ///
  /// Each entry keeps the key and the value observed in the snapshot.
  /// Unmodifiable.
  ///
  /// ### See Also
  /// - [getRemovedEntries]
  /// {@endtemplate}
  final List<MapEntry<Object?, Object?>> _removedEntries;

  /// {@template jetleaf_collection_change_updated_entries}
  /// `Map` entries whose key stayed but whose value changed.
  ///
  /// A value counts as changed when it is not equal to the captured one, so
  /// replacing a value with an equal one is not a change. Unmodifiable.
  ///
  /// ### See Also
  /// - [getUpdatedEntries]
  /// {@endtemplate}
  final List<MapEntryUpdate> _updatedEntries;

  /// {@template jetleaf_collection_change_reordered}
  /// Whether a `List` collection kept the same elements but changed their
  /// order.
  ///
  /// A reorder produces no added or removed element; it is reported so the
  /// owner can be treated as dirty and the snapshot refreshed. `Set` and `Map`
  /// collections never set it, because their iteration order is not part of
  /// their value.
  ///
  /// ### See Also
  /// - [isReordered]
  /// {@endtemplate}
  final bool _reordered;

  /// {@template jetleaf_collection_change_constructor}
  /// Creates an immutable record of one collection change.
  ///
  /// The constructor only stores its arguments; the difference between the
  /// snapshot and the live collection is computed by the persistence context
  /// before a change is created. Element iterables are copied into
  /// unmodifiable lists, and map entry iterables into unmodifiable lists of
  /// fresh entries, so later mutation of the source collections does not affect
  /// this record.
  ///
  /// ### Parameters
  /// - [ownerMetadata]: mapping of the entity that owns the collection.
  /// - [owner]: the owning entity instance.
  /// - [relationship]: the to-many association that changed.
  /// - [added]: iterable elements present now but absent from the snapshot.
  /// - [removed]: iterable elements present in the snapshot but gone now.
  /// - [addedEntries]: map entries whose key is new.
  /// - [removedEntries]: map entries whose key disappeared.
  /// - [updatedEntries]: map entries whose key stayed with a new value.
  /// - [reordered]: whether a list kept its elements in another order.
  ///
  /// ### Notes
  /// The constructor does not enforce that a delta is non-empty; callers are
  /// expected to create a change only when at least one list or [reordered] is.
  /// {@endtemplate}
  CollectionChange({
    required EntityMetadata<dynamic> ownerMetadata,
    required Object owner,
    required RelationshipMetadata relationship,
    required Iterable<Object> added,
    required Iterable<Object> removed,
    Iterable<MapEntry<Object?, Object?>> addedEntries = const [],
    Iterable<MapEntry<Object?, Object?>> removedEntries = const [],
    Iterable<MapEntryUpdate> updatedEntries = const [],
    bool reordered = false,
  })  : _ownerMetadata = ownerMetadata,
        _owner = owner,
        _relationship = relationship,
        _added = List<Object>.unmodifiable(added),
        _removed = List<Object>.unmodifiable(removed),
        _addedEntries = List<MapEntry<Object?, Object?>>.unmodifiable(
          addedEntries.map((entry) => MapEntry<Object?, Object?>(entry.key, entry.value)),
        ),
        _removedEntries = List<MapEntry<Object?, Object?>>.unmodifiable(
          removedEntries.map((entry) => MapEntry<Object?, Object?>(entry.key, entry.value)),
        ),
        _updatedEntries = List<MapEntryUpdate>.unmodifiable(updatedEntries),
        _reordered = reordered;

  /// {@template jetleaf_collection_change_get_owner_metadata}
  /// Returns the mapping of the entity that owns the collection.
  ///
  /// Use it to learn the owner's entity type, columns and relationships when
  /// processing a change; it is the same instance passed to the constructor.
  ///
  /// ### Returns
  /// The owner metadata, never `null`.
  ///
  /// ### See Also
  /// - [getOwner]
  /// - [getRelationship]
  /// {@endtemplate}
  EntityMetadata<dynamic> getOwnerMetadata() => _ownerMetadata;

  /// {@template jetleaf_collection_change_get_owner}
  /// Returns the owning entity instance.
  ///
  /// This is the live managed object, so reading its collection yields the
  /// post-change state. The context uses it to refresh the owner's snapshot
  /// after processing.
  ///
  /// ### Returns
  /// The owner instance, never `null`.
  ///
  /// ### See Also
  /// - [getOwnerMetadata]
  /// {@endtemplate}
  Object getOwner() => _owner;

  /// {@template jetleaf_collection_change_get_relationship}
  /// Returns the to-many association that changed.
  ///
  /// Processing reads it for the target entity type, `mappedBy`, join column
  /// and orphan-removal flag. It is always the relationship declared on the
  /// owner metadata.
  ///
  /// ### Returns
  /// The changed relationship, never `null`.
  ///
  /// ### See Also
  /// - [getAdded]
  /// - [getRemoved]
  /// {@endtemplate}
  RelationshipMetadata getRelationship() => _relationship;

  /// {@template jetleaf_collection_change_get_added}
  /// Returns the elements added since the snapshot, in live collection order.
  ///
  /// Each element is registered for persist and linked to the owner during
  /// processing. The list is unmodifiable and is empty when nothing was added
  /// or when the change only touched a `Map`.
  ///
  /// ### Returns
  /// An unmodifiable list of added elements; empty when there are none.
  ///
  /// ### See Also
  /// - [getRemoved]
  /// {@endtemplate}
  List<Object> getAdded() => _added;

  /// {@template jetleaf_collection_change_get_removed}
  /// Returns the elements removed since the snapshot, in snapshot order.
  ///
  /// Processing either clears their foreign key or, when the relationship
  /// declares orphan removal, registers them for deletion. The list is
  /// unmodifiable and is empty when nothing was removed or when the change only
  /// touched a `Map`.
  ///
  /// ### Returns
  /// An unmodifiable list of removed elements; empty when there are none.
  ///
  /// ### See Also
  /// - [getAdded]
  /// - [getRelationship]
  /// {@endtemplate}
  List<Object> getRemoved() => _removed;

  /// {@template jetleaf_collection_change_get_added_entries}
  /// Returns the `Map` entries whose key is new, in live iteration order.
  ///
  /// ### Returns
  /// An unmodifiable list of key/value entries; empty for iterable
  /// collections.
  ///
  /// ### See Also
  /// - [getRemovedEntries]
  /// - [getUpdatedEntries]
  /// {@endtemplate}
  List<MapEntry<Object?, Object?>> getAddedEntries() => _addedEntries;

  /// {@template jetleaf_collection_change_get_removed_entries}
  /// Returns the `Map` entries whose key disappeared, in snapshot order.
  ///
  /// ### Returns
  /// An unmodifiable list of key/value entries; empty for iterable
  /// collections.
  ///
  /// ### See Also
  /// - [getAddedEntries]
  /// {@endtemplate}
  List<MapEntry<Object?, Object?>> getRemovedEntries() => _removedEntries;

  /// {@template jetleaf_collection_change_get_updated_entries}
  /// Returns the `Map` entries whose key stayed but whose value changed.
  ///
  /// ### Returns
  /// An unmodifiable list of [MapEntryUpdate] records; empty for iterable
  /// collections.
  ///
  /// ### See Also
  /// - [getAddedEntries]
  /// {@endtemplate}
  List<MapEntryUpdate> getUpdatedEntries() => _updatedEntries;

  /// {@template jetleaf_collection_change_is_reordered}
  /// Returns whether a `List` kept the same elements in a different order.
  ///
  /// ### Returns
  /// `true` when only the order changed; `false` for `Set`, `Map` and for
  /// lists that also gained or lost elements.
  ///
  /// ### See Also
  /// - [CollectionChange]
  /// {@endtemplate}
  bool isReordered() => _reordered;

  /// {@template jetleaf_collection_change_is_empty}
  /// Returns `true` when the change carries no delta at all.
  ///
  /// The context never creates such a change, but a caller assembling one from
  /// empty inputs can use this to skip it.
  ///
  /// ### Returns
  /// `true` when every delta list is empty and [isReordered] is `false`.
  /// {@endtemplate}
  bool isEmpty() =>
      _added.isEmpty &&
      _removed.isEmpty &&
      _addedEntries.isEmpty &&
      _removedEntries.isEmpty &&
      _updatedEntries.isEmpty &&
      !_reordered;

  @override
  List<Object?> equalizedProperties() => [
    _ownerMetadata,
    _owner,
    _relationship,
    _added,
    _removed,
    _addedEntries,
    _removedEntries,
    _updatedEntries,
    _reordered,
  ];
}

/// {@template jetleaf_map_entry_update}
/// One `Map` entry whose key stayed while its value changed.
///
/// Produced by the persistence context when it diffs a map collection: the key
/// exists in both the snapshot and the live map, but the values are not equal.
/// It lets the write path issue an `UPDATE` instead of deleting and reinserting
/// the row.
///
/// ### Contract and invariants
/// - [getKey] is equal to the key in both the snapshot and the live map.
/// - [getPreviousValue] is the value captured in the snapshot.
/// - [getCurrentValue] is the value read from the live map.
///
/// ### See Also
/// - [CollectionChange.getUpdatedEntries]
/// {@endtemplate}
final class MapEntryUpdate with EqualsAndHashCode {
  /// {@template jetleaf_map_entry_update_class}
  /// Reflective [Class] descriptor for [MapEntryUpdate].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<MapEntryUpdate> CLASS = Class<MapEntryUpdate>(null, PackageNames.DATA);

  /// {@template jetleaf_map_entry_update_key}
  /// The map key shared by the snapshot and the live map.
  /// {@endtemplate}
  final Object? _key;

  /// {@template jetleaf_map_entry_update_previous_value}
  /// The value captured in the snapshot.
  /// {@endtemplate}
  final Object? _previousValue;

  /// {@template jetleaf_map_entry_update_current_value}
  /// The value read from the live map.
  /// {@endtemplate}
  final Object? _currentValue;

  /// {@template jetleaf_map_entry_update_constructor}
  /// Creates one update record.
  ///
  /// ### Parameters
  /// - [key]: the shared map key.
  /// - [previousValue]: the snapshot value.
  /// - [currentValue]: the live value.
  /// {@endtemplate}
  const MapEntryUpdate(this._key, this._previousValue, this._currentValue);

  /// {@template jetleaf_map_entry_update_get_key}
  /// Returns the shared map key.
  ///
  /// ### Returns
  /// The key, possibly `null`.
  /// {@endtemplate}
  Object? getKey() => _key;

  /// {@template jetleaf_map_entry_update_get_previous_value}
  /// Returns the value captured in the snapshot.
  ///
  /// ### Returns
  /// The old value, possibly `null`.
  /// {@endtemplate}
  Object? getPreviousValue() => _previousValue;

  /// {@template jetleaf_map_entry_update_get_current_value}
  /// Returns the value read from the live map.
  ///
  /// ### Returns
  /// The new value, possibly `null`.
  /// {@endtemplate}
  Object? getCurrentValue() => _currentValue;

  @override
  List<Object?> equalizedProperties() => [_key, _previousValue, _currentValue];
}
