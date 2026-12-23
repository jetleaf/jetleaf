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

import '../../annotation/relationships.dart';
import '../../mapping/default_entity_metadata_registry.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/relationship_metadata.dart';
import '../../mapping/type_converter_registry.dart';
import '../collection_change.dart';
import '../entity_state.dart';
import '../snapshot/entity_snapshot.dart';
import './persistence_context.dart';
import 'package:meta/meta.dart';

/// {@template jetleaf_abstract_persistence_context}
/// Shared implementation of [ConfigurablePersistenceContext].
///
/// It owns the identity map, entity entries, detached references and pending
/// cascade links, and supplies cascade traversal on top of [EntitySnapshot]
/// dirty checking. Concrete contexts extend it and supply a constructor.
///
/// ### Contract and invariants
/// - Entries are keyed by object identity, so equal but distinct instances are
///   tracked separately.
/// - The identity map holds at most one instance per `entityType#id`.
/// - Cascade traversal is cycle-safe through an identity set of in-progress
///   entities.
///
/// ### See Also
/// - [EntityEntry]
/// - [PendingLink]
/// - [EntitySnapshot]
/// {@endtemplate}
abstract class AbstractPersistenceContext with EqualsAndHashCode implements ConfigurablePersistenceContext {
  /// {@template jetleaf_abstract_persistence_context_class}
  /// Reflective [Class] descriptor for [AbstractPersistenceContext].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<AbstractPersistenceContext> CLASS = Class<AbstractPersistenceContext>(null, PackageNames.DATA);

  /// {@template jetleaf_abstract_persistence_context_metadata_registry}
  /// Registry used to resolve entity mappings by type.
  ///
  /// Cascade traversal reads it to find the mapping of a relationship target.
  /// It is exposed through [getMetadataRegistry] and is never `null`.
  /// {@endtemplate}
  final EntityMetadataRegistry _metadataRegistry;
  /// {@template jetleaf_abstract_persistence_context_converters}
  /// Registry used to convert identifiers to column values.
  ///
  /// Reference creation and foreign-key linking read it to write an id into a
  /// column of the right field type. It is exposed through [getConverters] and
  /// is never `null`.
  /// {@endtemplate}
  final TypeConverterRegistry _converters;

  /// {@template jetleaf_abstract_persistence_context_identity_map}
  /// Identity map keyed by `entityType#id`.
  ///
  /// It lets [find] return the same instance for the same entity type and
  /// identifier without a database round trip. Entries are added when an
  /// identifier is known and removed on [detach] and [markDeleted].
  /// {@endtemplate}
  final Map<String, Object> _identityMap = {};

  /// {@template jetleaf_abstract_persistence_context_entries}
  /// Entity entries keyed by object identity.
  ///
  /// A linked hash map preserves registration order, which [getPendingInserts],
  /// [getDirtyEntities], [getRemovedEntities] and [getCollectionChanges] rely
  /// on. Identity equality means two equal objects are still two entries.
  /// {@endtemplate}
  final Map<Object, EntityEntry> _entries = LinkedHashMap<Object, EntityEntry>(
    equals: identical,
    hashCode: identityHashCode,
    isValidKey: (key) => true,
  );

  /// {@template jetleaf_abstract_persistence_context_references}
  /// Detached references created by [getReference], keyed like the identity map.
  ///
  /// Caching them guarantees that repeated reference lookups return the same
  /// placeholder instance. References are cleared by [clear] but are not
  /// entity entries: they carry no state or snapshot.
  /// {@endtemplate}
  final Map<String, Object> _references = {};

  /// {@template jetleaf_abstract_persistence_context_pending_links}
  /// Links waiting for a pending parent to receive its identifier.
  ///
  /// When a parent has no id yet, its child's foreign key cannot be written.
  /// The link is stored here and applied by [markInserted] once the parent id
  /// exists. Applied links are removed from the list.
  /// {@endtemplate}
  final List<PendingLink> _pendingLinks = [];

  /// {@template jetleaf_abstract_persistence_context_cascading}
  /// Entities currently being cascaded, used to break relationship cycles.
  ///
  /// An entity is added before its relationships are visited and removed in a
  /// `finally`. A second visit of the same instance is skipped, so bidirectional
  /// or self-referencing associations terminate.
  /// {@endtemplate}
  final Set<Object> _cascading = Set<Object>.identity();

