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
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/type_converter_registry.dart';
import '../collection_change.dart';
import '../entity_state.dart';
import './default_persistence_context.dart';

/// {@template jetleaf_persistence_context}
/// Read-only contract of a first-level cache and unit-of-work state.
///
/// The context keeps one instance per tracked entity and remembers its
/// lifecycle state and last mapped values, so repeated lookups return the same
/// object and a flush can tell what changed. Capability-specific contracts
/// extend it: [ConfigurablePersistenceContext] adds registration and flush
/// mutations, and `AbstractPersistenceContext` supplies the shared algorithm.
///
/// ### Contract and invariants
/// - An entity is tracked at most once; the same instance is returned for the
///   same entity type and identifier.
/// - Read methods never write to the database.
/// - `getState` reports [EntityState.detached] for anything unknown.
///
/// ### See Also
/// - [ConfigurablePersistenceContext]
/// - [EntityState]
/// {@endtemplate}
abstract interface class PersistenceContext {
  /// {@template jetleaf_persistence_context_class}
  /// Reflective [Class] descriptor for [PersistenceContext].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<PersistenceContext> CLASS = Class<PersistenceContext>(null, PackageNames.DATA);

  /// {@template jetleaf_persistence_context_factory}
  /// Creates the default context.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: registry used to resolve entity mappings; defaults
  ///   to the shared default registry.
  /// - [converters]: registry used to convert identifiers to column values;
  ///   defaults to the shared converter registry.
  ///
  /// ### Returns
  /// A [DefaultPersistenceContext] configured with the given registries.
  /// {@endtemplate}
  factory PersistenceContext({
    EntityMetadataRegistry? metadataRegistry,
    TypeConverterRegistry? converters,
  }) = DefaultPersistenceContext;

  /// {@template jetleaf_persistence_context_get_metadata_registry}
  /// Returns the metadata registry used for cascade resolution.
  ///
  /// ### Returns
  /// The registry supplied at construction, or the shared default registry.
  /// {@endtemplate}
  EntityMetadataRegistry getMetadataRegistry();

  /// {@template jetleaf_persistence_context_get_converters}
  /// Returns the converter registry used for foreign-key assignment.
  ///
  /// ### Returns
  /// The registry supplied at construction, or the shared converter registry.
  /// {@endtemplate}
  TypeConverterRegistry getConverters();

  /// {@template jetleaf_persistence_context_find}
  /// Returns the managed entity of [metadata] with [id], if any.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [id]: identifier value, compared through the identity map key.
  ///
  /// ### Returns
  /// The tracked instance, or `null` when the context has no entry for it.
  ///
  /// ### See Also
  /// - [contains]
  /// {@endtemplate}
  Object? find(EntityMetadata<dynamic> metadata, Object id);

  /// {@template jetleaf_persistence_context_contains}
  /// Returns `true` when [entity] is tracked by this context.
  ///
  /// Tracking is by object identity, so an equal but distinct instance is not
  /// contained.
  ///
  /// ### Returns
  /// `true` when an entry exists for [entity].
  /// {@endtemplate}
  bool contains(Object entity);

  /// {@template jetleaf_persistence_context_get_state}
  /// Returns the state of [entity], or [EntityState.detached] when unknown.
  ///
  /// ### Returns
  /// The lifecycle state of the tracked entry, or [EntityState.detached] when
  /// the context has never seen [entity].
  ///
  /// ### See Also
  /// - [EntityState]
  /// {@endtemplate}
  EntityState getState(Object entity);

  /// {@template jetleaf_persistence_context_is_dirty}
  /// Returns `true` when [entity] differs from its snapshot.
  ///
  /// Only managed entities with a snapshot can be dirty; pending or detached
  /// entities always report `false`.
  ///
  /// ### Returns
  /// `true` when a mapped column value or a tracked collection changed.
  ///
  /// ### See Also
  /// - [getDirtyEntities]
  /// {@endtemplate}
  bool isDirty(Object entity);

  /// {@template jetleaf_persistence_context_get_pending_inserts}
  /// Returns pending inserts in registration order.
  ///
  /// ### Parameters
  /// - [metadata]: optional entity type filter; when given only entries of
  ///   that type are returned.
  ///
  /// ### Returns
  /// The entities in [EntityState.pending], in the order they were registered.
  ///
  /// ### See Also
  /// - [getDirtyEntities]
  /// {@endtemplate}
  List<Object> getPendingInserts([EntityMetadata<dynamic>? metadata]);

