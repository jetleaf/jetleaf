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

import '../annotation/inheritance.dart';
import '../annotation/lifecycle.dart';
import '../exception/mapping_exception.dart';
import '../paging/page.dart';
import '../paging/pageable.dart';
import '../paging/simple_page.dart';
import '../paging/slice.dart';
import '../paging/sliced_chunk.dart';
import './column_metadata.dart';
import './relationship_metadata.dart';

/// {@template jetleaf_lifecycle_event}
/// The lifecycle moments for which an entity or listener callback can run.
///
/// The repository fires the persistence events around its writes and the row
/// mapper fires [postLoad] after hydration. Each value corresponds to one
/// annotation in `lifecycle.dart`.
///
/// ### See Also
/// - [EntityLifecycle]
/// {@endtemplate}
enum LifecycleEvent {
  /// {@template jetleaf_lifecycle_event_pre_persist}
  /// Before an insert.
  ///
  /// Fired by the repository before a new row is written, so a callback can
  /// populate or validate the entity first. It corresponds to the
  /// `@PrePersist` annotation.
  ///
  /// ### See Also
  /// - [postPersist]
  /// {@endtemplate}
  prePersist,

  /// {@template jetleaf_lifecycle_event_post_persist}
  /// After an insert.
  ///
  /// Fired once the new row has been written, useful for side effects that
  /// need the generated identity. It corresponds to `@PostPersist`.
  ///
  /// ### See Also
  /// - [prePersist]
  /// {@endtemplate}
  postPersist,

  /// {@template jetleaf_lifecycle_event_pre_update}
  /// Before an update.
  ///
  /// Fired before an existing row is rewritten, so a callback can adjust the
  /// entity while the change is still pending. It corresponds to
  /// `@PreUpdate`.
  ///
  /// ### See Also
  /// - [postUpdate]
  /// {@endtemplate}
  preUpdate,

  /// {@template jetleaf_lifecycle_event_post_update}
  /// After an update.
  ///
  /// Fired once the row has been rewritten. It corresponds to `@PostUpdate`.
  ///
  /// ### See Also
  /// - [preUpdate]
  /// {@endtemplate}
  postUpdate,

  /// {@template jetleaf_lifecycle_event_pre_remove}
  /// Before a delete or soft delete.
  ///
  /// Fired before the row is deleted or flagged as deleted, so a callback can
  /// clean up dependent state. It corresponds to `@PreRemove`.
  ///
  /// ### See Also
  /// - [postRemove]
  /// {@endtemplate}
  preRemove,

  /// {@template jetleaf_lifecycle_event_post_remove}
  /// After a delete or soft delete.
  ///
  /// Fired once the delete has been applied. It corresponds to
  /// `@PostRemove`.
  ///
  /// ### See Also
  /// - [preRemove]
  /// {@endtemplate}
  postRemove,

  /// {@template jetleaf_lifecycle_event_post_load}
  /// After a row or document was mapped to an entity.
  ///
  /// Fired by the row mapper once hydration is complete, so a callback can
  /// derive fields or warm caches. It corresponds to `@PostLoad` and is the
  /// only event fired on reads.
  ///
  /// ### See Also
  /// - [EntityLifecycle]
  /// {@endtemplate}
  postLoad,
}

/// {@template jetleaf_entity_lifecycle}
/// Invokes the lifecycle callbacks recorded on [EntityMetadata] for one event.
///
/// Two sources are consulted in order: the entity's own annotated methods
/// (pre-computed by the metadata builder) and the methods of each registered
/// `@EntityListeners` class. Listener instances are cached when a cache is
/// supplied, so repeated saves reuse the same listener object; without a cache
/// a listener is instantiated per invocation.
///
/// A callback may take no parameter or one parameter, which receives the
/// entity being processed.
///
/// ### See Also
/// - [LifecycleEvent]
/// - [EntityMetadata.getLifecycleMethods]
/// - [EntityMetadata.getEntityListeners]
/// {@endtemplate}
final class EntityLifecycle {
  /// {@template jetleaf_entity_lifecycle_listener_methods}
  /// Per-listener-class map of event to callback methods.
  ///
  /// Keyed by the listener's qualified class name. The methods of a listener
  /// class are scanned once and reused, so later invocations skip reflection
  /// over the same class. The map lives for the isolate's lifetime.
  /// {@endtemplate}
  static final Map<String, Map<LifecycleEvent, List<Method>>> _listenerMethods = {};

  /// {@macro jetleaf_entity_lifecycle}
  const EntityLifecycle();

  /// {@template jetleaf_entity_lifecycle_invoke}
  /// Runs every callback for [event] against [entity].
  ///
  /// Entity methods run before listener methods. Each callback is invoked
  /// with no argument when it declares no parameter, or with [entity] when it
  /// declares one.
  ///
  /// ### Parameters
  /// - [metadata]: the entity descriptor holding callbacks and listeners.
  /// - [event]: the lifecycle moment.
  /// - [entity]: the entity instance passed to one-parameter callbacks.
  /// - [listenerCache]: optional instance cache keyed by listener qualified
  ///   name; when omitted listeners are created for this call only.
  ///
  /// ### Behavior
  /// Listener instances are created lazily and reused when [listenerCache] is
  /// supplied. Listener callback methods are cached in [_listenerMethods]
  /// regardless of the instance cache.
  ///
  /// ### See Also
  /// - [LifecycleEvent]
  /// - [EntityMetadata.getLifecycleMethods]
  /// - [EntityMetadata.getEntityListeners]
  /// {@endtemplate}
  static void invoke(
    EntityMetadata<dynamic> metadata,
    LifecycleEvent event,
    Object entity, [
    Map<String, Object>? listenerCache,
  ]) {
    for (final method in metadata.getLifecycleMethods(event)) {
      _invoke(method, entity, entity);
    }

    for (final listenerClass in metadata.getEntityListeners()) {
      final name = listenerClass.getQualifiedName();
      final instance = listenerCache != null
          ? listenerCache.putIfAbsent(name, () => listenerClass.newInstance())
          : listenerClass.newInstance();

      final methods = _listenerMethods.putIfAbsent(name, () => _scan(listenerClass));
      for (final method in methods[event] ?? const <Method>[]) {
        _invoke(method, instance, entity);
      }
    }
  }

  /// {@template jetleaf_entity_lifecycle_scan}
  /// Scans a listener class for lifecycle callback methods.
  ///
  /// Each method is classified with [_eventOf] and grouped by event. The
  /// result is cached by the caller in [_listenerMethods].
  ///
  /// ### Parameters
  /// - [listenerClass]: the `@EntityListeners` class to inspect.
  ///
  /// ### Returns
  /// A map from event to callback methods in discovery order; events with no
  /// callback are absent.
  /// {@endtemplate}
  static Map<LifecycleEvent, List<Method>> _scan(Class<Object> listenerClass) {
    final result = <LifecycleEvent, List<Method>>{};
    for (final method in listenerClass.getMethods()) {
      final event = _eventOf(method);
      if (event != null) {
        result.putIfAbsent(event, () => []).add(method);
      }
    }
    return result;
  }