  /// {@template jetleaf_abstract_persistence_context_flushing}
  /// Whether a flush is currently running.
  ///
  /// Toggled by [beginFlush] and [endFlush] and read by [isFlushing]. It lets
  /// re-entrant repository calls detect that they are already inside a flush.
  /// {@endtemplate}
  bool _flushing = false;

  /// {@template jetleaf_abstract_persistence_context_constructor}
  /// Creates a context with the given registries.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: mapping registry; defaults to the shared default
  ///   registry.
  /// - [converters]: converter registry; defaults to the shared converter
  ///   registry.
  ///
  /// ### Notes
  /// The constructor only stores dependencies; the maps and sets are created
  /// empty as field initializers.
  /// {@endtemplate}
  AbstractPersistenceContext({
    EntityMetadataRegistry? metadataRegistry,
    TypeConverterRegistry? converters,
  })  : _metadataRegistry = metadataRegistry ?? DefaultEntityMetadataRegistry.getSharedInstance(),
        _converters = converters ?? TypeConverterRegistry.instance;

  @override
  EntityMetadataRegistry getMetadataRegistry() => _metadataRegistry;

  @override
  TypeConverterRegistry getConverters() => _converters;

  /// {@template jetleaf_abstract_persistence_context_id_of}
  /// Reads the identifier of [entity] through [metadata]'s id column.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the instance to read.
  ///
  /// ### Returns
  /// The id value, or `null` when the entity type has no id column or the id
  /// property is unset (a new entity).
  ///
  /// ### Notes
  /// The return is deliberately `null`-tolerant: callers use it to decide
  /// whether a parent can be linked or an entity is new.
  /// {@endtemplate}
  Object? _idOf(EntityMetadata<dynamic> metadata, Object entity) {
    final id = metadata.getIdColumn();
    return id == null ? null : metadata.readAttribute(entity, id.getProperty());
  }

  /// {@template jetleaf_abstract_persistence_context_key_of}
  /// Builds the identity map key `entityType#id`.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [id]: identifier value.
  ///
  /// ### Returns
  /// A string unique to the entity type and id within this context.
  /// {@endtemplate}
  String _keyOf(EntityMetadata<dynamic> metadata, Object id) =>
      '${metadata.getEntityType()}#$id';

  @override
  Object? find(EntityMetadata<dynamic> metadata, Object id) => _identityMap[_keyOf(metadata, id)];

  @override
  bool contains(Object entity) => _entries.containsKey(entity);

  @override
  EntityState getState(Object entity) => _entries[entity]?.state ?? EntityState.detached;

  @override
  void attachLoaded(EntityMetadata<dynamic> metadata, Object entity) {
    final existing = _entries[entity];
    if (existing != null) {
      existing.state = EntityState.managed;
      existing.snapshot = EntitySnapshot.capture(metadata, entity);
      return;
    }

    _entries[entity] = EntityEntry(
      metadata: metadata,
      entity: entity,
      state: EntityState.managed,
      snapshot: EntitySnapshot.capture(metadata, entity),
    );

    final id = _idOf(metadata, entity);
    if (id != null) _identityMap[_keyOf(metadata, id)] = entity;
  }

  @override
  void registerSave(EntityMetadata<dynamic> metadata, Object entity, {required bool isNew}) {
    final existing = _entries[entity];
    if (existing != null) {
      if (existing.state == EntityState.removed) {
        if (existing.snapshot == null) {
          // It was only queued for insert and never written; saving again
          // returns it to the insert queue.
          existing.state = EntityState.pending;
        } else {
          existing.state = EntityState.managed;
          existing.requireUpdate = true;
        }
      }
      _cascadeSave(metadata, entity);
      return;
    }

    _entries[entity] = EntityEntry(
      metadata: metadata,
      entity: entity,
      state: isNew ? EntityState.pending : EntityState.managed,
      snapshot: isNew ? null : EntitySnapshot.capture(metadata, entity),
      // An explicit save of an already-persisted entity is a merge: it must
      // reach the database even when no mapped value differs from the snapshot
      // captured here.
      requireUpdate: !isNew,
    );

    final id = _idOf(metadata, entity);
    if (id != null) _identityMap[_keyOf(metadata, id)] = entity;

    _cascadeSave(metadata, entity);
  }

  @override
  void registerRemoved(EntityMetadata<dynamic> metadata, Object entity) {
    final existing = _entries[entity];
    if (existing != null) {
      existing.state = EntityState.removed;
    } else {
      _entries[entity] = EntityEntry(
        metadata: metadata,
        entity: entity,
        state: EntityState.removed,
        snapshot: EntitySnapshot.capture(metadata, entity),
      );
    }

    _cascadeRemove(metadata, entity);
  }