  /// {@template jetleaf_persistence_context_get_dirty_entities}
  /// Returns managed entities whose state differs from their snapshot.
  ///
  /// ### Parameters
  /// - [metadata]: optional entity type filter.
  ///
  /// ### Returns
  /// The entities in [EntityState.managed] for which [isDirty] is `true`.
  ///
  /// ### See Also
  /// - [isDirty]
  /// {@endtemplate}
  List<Object> getDirtyEntities([EntityMetadata<dynamic>? metadata]);

  /// {@template jetleaf_persistence_context_get_collection_changes}
  /// Returns the to-many collection changes detected against the snapshot.
  ///
  /// Each [CollectionChange] names the owner, the relationship and the
  /// elements added or removed (identity-based). When [metadata] is given, only
  /// changes owned by that entity type are returned.
  ///
  /// ### Parameters
  /// - [metadata]: optional entity type filter.
  ///
  /// ### Returns
  /// One change per relationship whose live collection differs from the
  /// snapshot; empty when nothing changed.
  ///
  /// ### See Also
  /// - [ConfigurablePersistenceContext.processCollectionChanges]
  /// {@endtemplate}
  List<CollectionChange> getCollectionChanges([EntityMetadata<dynamic>? metadata]);

  /// {@template jetleaf_persistence_context_get_removed_entities}
  /// Returns entities scheduled for deletion.
  ///
  /// ### Parameters
  /// - [metadata]: optional entity type filter.
  ///
  /// ### Returns
  /// The entities in [EntityState.removed], in registration order.
  /// {@endtemplate}
  List<Object> getRemovedEntities([EntityMetadata<dynamic>? metadata]);

  /// {@template jetleaf_persistence_context_get_reference}
  /// Returns a detached reference of [metadata] with [id].
  ///
  /// A reference is a bare instance with only its identifier set; it stands in
  /// for a row you do not need to load. References are cached per entity type
  /// and identifier, so repeated calls return the same instance.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [id]: identifier value, converted to the id column's field type.
  ///
  /// ### Returns
  /// The cached or newly created reference.
  ///
  /// ### Throws
  /// [IllegalStateException] when the entity type has no `@Id` column.
  /// {@endtemplate}
  T getReference<T>(EntityMetadata<T> metadata, Object id);

  /// {@template jetleaf_persistence_context_is_flushing}
  /// Returns `true` while a flush is running.
  ///
  /// The flag is set by `beginFlush` and cleared by `endFlush`; it lets
  /// re-entrant repository calls detect that they are already inside a flush.
  ///
  /// ### Returns
  /// `true` between `beginFlush` and `endFlush`.
  /// {@endtemplate}
  bool isFlushing();
}

/// {@template jetleaf_configurable_persistence_context}
/// Mutable extension of [PersistenceContext].
///
/// It adds the operations a repository and a flush need: registering saves and
/// deletes, cascading to related entities, applying collection changes and
/// advancing entity state as rows are written. The read-only contract is
/// inherited unchanged.
///
/// ### Contract and invariants
/// - Registration is idempotent for the same instance: registering twice does
///   not create duplicate entries.
/// - Cascade traversal follows the relationship's cascade types and stops at
///   relationship cycles.
/// - `markInserted`, `markUpdated` and `markDeleted` are called by the flush
///   after the corresponding statement succeeds.
///
/// ### See Also
/// - [PersistenceContext]
/// - [CollectionChange]
/// {@endtemplate}
abstract interface class ConfigurablePersistenceContext implements PersistenceContext {
  /// {@template jetleaf_configurable_persistence_context_class}
  /// Reflective [Class] descriptor for [ConfigurablePersistenceContext].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<ConfigurablePersistenceContext> CLASS = Class<ConfigurablePersistenceContext>(null, PackageNames.DATA);

  /// {@template jetleaf_configurable_persistence_context_attach_loaded}
  /// Tracks an entity loaded from the database as managed.
  ///
  /// Called by the row mapper after a read. It captures a snapshot so later
  /// dirty checks compare against the loaded values, and adds the identity map
  /// key when the entity has an identifier.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the loaded instance.
  /// {@endtemplate}
  void attachLoaded(EntityMetadata<dynamic> metadata, Object entity);