  /// {@template jetleaf_entity_lifecycle_event_of}
  /// Returns the lifecycle event annotated on [method], or `null`.
  ///
  /// Annotations are checked in a fixed order - `@PrePersist`, `@PostPersist`,
  /// `@PreUpdate`, `@PostUpdate`, `@PreRemove`, `@PostRemove`, `@PostLoad` -
  /// and the first match wins.
  ///
  /// ### Parameters
  /// - [method]: the listener method to classify.
  ///
  /// ### Returns
  /// The matching [LifecycleEvent], or `null` when the method is not a
  /// callback.
  /// {@endtemplate}
  static LifecycleEvent? _eventOf(Method method) {
    if (method.hasDirectAnnotation<PrePersist>()) return LifecycleEvent.prePersist;
    if (method.hasDirectAnnotation<PostPersist>()) return LifecycleEvent.postPersist;
    if (method.hasDirectAnnotation<PreUpdate>()) return LifecycleEvent.preUpdate;
    if (method.hasDirectAnnotation<PostUpdate>()) return LifecycleEvent.postUpdate;
    if (method.hasDirectAnnotation<PreRemove>()) return LifecycleEvent.preRemove;
    if (method.hasDirectAnnotation<PostRemove>()) return LifecycleEvent.postRemove;
    if (method.hasDirectAnnotation<PostLoad>()) return LifecycleEvent.postLoad;
    return null;
  }

  /// {@template jetleaf_entity_lifecycle_invoke_method}
  /// Invokes one callback [method] on [target], passing [entity] when the
  /// method declares a parameter.
  ///
  /// ### Parameters
  /// - [method]: the callback to run.
  /// - [target]: the instance the method belongs to, either the entity or a
  ///   listener.
  /// - [entity]: the entity passed to one-parameter callbacks.
  ///
  /// ### Behavior
  /// A method with no parameters is called with none; otherwise it receives
  /// [entity] as its only positional argument.
  /// {@endtemplate}
  static void _invoke(Method method, Object target, Object entity) {
    final parameters = method.getParameters().toList(growable: false);
    if (parameters.isEmpty) {
      method.invoke(target);
      return;
    }

    method.invoke(target, null, [entity]);
  }
}

/// {@template jetleaf_entity_index}
/// Immutable metadata descriptor representing a **physical database index**
/// declared on an `@Entity` via `@Index` or `@Indexes`.
///
/// ### Usage Example
/// ```dart
/// const index = EntityIndex(
///   name: 'idx_users_email',
///   columnList: 'email',
///   unique: true,
/// );
/// print(index.getName()); // "idx_users_email"
/// print(index.isUnique()); // true
/// ```
///
/// ### See Also
/// - `Index`
/// - `Indexes`
/// - [EntityMetadata]
/// {@endtemplate}
final class EntityIndex with EqualsAndHashCode {
  /// {@template jetleaf_entity_index_class}
  /// Reflective [Class] handle for [EntityIndex].
  ///
  /// It names the descriptor for framework code that registers or resolves
  /// metadata through a [Class] rather than a Dart [Type]. The handle holds no
  /// instance state, so it is shared rather than created per index.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  static final Class<EntityIndex> CLASS = Class<EntityIndex>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_index_name_field}
  /// The resolved physical index name stored by this descriptor.
  ///
  /// It is the explicit name from `@Index`/`@Indexes` when one was declared, or
  /// the derived `idx_{table}_{columns}` name computed by
  /// `Index.getEffectiveName` otherwise. [getName] exposes it; the value is
  /// never null.
  ///
  /// ### See Also
  /// - [getName]
  /// {@endtemplate}
  final String _name;

  /// {@template jetleaf_entity_index_column_list_field}
  /// The comma-separated column specification of the index.
  ///
  /// It mirrors the `columnList` of the source `@Index` annotation, for
  /// example `'last_name, first_name DESC'`, and is returned unchanged by
  /// [getColumnList]. Parsing the specification is left to the dialect that
  /// emits the DDL.
  ///
  /// ### See Also
  /// - [getColumnList]
  /// {@endtemplate}
  final String _columnList;

  /// {@template jetleaf_entity_index_unique_field}
  /// Whether the index enforces a `UNIQUE` constraint.
  ///
  /// Defaults to `false` when the annotation does not request uniqueness.
  /// [isUnique] exposes it to schema generation.
  ///
  /// ### See Also
  /// - [isUnique]
  /// {@endtemplate}
  final bool _unique;

  /// {@template jetleaf_entity_index_options_field}
  /// Extra dialect-specific index options, such as MongoDB's `sparse`,
  /// `expireAfterSeconds` or text weights.
  ///
  /// SQL dialects ignore them. The map is unmodifiable and read through
  /// [getOptions].
  /// {@endtemplate}
  final Map<String, Object?> _options;

  /// {@template jetleaf_entity_index_constructor}
  /// Creates an immutable index descriptor.
  ///
  /// Instances are normally produced by `EntityMetadataBuilder` from
  /// `@Index`/`@Indexes` declarations, but the constructor is public so tests
  /// and custom metadata sources can build one directly.
  ///
  /// ### Parameters
  /// - [name]: the physical index name. Required and non-null.
  /// - [columnList]: the comma-separated column specification. Required.
  /// - [unique]: whether the index enforces uniqueness. Defaults to `false`.
  /// - [options]: dialect-specific options; copied to an unmodifiable map.
  ///
  /// ### Example
  /// ```dart
  /// const index = EntityIndex(
  ///   name: 'idx_users_email',
  ///   columnList: 'email',
  ///   unique: true,
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  const EntityIndex({
    required String name,
    required String columnList,
    bool unique = false,
    Map<String, Object?> options = const {},
  })  : _name = name,
        _columnList = columnList,
        _unique = unique,
        _options = options;

  /// {@template jetleaf_entity_index_get_name}
  /// Returns the resolved physical index name.
  ///
  /// The name is already resolved at construction, so callers receive the
  /// exact identifier a dialect should use in `CREATE INDEX` statements.
  ///
  /// ### Returns
  /// The non-null index name.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  String getName() => _name;

  /// {@template jetleaf_entity_index_get_column_list}
  /// Returns the comma-separated column specification of the index.
  ///
  /// The string is the raw annotation value, including any ordering keywords
  /// such as `DESC`; it is not split or normalized here.
  ///
  /// ### Returns
  /// The non-null column specification.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  String getColumnList() => _columnList;

  /// {@template jetleaf_entity_index_is_unique}
  /// Returns whether the index enforces a `UNIQUE` constraint.
  ///
  /// ### Returns
  /// `true` when the source annotation declared `unique: true`; otherwise
  /// `false`.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  bool isUnique() => _unique;

  /// {@template jetleaf_entity_index_get_options}
  /// Returns the dialect-specific index options.
  ///
  /// ### Returns
  /// An unmodifiable map; empty when no options were supplied.
  /// {@endtemplate}
  Map<String, Object?> getOptions() => Map.unmodifiable(_options);

  @override
  List<Object?> equalizedProperties() => [_name, _columnList, _unique, _options];
}