  @override
  T getReference<T>(EntityMetadata<T> metadata, Object id) {
    final key = _keyOf(metadata, id);
    final cached = _references[key];
    if (cached != null) return cached as T;

    final idColumn = metadata.getIdColumn();
    if (idColumn == null) {
      throw IllegalStateException('${metadata.getSimpleName()} has no @Id column');
    }

    final reference = metadata.newInstance();
    metadata.writeAttribute(
      reference,
      idColumn.getProperty(),
      _converters.fromColumn(id, idColumn.getFieldType()),
    );
    _references[key] = reference as Object;
    return reference;
  }

  @override
  void detach(Object entity) {
    final entry = _entries.remove(entity);
    if (entry == null) return;
    entry.state = EntityState.detached;

    final id = _idOf(entry.metadata, entity);
    if (id != null) _identityMap.remove(_keyOf(entry.metadata, id));
  }

  @override
  void clear() {
    _entries.clear();
    _identityMap.clear();
    _references.clear();
    _pendingLinks.clear();
  }

  @override
  bool isDirty(Object entity) {
    final entry = _entries[entity];
    if (entry == null || entry.state != EntityState.managed) return false;
    return entry.snapshot?.isDirty(entry.metadata, entity) ?? false;
  }

  /// {@template jetleaf_abstract_persistence_context_matches}
  /// Whether [entry] passes the optional entity type [filter].
  ///
  /// ### Parameters
  /// - [entry]: metadata of a tracked entity.
  /// - [filter]: requested type, or `null` to accept everything.
  ///
  /// ### Returns
  /// `true` when [filter] is `null` or its entity type equals [entry]'s.
  ///
  /// ### Notes
  /// Comparison is by entity type, not by metadata instance, so a
  /// re-created metadata object still matches.
  /// {@endtemplate}
  bool _matches(EntityMetadata<dynamic> entry, EntityMetadata<dynamic>? filter) =>
      filter == null || entry.getEntityType() == filter.getEntityType();

  @override
  List<Object> getPendingInserts([EntityMetadata<dynamic>? metadata]) => [
    for (final entry in _entries.values)
      if (entry.state == EntityState.pending && _matches(entry.metadata, metadata)) entry.entity,
  ];

  @override
  List<Object> getDirtyEntities([EntityMetadata<dynamic>? metadata]) => [
    for (final entry in _entries.values)
      if (entry.state == EntityState.managed &&
          _matches(entry.metadata, metadata) &&
          (entry.requireUpdate || isDirty(entry.entity)))
        entry.entity,
  ];

  @override
  List<Object> getRemovedEntities([EntityMetadata<dynamic>? metadata]) => [
    for (final entry in _entries.values)
      if (entry.state == EntityState.removed && _matches(entry.metadata, metadata)) entry.entity,
  ];

  @override
  List<CollectionChange> getCollectionChanges([EntityMetadata<dynamic>? metadata]) {
    final changes = <CollectionChange>[];

    for (final entry in _entries.values) {
      if (entry.state != EntityState.managed || !_matches(entry.metadata, metadata)) continue;

      final snapshot = entry.snapshot;
      if (snapshot == null) continue;

      for (final relationship in entry.metadata.getRelationships()) {
        if (!relationship.isToMany()) continue;

        final value = entry.metadata.readAttribute(entry.entity, relationship.getProperty());
        final change = _diffCollection(entry, snapshot, relationship, value);
        if (change != null) changes.add(change);
      }
    }

    return changes;
  }

