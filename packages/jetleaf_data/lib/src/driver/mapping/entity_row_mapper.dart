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

import '../../mapping/column_metadata.dart';
import '../../mapping/default_entity_metadata_registry.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/fetch_plan.dart';
import '../../mapping/type_converter_registry.dart';
import './row_mapper.dart';

/// {@template jetleaf_entity_row_mapper}
/// Reflective [RowMapper] that hydrates `@Entity` instances of type [T] using
/// [EntityMetadata] and [TypeConverterRegistry].
///
/// Matches column names case-insensitively and normalizes underscores so both
/// `snake_case` SQL columns and `camelCase` document keys map cleanly to
/// entity properties.
/// {@endtemplate}
@Generic(EntityRowMapper)
final class EntityRowMapper<T> with EqualsAndHashCode implements RowMapper<T> {
  /// {@template jetleaf_entity_row_mapper_class}
  /// Reflective [Class] handle for [EntityRowMapper].
  ///
  /// The handle describes the generic mapper type to the Jetleaf runtime so it
  /// can be resolved and inspected without an instance. It is bound to the
  /// [PackageNames.DATA] package name and is meant for type identity and
  /// lookup, not for constructing mappers.
  ///
  /// ### See Also
  /// - [RowMapper]
  /// - [EntityRowMapper]
  /// {@endtemplate}
  static final Class<EntityRowMapper> CLASS = Class<EntityRowMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_row_mapper_metadata}
  /// The entity descriptor that drives hydration.
  ///
  /// It supplies the mapped columns, their property names and field types, the
  /// reflective field map and the zero-argument factory that [mapRow] uses to
  /// create and fill an instance. It is never null and is exposed through
  /// [getMetadata].
  ///
  /// ### See Also
  /// - [EntityMetadata]
  /// {@endtemplate}
  final EntityMetadata<T> _metadata;
  /// {@template jetleaf_entity_row_mapper_converters}
  /// The converter registry used to turn raw column values into typed entity
  /// attributes.
  ///
  /// It defaults to [TypeConverterRegistry.instance] when the constructor
  /// receives no registry, and is exposed through [getConverters]. [mapRow]
  /// calls [TypeConverterRegistry.fromColumn] with each column's field type,
  /// so the registry, not the mapper, decides how driver values are decoded.
  ///
  /// ### See Also
  /// - [TypeConverterRegistry]
  /// {@endtemplate}
  final TypeConverterRegistry _converters;

  /// {@template jetleaf_entity_row_mapper_metadata_registry}
  /// The registry used to resolve metadata of fetched relationships.
  ///
  /// It defaults to [DefaultEntityMetadataRegistry.getSharedInstance] when the
  /// constructor receives no registry. [_hydrateToOne] asks it for the target
  /// entity of each to-one relationship, and a target it does not know is
  /// skipped instead of failing the row mapping.
  ///
  /// ### See Also
  /// - [EntityMetadataRegistry]
  /// {@endtemplate}
  final EntityMetadataRegistry _metadataRegistry;

  /// {@template jetleaf_entity_row_mapper_discriminator_targets}
  /// Discriminator value to concrete metadata, resolved lazily from the
  /// hierarchy root and cached for this mapper.
  ///
  /// The map is built on first use by [_buildDiscriminatorTargets] and then
  /// reused, so resolving a subtype costs one map lookup per row. Keys are the
  /// discriminator values declared by entity metadata; values are the metadata
  /// of the matching type. [_resolveDiscriminatedMetadata] reads it to pick the
  /// concrete type for a row of a single-table hierarchy.
  /// {@endtemplate}
  late final Map<String, EntityMetadata<dynamic>> _discriminatorTargets =
      _buildDiscriminatorTargets();

  /// {@template jetleaf_entity_row_mapper_constructor}
  /// Creates a row mapper for the given metadata.
  ///
  /// ### Parameters
  /// - [metadata]: the entity descriptor used to instantiate and populate rows.
  /// - [converters]: the registry used for column-to-attribute conversion.
  ///   When omitted, the shared [TypeConverterRegistry.instance] is used.
  ///
  /// ### Example
  /// ```dart
  /// final mapper = EntityRowMapper(UserMetadata);
  /// final user = mapper.mapRow({'id': 1, 'email': 'user@example.com'});
  /// ```
  ///
  /// ### See Also
  /// - [getMetadata]
  /// - [getConverters]
  /// {@endtemplate}
  EntityRowMapper(
    this._metadata, [
    TypeConverterRegistry? converters,
    EntityMetadataRegistry? metadataRegistry,
  ])  : _converters = converters ?? TypeConverterRegistry.instance,
        _metadataRegistry = metadataRegistry ?? DefaultEntityMetadataRegistry.getSharedInstance();

  /// {@template jetleaf_entity_row_mapper_get_metadata}
  /// Returns the [EntityMetadata] that drives row hydration.
  ///
  /// Callers use it to inspect table coordinates, columns or relationships of
  /// the entity this mapper produces, without holding the private field.
  ///
  /// ### Returns
  /// The same descriptor passed to the constructor; never null.
  /// {@endtemplate}
  EntityMetadata<T> getMetadata() => _metadata;

  /// {@template jetleaf_entity_row_mapper_get_converters}
  /// Returns the [TypeConverterRegistry] used for column value conversion.
  ///
  /// It is the registry the constructor resolved, either the one supplied by
  /// the caller or [TypeConverterRegistry.instance].
  ///
  /// ### Returns
  /// The registry used by [mapRow]; never null.
  /// {@endtemplate}
  TypeConverterRegistry getConverters() => _converters;

  /// {@template jetleaf_entity_row_mapper_normalize}
  /// Normalizes a column or property name for case- and separator-insensitive
  /// matching.
  ///
  /// It lower-cases [value] and removes every underscore, so `snake_case` SQL
  /// columns (`user_name`), `camelCase` document keys (`userName`) and
  /// mixed-case names (`USER_NAME`) all collapse to the same key. This lets one
  /// mapper serve relational rows and document maps alike.
  ///
  /// ### Parameters
  /// - [value]: the raw column or property name.
  ///
  /// ### Returns
  /// The normalized key used by [mapRow] to pair row entries with columns.
  /// {@endtemplate}
  static String _normalize(String value) => value.toLowerCase().replaceAll('_', '');

  @override
  T mapRow(Map<String, Object?> row) {
    final normalized = <String, Object?>{};
    for (final entry in row.entries) {
      normalized[_normalize(entry.key)] = entry.value;
    }

    // Exact names win over normalized ones. Document stores always return an
    // `_id` key, which normalizes to the same key as an entity `id` column;
    // without this preference `_id` would shadow the mapped `id`.
    final exact = <String, Object?>{};
    for (final entry in row.entries) {
      exact[entry.key.toLowerCase()] = entry.value;
    }

    final effectiveMetadata = _resolveDiscriminatedMetadata(exact, normalized);
    final entity = effectiveMetadata.newInstance();
    for (final column in effectiveMetadata.getColumns()) {
      final name = column.getName();
      final Object? raw;
      if (exact.containsKey(name.toLowerCase())) {
        raw = exact[name.toLowerCase()];
      } else {
        final normalizedName = _normalize(name);
        if (!normalized.containsKey(normalizedName)) {
          continue;
        }
        raw = normalized[normalizedName];
      }

      effectiveMetadata.writeAttribute(
        entity,
        column.getProperty(),
        _converters.fromColumnValue(column, raw),
      );
    }

    _hydrateFetches(entity as Object, effectiveMetadata, normalized);
    EntityLifecycle.invoke(effectiveMetadata, LifecycleEvent.postLoad, entity);
    return entity as T;
  }

  /// {@template jetleaf_entity_row_mapper_resolve_discriminated_metadata}
  /// Chooses the concrete metadata for a row of a single-table hierarchy.
  ///
  /// When the mapped entity declares a discriminator column and the row carries
  /// a known value, the matching subclass metadata is used so a base-type query
  /// hydrates the actual subtype. Unknown values and non-hierarchy entities
  /// keep the repository's metadata.
  ///
  /// The discriminator value is looked up first by exact lower-cased name and
  /// then by [_normalize]d name, mirroring how ordinary columns are matched.
  /// The mapping from value to metadata comes from [_discriminatorTargets].
  ///
  /// ### Parameters
  /// - [exact]: row keyed by lower-cased original names.
  /// - [normalized]: row keyed by [_normalize]d names.
  ///
  /// ### Returns
  /// The concrete metadata to hydrate with; [_metadata] when there is no
  /// discriminator column, no value in the row or no registered target.
  /// {@endtemplate}
  EntityMetadata<dynamic> _resolveDiscriminatedMetadata(
    Map<String, Object?> exact,
    Map<String, Object?> normalized,
  ) {
    final column = _metadata.getDiscriminatorColumn();
    if (column == null) return _metadata;

    final raw = exact[column.toLowerCase()] ?? normalized[_normalize(column)];
    if (raw == null) return _metadata;

    return _discriminatorTargets[raw.toString()] ?? _metadata;
  }

  /// {@template jetleaf_entity_row_mapper_build_discriminator_targets}
  /// Builds the discriminator map from the hierarchy root and its subclasses.
  ///
  /// It starts from [EntityMetadata.getRootEntityType], falling back to
  /// [EntityMetadata.getEntityType], walks the runtime subclasses of that root
  /// and asks [_metadataRegistry] for each type's metadata. Only types that
  /// declare a discriminator value are recorded.
  ///
  /// Resolution is best-effort: a type that is not materialized at runtime is
  /// skipped, and the root itself is always considered. Failures are swallowed
  /// so an incomplete hierarchy still yields the targets that could be
  /// resolved.
  ///
  /// ### Returns
  /// A map from discriminator value to metadata; empty when no runtime
  /// hierarchy is available.
  /// {@endtemplate}
  Map<String, EntityMetadata<dynamic>> _buildDiscriminatorTargets() {
    final result = <String, EntityMetadata<dynamic>>{};
    final rootType = _metadata.getRootEntityType() ?? _metadata.getEntityType();

    try {
      final root = Class.forType<dynamic>(rootType);
      for (final cls in [root, ...root.getSubClasses()]) {
        try {
          final candidate = _metadataRegistry.getForType(cls.getType());
          final value = candidate.getDiscriminatorValue();
          if (value != null) result[value] = candidate;
        } on Object {
          // An unmaterialized subclass simply cannot be hydrated.
        }
      }
    } on Object {
      // No runtime hierarchy: fall back to the current metadata only.
    }

    return result;
  }

  /// {@template jetleaf_entity_row_mapper_hydrate_fetches}
  /// Hydrates fetched to-one relationships from `<alias>_<column>` keys.
  ///
  /// The walk is recursive: a relationship is created and its own columns are
  /// hydrated first, then its fetched relationships are attached, so a path
  /// such as `profile.address` fills both `f_profile_*` and
  /// `f_profile_address_*`. Only relationships whose alias columns are present
  /// are considered, and a relationship is attached only when at least one of
  /// its columns has a non-null value. Absent aliases, null values and unknown
  /// target metadata are skipped, never thrown.
  ///
  /// ### Parameters
  /// - [entity]: the root entity already populated from its own columns.
  /// - [metadata]: the descriptor of [entity]'s type, whose relationships drive
  ///   the walk.
  /// - [normalized]: the row keyed by [_normalize]d column names.
  ///
  /// ### Behavior
  /// Delegates to [_hydrateToOne] with an empty prefix and an empty ancestor
  /// set, then leaves the entity's relationships written in place.
  /// {@endtemplate}
  void _hydrateFetches(Object entity, EntityMetadata<dynamic> metadata, Map<String, Object?> normalized) {
    _hydrateToOne(
      entity,
      metadata,
      '',
      normalized,
      <Type>{},
    );
  }

  /// {@template jetleaf_entity_row_mapper_hydrate_to_one}
  /// Recursively hydrates the to-one relationships of [metadata] on [entity].
  ///
  /// For each to-one relationship it resolves the target metadata through
  /// [_metadataRegistry], checks whether any `<alias>_<column>` key is present
  /// in [normalized], creates the child, writes its columns and recurses.
  /// [prefix] is the dotted path of [entity] from the root, [ancestors] holds
  /// the entity types already visited on this branch so a cyclic mapping
  /// cannot recurse forever.
  ///
  /// ### Parameters
  /// - [entity]: the instance whose relationships are written.
  /// - [metadata]: the descriptor of [entity]'s type.
  /// - [prefix]: the dotted path from the root entity, used to build aliases.
  /// - [normalized]: the row keyed by normalized column names.
  /// - [ancestors]: target types already visited on this branch.
  ///
  /// ### Behavior
  /// Relationships with no present alias column, all-null values or an
  /// unregistered target are skipped silently. A child with at least one
  /// non-null value is attached even when its own relationships are not
  /// walked again because of a cycle.
  /// {@endtemplate}
  void _hydrateToOne(
    Object entity,
    EntityMetadata<dynamic> metadata,
    String prefix,
    Map<String, Object?> normalized,
    Set<Type> ancestors,
  ) {
    for (final relationship in metadata.getRelationships()) {
      if (!relationship.getType().isToOne()) continue;

      final property = relationship.getProperty();
      final path = prefix.isEmpty ? property : '$prefix.$property';
      final alias = FetchPlan.aliasFor(path);

      final EntityMetadata<dynamic> target;
      try {
        target = _metadataRegistry.getForType(relationship.getTargetEntity());
      } on Object {
        // An unregistered target cannot be hydrated; leave the field untouched.
        continue;
      }

      final hasAlias = target.getColumns().any(
        (column) => normalized.containsKey(_normalize('${alias}_${column.getName()}')),
      );
      if (!hasAlias) continue;

      final child = target.newInstance();
      var hasValue = false;
      for (final column in target.getColumns()) {
        final key = _normalize('${alias}_${column.getName()}');
        if (!normalized.containsKey(key)) continue;

        final raw = normalized[key];
        if (raw != null) hasValue = true;
        target.writeAttribute(child, column.getProperty(), _converters.fromColumnValue(column, raw));
      }

      if (!hasValue) continue;

      // Guard against cycles (for example a self-referencing parent link): the
      // child is still attached, but its own relationships are not walked again.
      if (ancestors.add(relationship.getTargetEntity())) {
        _hydrateToOne(child, target, path, normalized, ancestors);
        ancestors.remove(relationship.getTargetEntity());
      }

      metadata.writeAttribute(entity, property, child);
      EntityLifecycle.invoke(target, LifecycleEvent.postLoad, child);
    }
  }

  @override
  List<Object?> equalizedProperties() => [_metadata, _converters, _metadataRegistry];
}