/// {@template jetleaf_entity_metadata}
/// Complete, immutable reflective descriptor for a persistent `@Entity` class
/// of type [T].
///
/// Built once per entity type by `EntityMetadataBuilder` and cached in
/// `EntityMetadataRegistry`. Provides dialects, schema generators, row mappers,
/// and repository executors with uniform access to table coordinates, column
/// mappings, relationships, indexes, and reflective field accessors.
///
/// ### Features
/// - Resolves primary key ([getIdColumn]), optimistic lock version
///   ([getVersionColumn]), and auditing columns ([getCreatedDateColumn],
///   [getLastModifiedDateColumn], [getCreatedByColumn],
///   [getLastModifiedByColumn]).
/// - Pre-computes insertable ([getInsertColumns]), updatable
///   ([getUpdateColumns]), and selectable ([getSelectColumns]) column lists.
/// - Instantiates new entities via [newInstance] and reads/writes attributes
///   reflectively via [readAttribute] and [writeAttribute].
///
/// ### See Also
/// - [ColumnMetadata]
/// - [RelationshipMetadata]
/// - [EntityIndex]
/// - `EntityMetadataBuilder`
/// - `EntityMetadataRegistry`
/// {@endtemplate}
@Generic(EntityMetadata)
final class EntityMetadata<T> with EqualsAndHashCode {
  /// {@template jetleaf_entity_metadata_class}
  /// Reflective [Class] handle for [EntityMetadata].
  ///
  /// It is the [Class] descriptor used when metadata is registered or looked
  /// up through generic APIs that work with [Class] rather than a concrete
  /// entity [Type]. The handle is stateless and shared.
  ///
  /// ### See Also
  /// - [EntityMetadata]
  /// {@endtemplate}
  static final Class<EntityMetadata> CLASS = Class<EntityMetadata>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_metadata_entity_class_field}
  /// The reflective [Class] handle of the mapped entity type [T].
  ///
  /// It is retained so [newInstance] can construct entities and so callers can
  /// inspect the entity class reflectively. [getEntityClass] exposes it.
  ///
  /// ### See Also
  /// - [getEntityClass]
  /// - [newInstance]
  /// {@endtemplate}
  final Class<T> _entityClass;

  /// {@template jetleaf_entity_metadata_entity_type_field}
  /// The Dart runtime [Type] of the mapped entity.
  ///
  /// Unlike [_entityClass], which is a reflective descriptor, this is the plain
  /// [Type] value used as a registry key and as part of equality. It is what
  /// [getEntityType] returns and what `EntityMetadataRegistry` indexes on.
  ///
  /// ### See Also
  /// - [getEntityType]
  /// {@endtemplate}
  final Type _entityType;

  /// {@template jetleaf_entity_metadata_simple_name_field}
  /// The unqualified simple name of the entity class.
  ///
  /// It is used in diagnostics such as the error raised by [writeAttribute]
  /// when a property is not mapped, and it is the input from which the builder
  /// derives a default table name. [getSimpleName] exposes it.
  ///
  /// ### See Also
  /// - [getSimpleName]
  /// {@endtemplate}
  final String _simpleName;

  /// {@template jetleaf_entity_metadata_table_name_field}
  /// The physical table or collection name.
  ///
  /// It is resolved by the builder from `@Table`, `@Entity` or the naming
  /// strategy, without catalog or schema. [getTableName] exposes it and
  /// [getQualifiedTableName] composes the qualified form.
  ///
  /// ### See Also
  /// - [getTableName]
  /// - [getQualifiedTableName]
  /// {@endtemplate}
  final String _tableName;

  /// {@template jetleaf_entity_metadata_catalog_field}
  /// The optional database catalog qualifier.
  ///
  /// It is `null` unless `@Table(catalog: ...)` declared one. [getCatalog]
  /// exposes it and [getQualifiedTableName] prefixes it when present.
  ///
  /// ### See Also
  /// - [getCatalog]
  /// {@endtemplate}
  final String? _catalog;

  /// {@template jetleaf_entity_metadata_schema_field}
  /// The optional database schema qualifier.
  ///
  /// It is `null` unless `@Table(schema: ...)` declared one. [getSchema]
  /// exposes it and [getQualifiedTableName] inserts it when present.
  ///
  /// ### See Also
  /// - [getSchema]
  /// {@endtemplate}
  final String? _schema;

  /// {@template jetleaf_entity_metadata_columns_field}
  /// The immutable list of mapped column descriptors.
  ///
  /// The constructor copies the supplied list with `List.unmodifiable`, so
  /// later changes to the builder's list cannot leak into the metadata.
  /// [getColumns] exposes the same instance.
  ///
  /// ### See Also
  /// - [getColumns]
  /// {@endtemplate}
  final List<ColumnMetadata> _columns;

  /// {@template jetleaf_entity_metadata_relationships_field}
  /// The immutable list of mapped association descriptors.
  ///
  /// Stored via `List.unmodifiable`; relationship properties are deliberately
  /// kept separate from [_columns] and [_fields]. [getRelationships] exposes
  /// the same instance.
  ///
  /// ### See Also
  /// - [getRelationships]
  /// {@endtemplate}
  final List<RelationshipMetadata> _relationships;

  /// {@template jetleaf_entity_metadata_relationship_columns_field}
  /// Foreign-key columns backing owning to-one associations.
  ///
  /// They are kept separate from [_columns] because they are not entity
  /// properties: their values come from the association target's identifier,
  /// not from a scalar field. Schema generation and the write path append them
  /// after the mapped columns in declaration order.
  /// {@endtemplate}
  final List<RelationshipColumnMetadata> _relationshipColumns;

  /// {@template jetleaf_entity_metadata_indexes_field}
  /// The immutable list of declared index descriptors.
  ///
  /// Stored via `List.unmodifiable`. [getIndexes] exposes the same instance.
  ///
  /// ### See Also
  /// - [getIndexes]
  /// {@endtemplate}
  final List<EntityIndex> _indexes;

  /// {@template jetleaf_entity_metadata_fields_field}
  /// The immutable map of reflective [Field] handles keyed by property name.
  ///
  /// Only fields that were mapped as columns are present: `@Transient` fields,
  /// static and const fields, and relationship properties are excluded by the
  /// builder. [readAttribute] and [writeAttribute] resolve properties through
  /// this map, so an absent key means the property cannot be accessed
  /// reflectively. [getFields] exposes the same instance.
  ///
  /// ### See Also
  /// - [getFields]
  /// - [readAttribute]
  /// - [writeAttribute]
  /// {@endtemplate}
  final Map<String, Field> _fields;

  /// {@template jetleaf_entity_metadata_embedded_id_property_field}
  /// The Dart property that holds an `@EmbeddedId` composite key, or `null`.
  ///
  /// When set, [getIdColumn] returns `null` and [getEmbeddedIdColumns] exposes
  /// the key columns instead.
  /// {@endtemplate}
  final String? _embeddedIdProperty;

  /// {@template jetleaf_entity_metadata_inheritance_strategy_field}
  /// The `@Inheritance` strategy declared on the entity hierarchy, or `null`.
  ///
  /// Recorded for tooling and dialect inspection; no discriminator query engine
  /// is built from it.
  /// {@endtemplate}
  final InheritanceType? _inheritanceStrategy;

  /// {@template jetleaf_entity_metadata_discriminator_column_field}
  /// Physical column storing the concrete entity type in a single-table
  /// hierarchy, or `null` when the entity does not participate in one.
  /// {@endtemplate}
  final String? _discriminatorColumn;

  /// {@template jetleaf_entity_metadata_discriminator_value_field}
  /// Value stored for this entity's concrete type, or `null`.
  /// {@endtemplate}
  final String? _discriminatorValue;

  /// {@template jetleaf_entity_metadata_root_entity_type_field}
  /// Root entity type of the inheritance hierarchy, or `null` when this is the
  /// root or inheritance is not applied.
  /// {@endtemplate}
  final Type? _rootEntityType;

  /// {@template jetleaf_entity_metadata_mapped_superclasses_field}
  /// Simple names of `@MappedSuperclass` types contributing fields, most
  /// derived first.
  /// {@endtemplate}
  final List<String> _mappedSuperclasses;

  /// {@template jetleaf_entity_metadata_named_queries_field}
  /// Named queries declared on the entity, keyed by name.
  /// {@endtemplate}
  final Map<String, String> _namedQueries;

  /// {@template jetleaf_entity_metadata_document_references_field}
  /// Document-reference properties mapped on the entity, keyed by Dart
  /// property name, valued by the referenced entity type.
  ///
  /// A reference is a property annotated with a `DocumentReference`
  /// implementation (for example MongoDB's `@DBRef`). Unlike an association it
  /// is stored as a column holding the target identifier, so it appears in
  /// [getColumns]; this map records which columns are references so dialects
  /// can resolve identifier paths and hydrate the target.
  /// {@endtemplate}
  final Map<String, Type> _documentReferences;

  /// {@template jetleaf_entity_metadata_lazy_document_references_field}
  /// Document-reference properties whose target is resolved lazily.
  ///
  /// A property is lazy when its `DocumentReference` annotation reports
  /// `isLazy() == true`. Reads still install an identifier stub; the set lets a
  /// repository leave it for the generated accessor instead of resolving it
  /// eagerly.
  /// {@endtemplate}
  final Set<String> _lazyDocumentReferences;

  /// {@template jetleaf_entity_metadata_soft_delete_column_field}
  /// The column carrying the soft-delete flag, or `null` when soft delete is
  /// disabled.
  /// {@endtemplate}
  final ColumnMetadata? _softDeleteColumn;

  /// {@template jetleaf_entity_metadata_soft_delete_active_value_field}
  /// The value meaning "not deleted".
  /// {@endtemplate}
  final Object? _softDeleteActiveValue;

  /// {@template jetleaf_entity_metadata_soft_delete_deleted_value_field}
  /// The value written on soft deletion.
  /// {@endtemplate}
  final Object? _softDeleteDeletedValue;

  /// {@template jetleaf_entity_metadata_lifecycle_methods_field}
  /// Lifecycle callback methods declared on the entity, grouped by event.
  /// {@endtemplate}
  final Map<LifecycleEvent, List<Method>> _lifecycleMethods;

  /// {@template jetleaf_entity_metadata_entity_listeners_field}
  /// `@EntityListeners` classes registered on the entity.
  /// {@endtemplate}
  final List<Class<Object>> _entityListeners;

  /// {@template jetleaf_entity_metadata_constructor}
  /// Creates immutable metadata for one entity type.
  ///
  /// Instances are normally built by `EntityMetadataBuilder` and cached by an
  /// `EntityMetadataRegistry`; the constructor is public so tests and custom
  /// registries can construct metadata directly.
  ///
  /// ### Parameters
  /// - [entityClass]: the reflective [Class] handle of [T].
  /// - [entityType]: the runtime [Type] of [T].
  /// - [simpleName]: the unqualified entity class name.
  /// - [tableName]: the physical table or collection name.
  /// - [catalog]: the optional catalog qualifier.
  /// - [schema]: the optional schema qualifier.
  /// - [columns]: the mapped columns; copied to an unmodifiable list.
  /// - [relationships]: the mapped associations; copied to an unmodifiable
  ///   list.
  /// - [relationshipColumns]: foreign-key columns backing owning to-one
  ///   associations; copied to an unmodifiable list.
  /// - [indexes]: the declared indexes; copied to an unmodifiable list.
  /// - [fields]: the reflective field handles by property name; copied to an
  ///   unmodifiable map.
  /// - [embeddedIdProperty]: the Dart property holding an `@EmbeddedId`
  ///   composite key, or `null`.
  /// - [inheritanceStrategy]: the `@Inheritance` strategy, or `null`.
  /// - [discriminatorColumn]: the discriminator column name, or `null`.
  /// - [discriminatorValue]: the value stored for this entity type, or `null`.
  /// - [rootEntityType]: the hierarchy root type, or `null`.
  /// - [mappedSuperclasses]: simple names of contributing mapped superclasses;
  ///   copied to an unmodifiable list.
  /// - [namedQueries]: named query strings keyed by name; copied to an
  ///   unmodifiable map.
  /// - [documentReferences]: document-reference properties keyed by property
  ///   name, valued by the referenced entity type; copied to an unmodifiable
  ///   map.
  /// - [lazyDocumentReferences]: reference properties resolved lazily;
  ///   copied to an unmodifiable set.
  /// - [softDeleteColumn]: the soft-delete flag column, or `null`.
  /// - [softDeleteActiveValue]: the value meaning "not deleted".
  /// - [softDeleteDeletedValue]: the value written on soft deletion.
  /// - [lifecycleMethods]: lifecycle callbacks grouped by event; each event's
  ///   list is copied to an unmodifiable list.
  /// - [entityListeners]: `@EntityListeners` classes; copied to an unmodifiable
  ///   list.
  ///
  /// ### See Also
  /// - [EntityMetadata]
  /// {@endtemplate}
  EntityMetadata({
    required Class<T> entityClass,
    required Type entityType,
    required String simpleName,
    required String tableName,
    String? catalog,
    String? schema,
    required List<ColumnMetadata> columns,
    required List<RelationshipMetadata> relationships,
    List<RelationshipColumnMetadata> relationshipColumns = const [],
    required List<EntityIndex> indexes,
    required Map<String, Field> fields,
    String? embeddedIdProperty,
    InheritanceType? inheritanceStrategy,
    String? discriminatorColumn,
    String? discriminatorValue,
    Type? rootEntityType,
    List<String> mappedSuperclasses = const [],
    Map<String, String> namedQueries = const {},
    Map<String, Type> documentReferences = const {},
    Set<String> lazyDocumentReferences = const {},
    ColumnMetadata? softDeleteColumn,
    Object? softDeleteActiveValue,
    Object? softDeleteDeletedValue,
    Map<LifecycleEvent, List<Method>> lifecycleMethods = const {},
    List<Class<Object>> entityListeners = const [],
  })  : _entityClass = entityClass,
        _entityType = entityType,
        _simpleName = simpleName,
        _tableName = tableName,
        _catalog = catalog,
        _schema = schema,
        _columns = List.unmodifiable(columns),
        _relationships = List.unmodifiable(relationships),
        _relationshipColumns = List.unmodifiable(relationshipColumns),
        _indexes = List.unmodifiable(indexes),
        _fields = Map.unmodifiable(fields),
        _embeddedIdProperty = embeddedIdProperty,
        _inheritanceStrategy = inheritanceStrategy,
        _discriminatorColumn = discriminatorColumn,
        _discriminatorValue = discriminatorValue,
        _rootEntityType = rootEntityType,
        _mappedSuperclasses = List.unmodifiable(mappedSuperclasses),
        _namedQueries = Map.unmodifiable(namedQueries),
        _documentReferences = Map.unmodifiable(documentReferences),
        _lazyDocumentReferences = Set.unmodifiable(lazyDocumentReferences),
        _softDeleteColumn = softDeleteColumn,
        _softDeleteActiveValue = softDeleteActiveValue,
        _softDeleteDeletedValue = softDeleteDeletedValue,
        _lifecycleMethods = Map<LifecycleEvent, List<Method>>.unmodifiable({
          for (final entry in lifecycleMethods.entries)
            entry.key: List<Method>.unmodifiable(entry.value),
        }),
        _entityListeners = List.unmodifiable(entityListeners);

  /// {@template jetleaf_entity_metadata_get_entity_class}
  /// Returns the reflective [Class] handle for the entity type [T].
  ///
  /// Use it when an API needs a [Class] rather than a plain [Type], for example
  /// to construct instances or to read annotations from the entity class.
  ///
  /// ### Returns
  /// The [Class] passed to the constructor; never null.
  ///
  /// ### See Also
  /// - [getEntityType]
  /// - [newInstance]
  /// {@endtemplate}
  Class<T> getEntityClass() => _entityClass;

  /// {@template jetleaf_entity_metadata_get_entity_type}
  /// Returns the Dart runtime [Type] of the entity.
  ///
  /// This is the value registries use as a key and equality uses to compare
  /// metadata. It is the plain [Type], not the reflective [Class] returned by
  /// [getEntityClass].
  ///
  /// ### Returns
  /// The entity [Type]; never null.
  ///
  /// ### See Also
  /// - [getEntityClass]
  /// {@endtemplate}
  Type getEntityType() => _entityType;

  /// {@template jetleaf_entity_metadata_get_simple_name}
  /// Returns the unqualified simple name of the entity class.
  ///
  /// It is the class name without a library or package prefix, as produced by
  /// the reflective class API. Diagnostics use it to identify the entity.
  ///
  /// ### Returns
  /// The simple class name; never null.
  /// {@endtemplate}
  String getSimpleName() => _simpleName;

  /// {@template jetleaf_entity_metadata_get_table_name}
  /// Returns the physical table or collection name.
  ///
  /// This is the unqualified name resolved by the builder; catalog and schema
  /// are not included. Use [getQualifiedTableName] when a statement needs the
  /// fully qualified identifier.
  ///
  /// ### Returns
  /// The table or collection name; never null.
  ///
  /// ### See Also
  /// - [getQualifiedTableName]
  /// {@endtemplate}
  String getTableName() => _tableName;

  /// {@template jetleaf_entity_metadata_get_catalog}
  /// Returns the database catalog qualifier, if configured.
  ///
  /// ### Returns
  /// The catalog declared by `@Table(catalog: ...)`, or `null` when the entity
  /// does not specify one.
  ///
  /// ### See Also
  /// - [getQualifiedTableName]
  /// {@endtemplate}
  String? getCatalog() => _catalog;

  /// {@template jetleaf_entity_metadata_get_schema}
  /// Returns the database schema qualifier, if configured.
  ///
  /// ### Returns
  /// The schema declared by `@Table(schema: ...)`, or `null` when the entity
  /// does not specify one.
  ///
  /// ### See Also
  /// - [getQualifiedTableName]
  /// {@endtemplate}
  String? getSchema() => _schema;

  /// {@template jetleaf_entity_metadata_get_columns}
  /// Returns the immutable list of all mapped [ColumnMetadata] entries.
  ///
  /// The list preserves the order in which the builder walked the entity
  /// fields, starting with the most derived class. It contains no relationship
  /// descriptors, which live in [getRelationships].
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list; never null.
  ///
  /// ### See Also
  /// - [getRelationships]
  /// - [getColumnByProperty]
  /// {@endtemplate}
  List<ColumnMetadata> getColumns() => _columns;

  /// {@template jetleaf_entity_metadata_get_relationships}
  /// Returns the immutable list of all mapped [RelationshipMetadata] entries.
  ///
  /// Each entry describes one association property, in builder walk order.
  /// Relationship properties are not part of [getColumns] or [getFields].
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list; never null.
  ///
  /// ### See Also
  /// - [getRelationshipByProperty]
  /// {@endtemplate}
  List<RelationshipMetadata> getRelationships() => _relationships;

  /// {@template jetleaf_entity_metadata_get_relationship_columns}
  /// Returns the foreign-key columns backing owning to-one associations.
  ///
  /// The list follows relationship declaration order. Each entry names the
  /// association property and target type; the physical column name and type
  /// are resolved by consumers through
  /// [RelationshipColumnMetadata.resolveName] and the target entity's id
  /// column.
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list; never null.
  ///
  /// ### See Also
  /// - [RelationshipColumnMetadata]
  /// {@endtemplate}
  List<RelationshipColumnMetadata> getRelationshipColumns() => _relationshipColumns;

  /// {@template jetleaf_entity_metadata_get_indexes}
  /// Returns the immutable list of all declared [EntityIndex] entries.
  ///
  /// It holds the single `@Index` declaration first, followed by the entries
  /// of `@Indexes`, in declaration order.
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list; never null.
  /// {@endtemplate}
  List<EntityIndex> getIndexes() => _indexes;

  /// {@template jetleaf_entity_metadata_get_fields}
  /// Returns the immutable map of reflective [Field] handles by property name.
  ///
  /// Only column-mapped properties are present; transient fields, static and
  /// const fields, and relationship properties are absent. The map is the
  /// backing store for [readAttribute] and [writeAttribute].
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty map; never null.
  ///
  /// ### See Also
  /// - [readAttribute]
  /// - [writeAttribute]
  /// {@endtemplate}
  Map<String, Field> getFields() => _fields;

  /// {@template jetleaf_entity_metadata_get_id_column}
  /// Returns the primary key (`@Id`) [ColumnMetadata], or `null` if none.
  ///
  /// It scans [getColumns] in order and returns the first column whose
  /// [ColumnMetadata.isId] is `true`. A well-formed entity has exactly one id
  /// column, enforced by the builder, so the first match is the identifier.
  ///
  /// ### Returns
  /// The id column, or `null` when the metadata has no id column (for example
  /// hand-built metadata).
  ///
  /// ### See Also
  /// - [getVersionColumn]
  /// {@endtemplate}
  ColumnMetadata? getIdColumn() {
    for (final column in _columns) {
      if (column.isId() && !column.isEmbeddedId()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_has_embedded_id}
  /// Whether the entity declares an `@EmbeddedId` composite key.
  ///
  /// ### Returns
  /// `true` when [getEmbeddedIdProperty] is set, in which case [getIdColumn]
  /// is `null`.
  ///
  /// ### See Also
  /// - [getEmbeddedId]
  /// - [getEmbeddedIdColumns]
  /// {@endtemplate}
  bool hasEmbeddedId() => _embeddedIdProperty != null;

  /// {@template jetleaf_entity_metadata_get_embedded_id_property}
  /// Returns the Dart property holding the embedded identifier, or `null`.
  /// {@endtemplate}
  String? getEmbeddedIdProperty() => _embeddedIdProperty;

  /// {@template jetleaf_entity_metadata_get_embedded_id_columns}
  /// Returns the columns that compose the `@EmbeddedId` key, in mapping order.
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list; empty when the entity has no
  /// embedded identifier.
  /// {@endtemplate}
  List<ColumnMetadata> getEmbeddedIdColumns() =>
      List.unmodifiable(_columns.where((column) => column.isEmbeddedId()));

  /// {@template jetleaf_entity_metadata_get_embedded_id}
  /// Returns the composite identifier descriptor, or `null`.
  ///
  /// This is the composite counterpart of [getIdColumn]: because an embedded id
  /// spans several columns there is no single id column, so the whole key is
  /// returned as the list from [getEmbeddedIdColumns].
  /// {@endtemplate}
  List<ColumnMetadata>? getEmbeddedId() => hasEmbeddedId() ? getEmbeddedIdColumns() : null;

  /// {@template jetleaf_entity_metadata_get_inheritance_strategy}
  /// Returns the `@Inheritance` strategy recorded for the entity, or `null`.
  /// {@endtemplate}
  InheritanceType? getInheritanceStrategy() => _inheritanceStrategy;

  /// {@template jetleaf_entity_metadata_get_discriminator_column}
  /// Returns the discriminator column name, or `null`.
  /// {@endtemplate}
  String? getDiscriminatorColumn() => _discriminatorColumn;

  /// {@template jetleaf_entity_metadata_get_discriminator_value}
  /// Returns the discriminator value for this entity, or `null`.
  /// {@endtemplate}
  String? getDiscriminatorValue() => _discriminatorValue;

  /// {@template jetleaf_entity_metadata_get_root_entity_type}
  /// Returns the hierarchy root type, or `null` when this is the root or the
  /// entity has no inheritance.
  /// {@endtemplate}
  Type? getRootEntityType() => _rootEntityType;

  /// {@template jetleaf_entity_metadata_get_mapped_superclasses}
  /// Returns the simple names of `@MappedSuperclass` types that contributed
  /// mapped fields.
  /// {@endtemplate}
  List<String> getMappedSuperclasses() => _mappedSuperclasses;

  /// {@template jetleaf_entity_metadata_get_named_queries}
  /// Returns every named query declared on the entity, keyed by name.
  /// {@endtemplate}
  Map<String, String> getNamedQueries() => _namedQueries;

  /// {@template jetleaf_entity_metadata_get_named_query}
  /// Returns the named query registered under [name], or `null`.
  /// {@endtemplate}
  String? getNamedQuery(String name) => _namedQueries[name];

  /// {@template jetleaf_entity_metadata_get_document_references}
  /// Returns the document-reference properties mapped on the entity.
  ///
  /// Each entry maps a Dart property to the type of the referenced entity. The
  /// property is stored as a reference column holding the target identifier,
  /// so a dialect can resolve `property` (and `property.id`) to that column and
  /// a mapper can rebuild an identifier-only stub on read.
  ///
  /// ### Returns
  /// An unmodifiable map; empty when the entity declares no references.
  ///
  /// ### See Also
  /// - [isDocumentReference]
  /// - [getDocumentReferenceTarget]
  /// {@endtemplate}
  Map<String, Type> getDocumentReferences() => _documentReferences;

  /// {@template jetleaf_entity_metadata_is_document_reference}
  /// Whether [property] is a mapped document reference.
  ///
  /// ### Parameters
  /// - [property]: the Dart property name.
  ///
  /// ### Returns
  /// `true` when the builder recorded a reference for [property].
  /// {@endtemplate}
  bool isDocumentReference(String property) => _documentReferences.containsKey(property);

  /// {@template jetleaf_entity_metadata_get_document_reference_target}
  /// Returns the referenced entity type of [property], or `null`.
  ///
  /// ### Parameters
  /// - [property]: the Dart property name.
  /// {@endtemplate}
  Type? getDocumentReferenceTarget(String property) => _documentReferences[property];

  /// {@template jetleaf_entity_metadata_is_lazy_document_reference}
  /// Whether [property] is a document reference resolved lazily.
  ///
  /// A lazy reference keeps the identifier stub installed by the read and is
  /// loaded through its generated accessor. An eager reference is resolved by
  /// the repository after mapping.
  ///
  /// ### Parameters
  /// - [property]: the Dart property name.
  ///
  /// ### Returns
  /// `true` when the annotation declared `isLazy() == true`.
  /// {@endtemplate}
  bool isLazyDocumentReference(String property) => _lazyDocumentReferences.contains(property);

  /// {@template jetleaf_entity_metadata_is_soft_delete_enabled}
  /// Whether soft deletion is enabled for the entity.
  ///
  /// ### Returns
  /// `true` when a `@SoftDelete` column was resolved, otherwise `false`.
  /// {@endtemplate}
  bool isSoftDeleteEnabled() => _softDeleteColumn != null;

  /// {@template jetleaf_entity_metadata_get_soft_delete_column}
  /// Returns the soft-delete flag column, or `null`.
  /// {@endtemplate}
  ColumnMetadata? getSoftDeleteColumn() => _softDeleteColumn;

  /// {@template jetleaf_entity_metadata_get_soft_delete_active_value}
  /// Returns the value that marks a row as active, or `null`.
  /// {@endtemplate}
  Object? getSoftDeleteActiveValue() => _softDeleteActiveValue;

  /// {@template jetleaf_entity_metadata_get_soft_delete_deleted_value}
  /// Returns the value written when a row is soft deleted, or `null`.
  /// {@endtemplate}
  Object? getSoftDeleteDeletedValue() => _softDeleteDeletedValue;

  /// {@template jetleaf_entity_metadata_get_lifecycle_methods}
  /// Returns the entity's own callback methods for [event].
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list.
  /// {@endtemplate}
  List<Method> getLifecycleMethods(LifecycleEvent event) =>
      _lifecycleMethods[event] ?? const <Method>[];

  /// {@template jetleaf_entity_metadata_get_entity_listeners}
  /// Returns the `@EntityListeners` classes registered on the entity.
  /// {@endtemplate}
  List<Class<Object>> getEntityListeners() => _entityListeners;

  /// {@template jetleaf_entity_metadata_get_version_column}
  /// Returns the optimistic lock version (`@DataVersion`) [ColumnMetadata],
  /// or `null` if none.
  ///
  /// The version column backs optimistic concurrency control: updates and
  /// deletes predicate on its current value and increment it. The scan returns
  /// the first column whose [ColumnMetadata.isVersion] is `true`.
  ///
  /// ### Returns
  /// The version column, or `null` when the entity is not versioned.
  ///
  /// ### See Also
  /// - [getIdColumn]
  /// {@endtemplate}
  ColumnMetadata? getVersionColumn() {
    for (final column in _columns) {
      if (column.isVersion()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_created_date_column}
  /// Returns the `@CreatedDate` [ColumnMetadata], or `null` if none.
  ///
  /// The auditing layer writes the creation timestamp into this column on
  /// insert. The scan returns the first column whose
  /// [ColumnMetadata.isCreatedDate] is `true`.
  ///
  /// ### Returns
  /// The created-date column, or `null` when auditing is not configured.
  ///
  /// ### See Also
  /// - [getLastModifiedDateColumn]
  /// {@endtemplate}
  ColumnMetadata? getCreatedDateColumn() {
    for (final column in _columns) {
      if (column.isCreatedDate()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_last_modified_date_column}
  /// Returns the `@LastModifiedDate` [ColumnMetadata], or `null` if none.
  ///
  /// The auditing layer refreshes this timestamp on insert and on every
  /// update. The scan returns the first column whose
  /// [ColumnMetadata.isLastModifiedDate] is `true`.
  ///
  /// ### Returns
  /// The last-modified-date column, or `null` when auditing is not configured.
  ///
  /// ### See Also
  /// - [getCreatedDateColumn]
  /// {@endtemplate}
  ColumnMetadata? getLastModifiedDateColumn() {
    for (final column in _columns) {
      if (column.isLastModifiedDate()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_created_by_column}
  /// Returns the `@CreatedBy` [ColumnMetadata], or `null` if none.
  ///
  /// The auditing layer stores the creator principal in this column on insert.
  /// The scan returns the first column whose [ColumnMetadata.isCreatedBy] is
  /// `true`.
  ///
  /// ### Returns
  /// The created-by column, or `null` when auditing is not configured.
  ///
  /// ### See Also
  /// - [getLastModifiedByColumn]
  /// {@endtemplate}
  ColumnMetadata? getCreatedByColumn() {
    for (final column in _columns) {
      if (column.isCreatedBy()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_last_modified_by_column}
  /// Returns the `@LastModifiedBy` [ColumnMetadata], or `null` if none.
  ///
  /// The auditing layer stores the last modifier principal in this column on
  /// insert and update. The scan returns the first column whose
  /// [ColumnMetadata.isLastModifiedBy] is `true`.
  ///
  /// ### Returns
  /// The last-modified-by column, or `null` when auditing is not configured.
  ///
  /// ### See Also
  /// - [getCreatedByColumn]
  /// {@endtemplate}
  ColumnMetadata? getLastModifiedByColumn() {
    for (final column in _columns) {
      if (column.isLastModifiedBy()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_insert_columns}
  /// Returns the ordered columns that participate in `INSERT` statements.
  ///
  /// A column is included when [ColumnMetadata.isInsertable] is `true`, except
  /// an id column whose value the database generates
  /// ([ColumnMetadata.isDatabaseGenerated]). Version and auditing columns are
  /// kept when insertable, because their values are written on insert.
  ///
  /// ### Returns
  /// A new, mutable list in [getColumns] order. Mutating it does not affect the
  /// metadata.
  ///
  /// ### See Also
  /// - [getUpdateColumns]
  /// {@endtemplate}
  List<ColumnMetadata> getInsertColumns() {
    final result = <ColumnMetadata>[];
    for (final column in _columns) {
      if (!column.isInsertable()) continue;
      if (column.isId() && column.isDatabaseGenerated()) continue;
      result.add(column);
    }
    return result;
  }

  /// {@template jetleaf_entity_metadata_get_update_columns}
  /// Returns the ordered columns that participate in `UPDATE` statements.
  ///
  /// A column is included when [ColumnMetadata.isUpdatable] is `true` and it
  /// is not the id column. The optimistic lock version column is included: the
  /// update must write its incremented value, while the predicate compares the
  /// previous one.
  ///
  /// ### Returns
  /// A new, mutable list in [getColumns] order. Mutating it does not affect the
  /// metadata.
  ///
  /// ### See Also
  /// - [getInsertColumns]
  /// {@endtemplate}
  List<ColumnMetadata> getUpdateColumns() {
    final result = <ColumnMetadata>[];
    for (final column in _columns) {
      if (!column.isUpdatable()) continue;
      if (column.isId()) continue;
      result.add(column);
    }
    return result;
  }

  /// {@template jetleaf_entity_metadata_get_select_columns}
  /// Returns all columns eligible for `SELECT` projections.
  ///
  /// Every mapped column can be selected, so this returns the same immutable
  /// list as [getColumns] rather than filtering or copying.
  ///
  /// ### Returns
  /// The unmodifiable column list; never null.
  ///
  /// ### See Also
  /// - [getColumns]
  /// {@endtemplate}
  List<ColumnMetadata> getSelectColumns() => _columns;

  /// {@template jetleaf_entity_metadata_get_column_by_property}
  /// Looks up a [ColumnMetadata] by its Dart entity property name.
  ///
  /// The comparison is exact and case-sensitive, and the first matching column
  /// wins. Use [getColumnByName] to match the physical column name instead.
  ///
  /// ### Parameters
  /// - [property]: the Dart field name recorded on the column.
  ///
  /// ### Returns
  /// The matching column, or `null` when no column maps that property.
  ///
  /// ### See Also
  /// - [columnByProperty]
  /// - [getColumnByName]
  /// {@endtemplate}
  ColumnMetadata? getColumnByProperty(String property) {
    for (final column in _columns) {
      if (column.getProperty() == property) {
        return column;
      }
    }

    // Embedded identifiers and other generated predicates may address a
    // column by its physical name; fall back to it so those paths resolve.
    for (final column in _columns) {
      if (column.getName() == property) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_column_by_property}
  /// Alias of [getColumnByProperty].
  ///
  /// It exists for call sites that read more naturally without the `get`
  /// prefix; the lookup semantics, including case sensitivity and the `null`
  /// result, are identical.
  ///
  /// ### Parameters
  /// - [property]: the Dart field name recorded on the column.
  ///
  /// ### Returns
  /// The matching column, or `null` when none maps the property.
  ///
  /// ### See Also
  /// - [getColumnByProperty]
  /// {@endtemplate}
  ColumnMetadata? columnByProperty(String property) => getColumnByProperty(property);

  /// {@template jetleaf_entity_metadata_get_column_by_name}
  /// Looks up a [ColumnMetadata] by its physical column name.
  ///
  /// The comparison is case-insensitive: both the requested name and each
  /// column name are lower-cased before matching, and the first match wins.
  /// This suits dialect code that receives identifiers with varying casing.
  ///
  /// ### Parameters
  /// - [name]: the physical column or document key name.
  ///
  /// ### Returns
  /// The matching column, or `null` when no column has that name.
  ///
  /// ### See Also
  /// - [columnByName]
  /// - [getColumnByProperty]
  /// {@endtemplate}
  ColumnMetadata? getColumnByName(String name) {
    final lower = name.toLowerCase();
    for (final column in _columns) {
      if (column.getName().toLowerCase() == lower) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_column_by_name}
  /// Alias of [getColumnByName].
  ///
  /// It delegates directly, so the case-insensitive, first-match behaviour is
  /// unchanged.
  ///
  /// ### Parameters
  /// - [name]: the physical column or document key name.
  ///
  /// ### Returns
  /// The matching column, or `null` when none has that name.
  ///
  /// ### See Also
  /// - [getColumnByName]
  /// {@endtemplate}
  ColumnMetadata? columnByName(String name) => getColumnByName(name);

  /// {@template jetleaf_entity_metadata_get_relationship_by_property}
  /// Looks up a [RelationshipMetadata] by its Dart entity property name.
  ///
  /// The comparison is exact and case-sensitive, and the first matching
  /// association wins. Relationship properties are not part of [getColumns],
  /// so this is the way to resolve them.
  ///
  /// ### Parameters
  /// - [property]: the Dart field name of the association.
  ///
  /// ### Returns
  /// The matching relationship, or `null` when no association maps it.
  ///
  /// ### See Also
  /// - [relationshipByProperty]
  /// - [getRelationships]
  /// {@endtemplate}
  RelationshipMetadata? getRelationshipByProperty(String property) {
    for (final relationship in _relationships) {
      if (relationship.getProperty() == property) {
        return relationship;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_relationship_by_property}
  /// Alias of [getRelationshipByProperty].
  ///
  /// It delegates directly; matching stays exact, case-sensitive and
  /// first-match.
  ///
  /// ### Parameters
  /// - [property]: the Dart field name of the association.
  ///
  /// ### Returns
  /// The matching relationship, or `null` when none maps it.
  ///
  /// ### See Also
  /// - [getRelationshipByProperty]
  /// {@endtemplate}
  RelationshipMetadata? relationshipByProperty(String property) => getRelationshipByProperty(property);

  /// {@template jetleaf_entity_metadata_get_qualified_table_name}
  /// Returns the qualified table name.
  ///
  /// Qualifiers are prepended in catalog-then-schema order, each followed by a
  /// dot, so the result is `catalog.schema.table` when both are present,
  /// `schema.table` or `catalog.table` when only one is, and the bare table
  /// name otherwise.
  ///
  /// ### Returns
  /// The composed identifier; never null.
  ///
  /// ### Notes
  /// The check is for `null` only. An empty-string catalog or schema still
  /// contributes its dot to the result.
  ///
  /// ### See Also
  /// - [getTableName]
  /// - [getCatalog]
  /// - [getSchema]
  /// {@endtemplate}
  String getQualifiedTableName() {
    final buffer = StringBuffer();
    if (_catalog != null) {
      buffer.write('$_catalog.');
    }
    if (_schema != null) {
      buffer.write('$_schema.');
    }
    buffer.write(_tableName);
    return buffer.toString();
  }

  /// {@template jetleaf_entity_metadata_create_slice}
  /// Builds a [Slice] whose element type is this metadata's entity type.
  ///
  /// Repository proxies resolve entities through `dynamic`, so they cannot
  /// name [T] when constructing a paging result. Running the construction here,
  /// where [T] is reified on the receiver, produces a genuinely typed
  /// `Slice<T>` instead of `Slice<dynamic>`.
  ///
  /// ### Parameters
  /// - [content]: the mapped elements of the slice.
  /// - [pageable]: the request that produced them.
  /// - [hasNext]: whether a following slice exists.
  ///
  /// ### Returns
  /// A [SimpleSlice] of [T].
  /// {@endtemplate}
  Slice<T> createSlice(List<Object?> content, Pageable pageable, {required bool hasNext}) {
    try {
      return SimpleSlice<T>(content.cast<T>().toList(growable: false), pageable, hasNext: hasNext);
    } on TypeError catch (error) {
      throw EntityMappingException(
        'Cannot build a Slice<$T> from ${content.length} element(s): $error',
        entityType: T,
      );
    }
  }

  /// {@template jetleaf_entity_metadata_create_page}
  /// Builds a [Page] whose element type is this metadata's entity type.
  ///
  /// The typed counterpart of [createSlice], used when the proxy has a
  /// dataset-wide total but only a `dynamic` handle on the metadata.
  ///
  /// ### Parameters
  /// - [content]: the mapped elements of the page.
  /// - [pageable]: the request that produced them.
  /// - [total]: the total number of matching elements.
  ///
  /// ### Returns
  /// A [SimplePage] of [T].
  /// {@endtemplate}
  Page<T> createPage(List<Object?> content, Pageable pageable, int total) {
    try {
      return SimplePage<T>(content.cast<T>().toList(growable: false), pageable, total);
    } on TypeError catch (error) {
      throw EntityMappingException(
        'Cannot build a Page<$T> from ${content.length} element(s): $error',
        entityType: T,
      );
    }
  }

  /// {@template jetleaf_entity_metadata_new_instance}
  /// Instantiates a new entity using its default zero-argument constructor.
  ///
  /// Row mappers call it to create the empty instance they then populate with
  /// [writeAttribute]. Because it relies on a no-argument constructor, an
  /// entity without one cannot be hydrated; the failure surfaces from the
  /// reflective [Class.newInstance] call.
  ///
  /// ### Returns
  /// A fresh instance of [T].
  ///
  /// ### See Also
  /// - [writeAttribute]
  /// - [getEntityClass]
  /// {@endtemplate}
  T newInstance() => _entityClass.newInstance();

  /// {@template jetleaf_entity_metadata_read_attribute}
  /// Reads the value of [property] from [instance].
  ///
  /// The property is resolved through the reflective field map produced at
  /// build time and its value is read reflectively.
  ///
  /// ### Parameters
  /// - [instance]: the entity to read from.
  /// - [property]: the Dart field name.
  ///
  /// ### Returns
  /// The field value, or `null` when the property is not mapped or its value
  /// is `null`. The two cases are not distinguished, so check [getFields] when
  /// you need to know whether a property exists.
  ///
  /// ### See Also
  /// - [writeAttribute]
  /// - [getFields]
  /// {@endtemplate}
  Object? readAttribute(T instance, String property) {
    Object? current = instance;
    final segments = property.split('.');
    for (var i = 0; i < segments.length; i++) {
      if (current == null) return null;
      final path = segments.take(i + 1).join('.');
      final field = _fields[path];
      if (field == null) return null;
      current = field.getValue(current);
    }
    return current;
  }

  /// {@template jetleaf_entity_metadata_write_attribute}
  /// Writes [value] to [property] on [instance].
  ///
  /// It is the counterpart of [readAttribute] used when hydrating an entity
  /// from a row or document.
  ///
  /// ### Parameters
  /// - [instance]: the entity to mutate.
  /// - [property]: the Dart field name.
  /// - [value]: the value to assign; `null` is allowed for nullable fields.
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when [property] is not mapped on the entity.
  /// - Whatever the reflective field setter throws when [value] is not
  ///   assignable to the field type.
  ///
  /// ### See Also
  /// - [readAttribute]
  /// - [getFields]
  /// {@endtemplate}
  void writeAttribute(T instance, String property, Object? value) {
    Object? current = instance;
    final segments = property.split('.');
    for (var i = 0; i < segments.length - 1; i++) {
      final path = segments.take(i + 1).join('.');
      final field = _fields[path];
      if (field == null) {
        throw IllegalArgumentException('Property "$path" is not mapped on $_simpleName');
      }

      var child = field.getValue(current);
      if (child == null) {
        child = _instantiate(field.getType());
        field.setValue(current, child);
      }
      current = child;
    }

    final field = _fields[property];
    if (field == null) {
      throw IllegalArgumentException('Property "$property" is not mapped on $_simpleName');
    }
    field.setValue(current, value);
  }

  /// {@template jetleaf_entity_metadata_instantiate}
  /// Creates an instance of [type] for an intermediate embedded object.
  ///
  /// It first asks the runtime registry for the declared type and falls back to
  /// a by-name lookup with nullable markers stripped, so `Address?` still
  /// resolves to `Address`.
  ///
  /// ### Parameters
  /// - [type]: the declared type of the embedded object.
  ///
  /// ### Returns
  /// A fresh instance, or `null` when construction returns none.
  ///
  /// ### Throws
  /// Propagates the error raised by the by-name fallback when the type is not
  /// a known class.
  /// {@endtemplate}
  Object? _instantiate(Type type) {
    try {
      return Class.forType<dynamic>(type).newInstance();
    } on Object {
      final name = type.toString().replaceAll('?', '').trim();
      return Class.forName<dynamic>(name).newInstance();
    }
  }

  @override
  List<Object?> equalizedProperties() => [
    _entityType,
    _tableName,
    _columns,
    _relationships,
    _relationshipColumns,
    _indexes,
    _embeddedIdProperty,
    _inheritanceStrategy,
    _discriminatorColumn,
    _discriminatorValue,
    _rootEntityType,
    _mappedSuperclasses,
    _namedQueries,
    _documentReferences,
    _lazyDocumentReferences,
    _softDeleteColumn,
    _softDeleteActiveValue,
    _softDeleteDeletedValue,
  ];
}