  /// {@template jetleaf_abstract_persistence_context_diff_collection}
  /// Compares one live collection against its snapshot and builds the delta.
  ///
  /// Iterable collections are matched by identity; a `Set` ignores order while
  /// a `List` reports a pure reorder separately. Map collections compare keys
  /// with `==` and values with `!=`, producing added, removed and updated
  /// entries. A collection that was captured but is now `null` or of another
  /// shape is reported as a removal of everything captured.
  ///
  /// ### Parameters
  /// - [entry]: the tracked owner entry.
  /// - [snapshot]: the owner's snapshot.
  /// - [relationship]: the to-many relationship being compared.
  /// - [value]: the live collection value, possibly `null`.
  ///
  /// ### Returns
  /// A populated [CollectionChange], or `null` when nothing changed.
  /// {@endtemplate}
  CollectionChange? _diffCollection(
    EntityEntry entry,
    EntitySnapshot snapshot,
    RelationshipMetadata relationship,
    Object? value,
  ) {
    final property = relationship.getProperty();

    if (value is Map) {
      final before = snapshot.getMapCollectionEntries(property);
      final beforeElements = snapshot.getCollectionElements(property);
      final current = [
        for (final element in value.entries) MapEntry<Object?, Object?>(element.key, element.value),
      ];
      if (before == null) {
        if (current.isEmpty && (beforeElements == null || beforeElements.isEmpty)) return null;
        return CollectionChange(
          ownerMetadata: entry.metadata,
          owner: entry.entity,
          relationship: relationship,
          added: const [],
          removed: beforeElements ?? const [],
          addedEntries: current,
        );
      }

      final remaining = List<MapEntry<Object?, Object?>>.of(before);
      final added = <MapEntry<Object?, Object?>>[];
      final updated = <MapEntryUpdate>[];
      for (final element in current) {
        final index = remaining.indexWhere((candidate) => candidate.key == element.key);
        if (index < 0) {
          added.add(element);
          continue;
        }
        final old = remaining.removeAt(index);
        if (element.value != old.value) {
          updated.add(MapEntryUpdate(element.key, old.value, element.value));
        }
      }

      if (added.isEmpty && remaining.isEmpty && updated.isEmpty) return null;
      return CollectionChange(
        ownerMetadata: entry.metadata,
        owner: entry.entity,
        relationship: relationship,
        added: const [],
        removed: const [],
        addedEntries: added,
        removedEntries: remaining,
        updatedEntries: updated,
      );
    }

    final before = snapshot.getCollectionElements(property);
    final beforeEntries = snapshot.getMapCollectionEntries(property);
    if (value is! Iterable) {
      if ((before == null || before.isEmpty) && (beforeEntries == null || beforeEntries.isEmpty)) {
        return null;
      }
      return CollectionChange(
        ownerMetadata: entry.metadata,
        owner: entry.entity,
        relationship: relationship,
        added: const [],
        removed: before ?? const [],
        removedEntries: beforeEntries ?? const [],
      );
    }

    final current = <Object>[
      for (final element in value)
        if (element != null) element as Object,
    ];
    if (before == null) {
      if (current.isEmpty && (beforeEntries == null || beforeEntries.isEmpty)) return null;
      return CollectionChange(
        ownerMetadata: entry.metadata,
        owner: entry.entity,
        relationship: relationship,
        added: current,
        removed: const [],
        removedEntries: beforeEntries ?? const [],
      );
    }

    final remaining = List<Object>.of(before);
    final added = <Object>[];
    for (final element in current) {
      final index = remaining.indexWhere((candidate) => identical(candidate, element));
      if (index < 0) {
        added.add(element);
      } else {
        remaining.removeAt(index);
      }
    }

    var reordered = false;
    if (value is List && added.isEmpty && remaining.isEmpty && before.length == current.length) {
      for (var i = 0; i < before.length; i++) {
        if (!identical(before[i], current[i])) {
          reordered = true;
          break;
        }
      }
    }

    if (added.isEmpty && remaining.isEmpty && !reordered) return null;
    return CollectionChange(
      ownerMetadata: entry.metadata,
      owner: entry.entity,
      relationship: relationship,
      added: added,
      removed: remaining,
      reordered: reordered,
    );
  }

  /// {@template jetleaf_abstract_persistence_context_uses_join_table}
  /// Whether [relationship] stores its links in a join table.
  ///
  /// A many-to-many association always does, even when the table and columns
  /// are derived. A one-to-many does when it declares a join table or an inverse
  /// join column, or when its `mappedBy` target owns one. For such a
  /// relationship the link is a join-table row, not a foreign key on the child,
  /// so the context must not write the child's column.
  ///
  /// ### Parameters
  /// - [relationship]: the to-many association to classify.
  ///
  /// ### Returns
  /// `true` when the association is join-table based.
  /// {@endtemplate}
  bool _usesJoinTable(RelationshipMetadata relationship) {
    if (relationship.getType() == RelationshipType.manyToMany) return true;
    if (relationship.getJoinTable() != null || relationship.getInverseJoinColumn() != null) {
      return true;
    }

    final mappedBy = relationship.getMappedBy();
    if (mappedBy == null) return false;
    try {
      final target = _metadataRegistry.getForType(relationship.getTargetEntity());
      return target.getRelationshipByProperty(mappedBy)?.getJoinTable() != null;
    } on Object {
      return false;
    }
  }

