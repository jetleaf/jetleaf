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

import '../mapping/entity_metadata.dart';
import '../mapping/relationship_metadata.dart';

/// {@template jetleaf_collection_change}
/// Describes how a managed to-many association changed between the snapshot
/// and the live entity.
///
/// The persistence context produces one instance per changed collection: it
/// records the owner ([getOwner]), the relationship that changed
/// ([getRelationship]), and the elements
/// added to or removed from the collection. Elements are compared by identity,
/// matching the snapshot semantics, so two equal but distinct instances are
/// treated as different elements.
///
/// ### Contract and invariants
/// - At least one of [getAdded] or [getRemoved] is non-empty.
/// - Both lists preserve the order of the live collection and the snapshot,
///   respectively.
/// - The lists are unmodifiable.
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

  /// {@template jetleaf_collection_change_constructor}
  /// Creates an immutable record of one collection change.
  ///
  /// The constructor only stores its arguments; the difference between the
  /// snapshot and the live collection is computed by the persistence context
  /// before a change is created. Both element iterables are copied into
  /// unmodifiable lists, so later mutation of the source collections does not
  /// affect this record.
  ///
  /// ### Parameters
  /// - [ownerMetadata]: mapping of the entity that owns the collection.
  /// - [owner]: the owning entity instance.
  /// - [relationship]: the to-many association that changed.
  /// - [added]: elements present now but absent from the snapshot.
  /// - [removed]: elements present in the snapshot but gone now.
  ///
  /// ### Notes
  /// The constructor does not enforce that [added] or [removed] is non-empty;
  /// callers are expected to create a change only when at least one is.
  /// {@endtemplate}
  CollectionChange({
    required EntityMetadata<dynamic> ownerMetadata,
    required Object owner,
    required RelationshipMetadata relationship,
    required Iterable<Object> added,
    required Iterable<Object> removed,
  })  : _ownerMetadata = ownerMetadata,
        _owner = owner,
        _relationship = relationship,
        _added = List<Object>.unmodifiable(added),
        _removed = List<Object>.unmodifiable(removed);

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
  /// processing. The list is unmodifiable and is empty when nothing was added.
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
  /// unmodifiable and is empty when nothing was removed.
  ///
  /// ### Returns
  /// An unmodifiable list of removed elements; empty when there are none.
  ///
  /// ### See Also
  /// - [getAdded]
  /// - [getRelationship]
  /// {@endtemplate}
  List<Object> getRemoved() => _removed;

  @override
  List<Object?> equalizedProperties() => [
    _ownerMetadata,
    _owner,
    _relationship,
    _added,
    _removed,
  ];
}