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

import '../../../repository.dart';
import '../../exception/data_access_exception.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../context/persistence_context.dart';
import './lazy_reference.dart';
import 'package:meta/meta.dart';

/// {@template jetleaf_lazy_loader}
/// Contract that resolves a lazy relationship on demand and caches it in a
/// [LazyReference].
///
/// It is the runtime half of the generated lazy accessors: the build extension
/// emits code that knows the entity's property names and foreign-key
/// expressions, and this loader turns those into repository or persistence
/// context lookups.
///
/// ### To-one
/// [loadOne] loads a single related entity by its foreign key. It consults an
/// optional [PersistenceContext] first (first-level cache) and falls back to
/// `Repository.findById`.
///
/// ### To-many
/// [loadMany] loads a collection from **one batched read** of the child
/// repository, filtering in memory by the inverse property. The result is
/// cached in a `LazyReference<List<T>>`.
///
/// ### Example
/// ```dart
/// final profile = await const DefaultLazyLoader().loadOne<Profile>(
///   owner: user,
///   property: 'profile',
///   reference: user.profileReference,
///   foreignKey: user.profileId,
///   repository: profileRepository,
/// );
/// ```
///
/// ### See Also
/// - [DefaultLazyLoader]
/// - [LazyReference]
/// {@endtemplate}
abstract interface class LazyLoader {
  /// {@template jetleaf_lazy_loader_class}
  /// Reflective [Class] descriptor for [LazyLoader].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<LazyLoader> CLASS = Class<LazyLoader>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_lazy_loader_factory}
  /// Creates the default loader.
  ///
  /// ### Returns
  /// A `const` [DefaultLazyLoader].
  /// {@endtemplate}
  factory LazyLoader() = DefaultLazyLoader;

  /// {@template jetleaf_lazy_loader_load_one}
  /// Loads a to-one relationship and caches it in [reference].
  ///
  /// The lookup order is the persistence context first, then the repository.
  /// The cached value is also returned, so a generated accessor can hand the
  /// result straight to the caller.
  ///
  /// ### Parameters
  /// - [owner]: the entity that owns the relationship.
  /// - [property]: the relationship property name, recorded for diagnostics.
  /// - [reference]: the cache to populate.
  /// - [foreignKey]: the related entity's identifier. When `null`, the
  ///   association is absent and `null` is cached.
  /// - [context]: optional first-level cache consulted before the repository.
  /// - [repository]: the target repository used when the context has no match.
  ///
  /// ### Returns
  /// The related entity, or `null` when it does not exist.
  ///
  /// ### Errors
  /// Throws [DataAccessException] when neither a matching context entry nor a
  /// repository can serve the lookup.
  ///
  /// ### Behavior
  /// A `null` [foreignKey] means the association is absent: `null` is cached
  /// and no query runs.
  /// {@endtemplate}
  Future<T?> loadOne<T>({
    required Object owner,
    required String property,
    required LazyReference<T> reference,
    Object? foreignKey,
    PersistenceContext? context,
    CrudRepository<dynamic, dynamic>? repository,
  });

  /// {@template jetleaf_lazy_loader_load_many}
  /// Loads a to-many relationship with one batched read and caches it in
  /// [reference].
  ///
  /// ### Parameters
  /// - [owner]: the entity that owns the relationship.
  /// - [property]: the relationship property name, recorded for diagnostics.
  /// - [reference]: the cache to populate with the loaded list.
  /// - [ownerId]: the owner's identifier; `null` means the owner is unsaved and
  ///   an empty list is cached.
  /// - [mappedBy]: the inverse property on the child entity.
  /// - [context]: optional persistence context; its metadata registry is used
  ///   to read [mappedBy] from each child. Falls back to the shared registry.
  /// - [repository]: the child repository that runs the batched read.
  ///
  /// ### Returns
  /// The related entities, never `null`; empty when none match.
  ///
  /// ### Errors
  /// Throws [DataAccessException] when [mappedBy] or [repository] is missing.
  ///
  /// ### Behavior
  /// A `null` [ownerId] means the owner is unsaved: an empty list is cached
  /// and no query runs.
  /// {@endtemplate}
  Future<List<T>> loadMany<T>({
    required Object owner,
    required String property,
    required LazyReference<List<T>> reference,
    Object? ownerId,
    String? mappedBy,
    PersistenceContext? context,
    CrudRepository<dynamic, dynamic>? repository,
  });
}

/// {@template jetleaf_default_lazy_loader}
/// Default [LazyLoader] implementation.
///
/// It resolves to-one associations through the persistence context and
/// `CrudRepository.findById`, and to-many associations through one batched
/// `CrudRepository.findAll` read filtered by the inverse property. Every
/// result is cached in the supplied [LazyReference].
/// {@endtemplate}
@internal
final class DefaultLazyLoader implements LazyLoader {
  /// {@template jetleaf_default_lazy_loader_class}
  /// Reflective [Class] descriptor for [DefaultLazyLoader].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<DefaultLazyLoader> CLASS = Class<DefaultLazyLoader>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_default_lazy_loader_constructor}
  /// Creates a stateless loader.
  ///
  /// The loader keeps no state between calls, so a `const` instance can be
  /// shared freely.
  /// {@endtemplate}
  const DefaultLazyLoader();

  @override
  Future<T?> loadOne<T>({
    required Object owner,
    required String property,
    required LazyReference<T> reference,
    Object? foreignKey,
    PersistenceContext? context,
    CrudRepository<dynamic, dynamic>? repository,
  }) async {
    if (foreignKey == null) {
      reference.cache(null);
      return null;
    }

    if (context != null) {
      final registry = context.getMetadataRegistry();
      if (registry.contains(T)) {
        final metadata = registry.get<T>();
        final managed = context.find(metadata, foreignKey);
        if (managed is T) {
          reference.cache(managed);
          return managed;
        }
      }
    }

    if (repository == null) {
      throw DataAccessException(
        'Cannot lazily load "$property" on ${owner.runtimeType}: '
        'no PersistenceContext entry for $T and no Repository was supplied.',
      );
    }

    final loaded = await repository.findById(foreignKey);
    final value = loaded as T?;
    reference.cache(value);
    return value;
  }

  @override
  Future<List<T>> loadMany<T>({
    required Object owner,
    required String property,
    required LazyReference<List<T>> reference,
    Object? ownerId,
    String? mappedBy,
    PersistenceContext? context,
    CrudRepository<dynamic, dynamic>? repository,
  }) async {
    if (ownerId == null) {
      const empty = <Never>[];
      reference.cache(empty);
      return empty;
    }

    if (mappedBy == null) {
      throw DataAccessException(
        'Cannot lazily load "$property" on ${owner.runtimeType}: '
        'the inverse property (mappedBy) is unknown.',
      );
    }

    if (repository == null) {
      throw DataAccessException(
        'Cannot lazily load "$property" on ${owner.runtimeType}: '
        'no Repository was supplied for the batched query.',
      );
    }

    // One batched read of the child repository, then an in-memory predicate on
    // the inverse property. This avoids an N+1 loop; a future executor-level
    // derived query can replace it without changing the generated API.
    final registry =
        context?.getMetadataRegistry() ?? EntityMetadataRegistry.instance;
    final metadata = registry.getForType(T);
    final related = await repository.findAll();
    final values = <T>[
      for (final element in related)
        if (metadata.readAttribute(element, mappedBy) == ownerId) element as T,
    ];
    reference.cache(values);
    return values;
  }
}