  @override
  List<CollectionChange> processCollectionChanges([EntityMetadata<dynamic>? metadata]) {
    final changes = getCollectionChanges(metadata);

    for (final change in changes) {
      final relationship = change.getRelationship();
      final snapshot = _entries[change.getOwner()]?.snapshot;

      // Element collections live in their own table and are synchronized by
      // the repository write path from the delta this change carries, not as
      // managed child entities.
      if (relationship.isElementCollection()) {
        _acknowledgeCollection(change, snapshot);
        continue;
      }

      final childMetadata = _metadataRegistry.getForType(relationship.getTargetEntity());
      final joinTable = _usesJoinTable(relationship);

      for (final child in change.getAdded()) {
        registerSave(childMetadata, child, isNew: _idOf(childMetadata, child) == null);
        if (!joinTable) {
          _scheduleLink(change.getOwnerMetadata(), change.getOwner(), relationship, childMetadata, child);
        }
      }

      for (final child in change.getRemoved()) {
        if (relationship.isOrphanRemoval()) {
          registerRemoved(childMetadata, child);
        } else if (!joinTable) {
          _unlink(relationship, childMetadata, child);
          // The child's foreign key changed; track it so the flush writes the
          // cleared column even when the child was not managed before.
          if (_idOf(childMetadata, child) != null) {
            registerSave(childMetadata, child, isNew: false);
          }
        }
      }

      _acknowledgeCollection(change, snapshot);
    }

    return changes;
  }

  /// {@template jetleaf_abstract_persistence_context_acknowledge_collection}
  /// Updates the owner snapshot with the live collection after a change.
  ///
  /// The iterable and map shapes are refreshed separately: a `Map` field
  /// records its entries, any other collection records its element identities.
  /// This prevents the same delta from being processed twice while leaving the
  /// rest of the snapshot untouched.
  ///
  /// ### Parameters
  /// - [change]: the processed change.
  /// - [snapshot]: the owner's snapshot, or `null` when the owner has none.
  /// {@endtemplate}
  void _acknowledgeCollection(CollectionChange change, EntitySnapshot? snapshot) {
    if (snapshot == null) return;

    final property = change.getRelationship().getProperty();
    final value = change.getOwnerMetadata().readAttribute(change.getOwner(), property);
    if (value is Map) {
      snapshot.refreshMapCollection(
        property,
        [for (final entry in value.entries) MapEntry<Object?, Object?>(entry.key, entry.value)],
      );
      return;
    }

    if (value is Iterable) {
      snapshot.refreshCollection(property, [
        for (final element in value)
          if (element != null) element as Object,
      ]);
      return;
    }

    snapshot.refreshCollection(property, const []);
  }

  @override
  void markInserted(Object entity) {
    final entry = _entries[entity];
    if (entry == null) return;

    entry.state = EntityState.managed;
    entry.requireUpdate = false;
    entry.snapshot = EntitySnapshot.capture(entry.metadata, entity);

    final id = _idOf(entry.metadata, entity);
    if (id != null) _identityMap[_keyOf(entry.metadata, id)] = entity;

    final waiting = _pendingLinks.where((link) => identical(link.parent, entity)).toList(growable: false);
    for (final link in waiting) {
      final parentId = _idOf(link.parentMetadata, entity);
      if (parentId == null) continue;
      _applyLink(link, parentId);
      _pendingLinks.remove(link);
    }
  }

  @override
  void markUpdated(Object entity) {
    final entry = _entries[entity];
    if (entry == null) return;
    entry.requireUpdate = false;
    entry.snapshot = EntitySnapshot.capture(entry.metadata, entity);
  }

  @override
  void markDeleted(Object entity) {
    final entry = _entries.remove(entity);
    if (entry == null) return;
    final id = _idOf(entry.metadata, entity);
    if (id != null) _identityMap.remove(_keyOf(entry.metadata, id));
  }

  @override
  bool isFlushing() => _flushing;

  @override
  void beginFlush() => _flushing = true;

  @override
  void endFlush() => _flushing = false;