  /// {@template jetleaf_configurable_persistence_context_register_save}
  /// Registers [entity] for insert or update and cascades `persist`.
  ///
  /// A new entity becomes [EntityState.pending]; an existing one becomes
  /// [EntityState.managed] with a snapshot. Related entities are registered
  /// when the relationship cascades persist or all.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the instance to save.
  /// - [isNew]: `true` when the entity has no row yet.
  /// {@endtemplate}
  void registerSave(EntityMetadata<dynamic> metadata, Object entity, {required bool isNew});

  /// {@template jetleaf_configurable_persistence_context_register_removed}
  /// Registers [entity] for deletion and cascades `remove`.
  ///
  /// The entity moves to [EntityState.removed]. Related entities are registered
  /// when the relationship cascades remove or all.
  ///
  /// ### Parameters
  /// - [metadata]: mapping of the entity type.
  /// - [entity]: the instance to delete.
  /// {@endtemplate}
  void registerRemoved(EntityMetadata<dynamic> metadata, Object entity);

  /// {@template jetleaf_configurable_persistence_context_process_collection_changes}
  /// Applies the detected collection changes and returns them.
  ///
  /// For every added element the child is registered for persist and its
  /// foreign key is linked to the owner. For every removed element the foreign
  /// key is cleared, or the child is registered for removal when the
  /// relationship declares `orphanRemoval`. Processing acknowledges each
  /// change in the owner snapshot so a flush does not register it twice.
  ///
  /// ### Parameters
  /// - [metadata]: optional entity type filter, as in
  ///   [PersistenceContext.getCollectionChanges].
  ///
  /// ### Returns
  /// The changes that were processed, as detected before acknowledgement.
  ///
  /// ### Behavior
  /// Added children with no identifier are registered as new; the link is
  /// deferred until the parent or child receives its identifier.
  ///
  /// ### See Also
  /// - [CollectionChange]
  /// {@endtemplate}
  List<CollectionChange> processCollectionChanges([EntityMetadata<dynamic>? metadata]);

  /// {@template jetleaf_configurable_persistence_context_detach}
  /// Stops tracking [entity].
  ///
  /// The entry and its identity map key are removed; the object itself stays
  /// usable and reports [EntityState.detached] afterwards. Does nothing when the
  /// entity is not tracked.
  ///
  /// ### Parameters
  /// - [entity]: the instance to detach.
  /// {@endtemplate}
  void detach(Object entity);

  /// {@template jetleaf_configurable_persistence_context_clear}
  /// Drops all tracked entities and references.
  ///
  /// After it runs the context is empty: no entries, identity map keys,
  /// detached references or pending links remain. Entity objects themselves
  /// are not modified.
  /// {@endtemplate}
  void clear();

  /// {@template jetleaf_configurable_persistence_context_mark_inserted}
  /// Records that [entity] was inserted.
  ///
  /// Promotes a pending entity to [EntityState.managed], captures its snapshot
  /// and publishes its identifier to the identity map. Pending foreign-key
  /// links that were waiting for this parent are applied and discarded.
  ///
  /// ### Parameters
  /// - [entity]: the inserted instance; ignored when not tracked.
  /// {@endtemplate}
  void markInserted(Object entity);

  /// {@template jetleaf_configurable_persistence_context_mark_updated}
  /// Refreshes the snapshot of [entity] after an update.
  ///
  /// Re-captures the mapped values so the entity is no longer dirty. Does
  /// nothing when the entity is not tracked.
  ///
  /// ### Parameters
  /// - [entity]: the updated instance.
  /// {@endtemplate}
  void markUpdated(Object entity);

  /// {@template jetleaf_configurable_persistence_context_mark_deleted}
  /// Removes [entity] from the context after a delete.
  ///
  /// Drops its entry and identity map key. Does nothing when the entity is not
  /// tracked.
  ///
  /// ### Parameters
  /// - [entity]: the deleted instance.
  /// {@endtemplate}
  void markDeleted(Object entity);

  /// {@template jetleaf_configurable_persistence_context_begin_flush}
  /// Marks the start of a flush.
  ///
  /// Sets the flag read by [PersistenceContext.isFlushing]; pair it with
  /// [endFlush] in a `try`/`finally` so the flag is always cleared.
  /// {@endtemplate}
  void beginFlush();

  /// {@template jetleaf_configurable_persistence_context_end_flush}
  /// Marks the end of a flush.
  ///
  /// Clears the flag set by [beginFlush].
  /// {@endtemplate}
  void endFlush();
}