  /// {@template jetleaf_abstract_persistence_context_cascade_save}
  /// Registers related entities of [entity] for persist.
  ///
  /// Walks every relationship whose cascade contains `persist` or `all`, reads
  /// its current value and registers each non-null target for save. To-one
  /// targets are saved directly; to-many targets are saved and scheduled for
  /// foreign-key linking.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the entity being saved.
  ///
  /// ### Behavior
  /// - A second visit of the same instance is skipped, breaking cycles.
  /// - The `_cascading` marker is removed in a `finally`, even on error.
  /// - Targets with no identifier are registered as new.
  /// {@endtemplate}
  void _cascadeSave(EntityMetadata<dynamic> metadata, Object entity) {
    if (!_cascading.add(entity)) return;

    try {
      for (final relationship in metadata.getRelationships()) {
        final cascade = relationship.getCascade();
        if (!cascade.contains(CascadeType.persist) && !cascade.contains(CascadeType.all)) {
          continue;
        }
        if (relationship.isElementCollection()) continue;

        final value = metadata.readAttribute(entity, relationship.getProperty());
        if (value == null) continue;

        final childMetadata = _metadataRegistry.getForType(relationship.getTargetEntity());

        if (relationship.getType().isToOne()) {
          registerSave(childMetadata, value, isNew: _idOf(childMetadata, value) == null);
          continue;
        }

        if (value is Iterable) {
          for (final child in value) {
            if (child == null) continue;
            registerSave(childMetadata, child, isNew: _idOf(childMetadata, child) == null);
            _scheduleLink(metadata, entity, relationship, childMetadata, child);
          }
        }
      }
    } finally {
      _cascading.remove(entity);
    }
  }

  /// {@template jetleaf_abstract_persistence_context_cascade_remove}
  /// Registers related entities of [entity] for deletion.
  ///
  /// Walks every relationship whose cascade contains `remove` or `all` and
  /// registers each non-null target for removal. To-one targets are removed
  /// directly; to-many targets are each registered.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the entity being deleted.
  ///
  /// ### Behavior
  /// - A second visit of the same instance is skipped, breaking cycles.
  /// - The `_cascading` marker is removed in a `finally`, even on error.
  /// {@endtemplate}
  void _cascadeRemove(EntityMetadata<dynamic> metadata, Object entity) {
    if (!_cascading.add(entity)) return;

    try {
      for (final relationship in metadata.getRelationships()) {
        final cascade = relationship.getCascade();
        if (!cascade.contains(CascadeType.remove) && !cascade.contains(CascadeType.all)) continue;
        if (relationship.isElementCollection()) continue;

        final value = metadata.readAttribute(entity, relationship.getProperty());
        if (value == null) continue;

        final childMetadata = _metadataRegistry.getForType(relationship.getTargetEntity());

        if (relationship.getType().isToOne()) {
          registerRemoved(childMetadata, value);
        } else if (value is Iterable) {
          for (final child in value) {
            if (child == null) continue;
            registerRemoved(childMetadata, child);
          }
        }
      }
    } finally {
      _cascading.remove(entity);
    }
  }

  /// {@template jetleaf_abstract_persistence_context_schedule_link}
  /// Links [child] to [parent], or defers it until the parent has an id.
  ///
  /// ### Parameters
  /// - [parentMetadata]: mapping of the owning entity type.
  /// - [parent]: the owning entity.
  /// - [relationship]: the association being linked.
  /// - [childMetadata]: mapping of the child entity type.
  /// - [child]: the child entity.
  ///
  /// ### Behavior
  /// When the parent id is known the link is applied immediately; otherwise a
  /// [PendingLink] is queued and applied later by [markInserted].
  /// {@endtemplate}
  void _scheduleLink(
    EntityMetadata<dynamic> parentMetadata,
    Object parent,
    RelationshipMetadata relationship,
    EntityMetadata<dynamic> childMetadata,
    Object child,
  ) {
    final link = PendingLink(parentMetadata, parent, relationship, childMetadata, child);
    final parentId = _idOf(parentMetadata, parent);
    if (parentId == null) {
      _pendingLinks.add(link);
      return;
    }
    _applyLink(link, parentId);
  }

  /// {@template jetleaf_abstract_persistence_context_apply_link}
  /// Writes [parentId] onto the child of [link].
  ///
  /// Tries the inverse mapping first: when the relationship declares
  /// `mappedBy`, it writes the parent instance to a child relationship of that
  /// name, or the converted id to a plain column. Otherwise it writes the id to
  /// the configured join column.
  ///
  /// ### Parameters
  /// - [link]: the pending association.
  /// - [parentId]: the parent identifier to propagate.
  ///
  /// ### Behavior
  /// Does nothing when neither the inverse property nor the join column can be
  /// resolved on the child metadata.
  /// {@endtemplate}
  void _applyLink(PendingLink link, Object parentId) {
    final mappedBy = link.relationship.getMappedBy();
    if (mappedBy != null) {
      final childRelationship = link.childMetadata.getRelationshipByProperty(mappedBy);
      if (childRelationship != null) {
        link.childMetadata.writeAttribute(link.child, mappedBy, link.parent);
        _requireUpdate(link.child);
        return;
      }

      final column = link.childMetadata.getColumnByProperty(mappedBy);
      if (column != null) {
        link.childMetadata.writeAttribute(
          link.child,
          mappedBy,
          _converters.fromColumn(parentId, column.getFieldType()),
        );
        _requireUpdate(link.child);
        return;
      }
    }

    final joinColumn = link.relationship.getJoinColumn();
    if (joinColumn != null) {
      final column = link.childMetadata.getColumnByName(joinColumn);
      if (column != null) {
        link.childMetadata.writeAttribute(
          link.child,
          column.getProperty(),
          _converters.fromColumn(parentId, column.getFieldType()),
        );
        _requireUpdate(link.child);
      }
    }
  }

  /// {@template jetleaf_abstract_persistence_context_unlink}
  /// Clears the association from [child] when it leaves a collection.
  ///
  /// Mirrors [_applyLink]: it nulls the inverse child relationship or column
  /// named by `mappedBy`, and otherwise the join column.
  ///
  /// ### Parameters
  /// - [relationship]: the association the child left.
  /// - [childMetadata]: mapping of the child entity type.
  /// - [child]: the child entity.
  ///
  /// ### Behavior
  /// Does nothing when no inverse property or join column can be resolved.
  /// Used unless the relationship declares orphan removal, in which case the
  /// child is deleted instead.
  /// {@endtemplate}
  void _unlink(RelationshipMetadata relationship, EntityMetadata<dynamic> childMetadata, Object child) {
    final mappedBy = relationship.getMappedBy();
    if (mappedBy != null) {
      if (childMetadata.getRelationshipByProperty(mappedBy) != null) {
        childMetadata.writeAttribute(child, mappedBy, null);
        _requireUpdate(child);
        return;
      }

      final column = childMetadata.getColumnByProperty(mappedBy);
      if (column != null) {
        childMetadata.writeAttribute(child, column.getProperty(), null);
        _requireUpdate(child);
        return;
      }
    }

    final joinColumn = relationship.getJoinColumn();
    if (joinColumn != null) {
      final column = childMetadata.getColumnByName(joinColumn);
      if (column != null) {
        childMetadata.writeAttribute(child, column.getProperty(), null);
        _requireUpdate(child);
      }
    }
  }

  /// {@template jetleaf_abstract_persistence_context_require_update}
  /// Marks a tracked child as needing an update on the next flush.
  ///
  /// A foreign-key rewrite changes a mapped column, but the child may not have
  /// a snapshot difference if it was captured after the write. The flag makes
  /// the flush write it regardless. Untracked children are ignored; they are
  /// inserted or saved separately.
  ///
  /// ### Parameters
  /// - [entity]: the child whose association changed.
  /// {@endtemplate}
  void _requireUpdate(Object entity) {
    final entry = _entries[entity];
    if (entry == null) return;
    if (entry.state == EntityState.managed) entry.requireUpdate = true;
  }

  @override
  List<Object?> equalizedProperties() => [_metadataRegistry, _converters];
}

/// {@template jetleaf_entity_entry}
/// Tracked entity and its state inside a [PersistenceContext].
///
/// One entry exists per distinct instance. The context mutates [state] and
/// [snapshot] as the entity moves through its lifecycle, while [metadata] and
/// [entity] stay fixed.
///
/// ### See Also
/// - [AbstractPersistenceContext]
/// - [EntityState]
/// - [EntitySnapshot]
/// {@endtemplate}
@internal
final class EntityEntry with EqualsAndHashCode {
  /// {@template jetleaf_entity_entry_class}
  /// Reflective [Class] descriptor for [EntityEntry].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<EntityEntry> CLASS = Class<EntityEntry>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_entry_metadata}
  /// Mapping of the tracked entity type.
  ///
  /// It is fixed for the entry's lifetime and drives dirty checking, identity
  /// keying and cascade traversal.
  /// {@endtemplate}
  final EntityMetadata<dynamic> metadata;

  /// {@template jetleaf_entity_entry_entity}
  /// The tracked instance.
  ///
  /// Identity is the entry's key in the context, so this field is what
  /// distinguishes two entries with equal mapped values.
  /// {@endtemplate}
  final Object entity;

  /// {@template jetleaf_entity_entry_state}
  /// Current lifecycle state.
  ///
  /// Mutable: it moves between [EntityState.pending], [EntityState.managed],
  /// [EntityState.removed] and [EntityState.detached] as the context and flush
  /// update the entity.
  /// {@endtemplate}
  EntityState state;

  /// {@template jetleaf_entity_entry_snapshot}
  /// Last known mapped values, used for dirty checking.
  ///
  /// `null` for a pending insert, because there is nothing to compare yet;
  /// captured on load, save of an existing entity and after an update.
  /// {@endtemplate}
  EntitySnapshot? snapshot;

  /// {@template jetleaf_entity_entry_require_update}
  /// Whether the next flush must write this entry even if it looks clean.
  ///
  /// Set when an already-persisted entity is explicitly saved (a merge), so
  /// the update is not skipped just because the snapshot was captured from the
  /// same instance. Cleared by [AbstractPersistenceContext.markInserted] and
  /// [AbstractPersistenceContext.markUpdated].
  /// {@endtemplate}
  bool requireUpdate;

  /// {@template jetleaf_entity_entry_constructor}
  /// Creates an entry for [entity].
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the tracked instance.
  /// - [state]: initial lifecycle state.
  /// - [snapshot]: initial snapshot, or `null` for a pending insert.
  /// - [requireUpdate]: whether the next flush must write it regardless of
  ///   dirty checks; defaults to `false`.
  /// {@endtemplate}
  EntityEntry({
    required this.metadata,
    required this.entity,
    required this.state,
    this.snapshot,
    this.requireUpdate = false,
  });

  @override
  List<Object?> equalizedProperties() => [metadata, entity, state, snapshot, requireUpdate];
}

/// {@template jetleaf_pending_link}
/// Foreign-key assignment waiting for a parent to receive its identifier.
///
/// A parent that has not been inserted yet has no id, so its child's foreign
/// key cannot be written. The context queues the link and applies it from
/// `markInserted` once the id exists.
///
/// ### See Also
/// - [AbstractPersistenceContext]
/// {@endtemplate}
@internal
final class PendingLink with EqualsAndHashCode {
  /// {@template jetleaf_pending_link_class}
  /// Reflective [Class] descriptor for [PendingLink].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<PendingLink> CLASS = Class<PendingLink>(null, PackageNames.DATA);

  /// {@template jetleaf_pending_link_parent_metadata}
  /// Mapping of the owning entity type.
  ///
  /// Used to read the parent id once it becomes available.
  /// {@endtemplate}
  final EntityMetadata<dynamic> parentMetadata;

  /// {@template jetleaf_pending_link_parent}
  /// The parent instance whose identifier is awaited.
  ///
  /// `markInserted` matches queued links against this instance by identity.
  /// {@endtemplate}
  final Object parent;

  /// {@template jetleaf_pending_link_relationship}
  /// The association being linked.
  ///
  /// Supplies `mappedBy` and join-column details when the link is applied.
  /// {@endtemplate}
  final RelationshipMetadata relationship;

  /// {@template jetleaf_pending_link_child_metadata}
  /// Mapping of the child entity type.
  ///
  /// Used to locate the inverse property or column that receives the parent id.
  /// {@endtemplate}
  final EntityMetadata<dynamic> childMetadata;

  /// {@template jetleaf_pending_link_child}
  /// The child instance that receives the foreign key.
  /// {@endtemplate}
  final Object child;

  /// {@template jetleaf_pending_link_constructor}
  /// Creates a queued link.
  ///
  /// ### Parameters
  /// - [parentMetadata]: mapping of the owning entity type.
  /// - [parent]: the owning entity.
  /// - [relationship]: the association being linked.
  /// - [childMetadata]: mapping of the child entity type.
  /// - [child]: the child entity.
  ///
  /// ### Notes
  /// Positional and `const`; it only stores the arguments.
  /// {@endtemplate}
  const PendingLink(
    this.parentMetadata,
    this.parent,
    this.relationship,
    this.childMetadata,
    this.child,
  );

  @override
  List<Object?> equalizedProperties() => [parentMetadata, parent, relationship, childMetadata, child];
}