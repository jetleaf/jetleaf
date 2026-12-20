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

import '../../repository.dart';
import 'repository_definition.dart';

/// {@template jetleaf_repository_type_resolution}
/// Result of classifying a repository method.
/// {@endtemplate}
final class RepositoryTypeResolution with EqualsAndHashCode {
  /// Reflective [Class] handle for [RepositoryTypeResolution].
  static final Class<RepositoryTypeResolution> CLASS =
      Class<RepositoryTypeResolution>(null, PackageNames.DATA);

  final RepositoryType _type;
  final bool _internal;

  /// {@macro jetleaf_repository_type_resolution}
  const RepositoryTypeResolution(this._type, {bool internal = false}) : _internal = internal;

  /// Returns the resolved [RepositoryType].
  RepositoryType getType() => _type;

  /// Returns `true` if the method belongs to a framework repository contract.
  bool isInternal() => _internal;

  @override
  List<Object?> equalizedProperties() => [_type, _internal];
}

/// {@template jetleaf_repository_type_resolver}
/// Strategy that classifies a repository [Method] invoked on [target].
///
/// Resolvers are ordered; the first non-null result wins. New repository
/// interfaces are supported by registering another resolver instead of editing
/// `AbstractRepositoryContext`.
/// {@endtemplate}
abstract interface class RepositoryTypeResolver {
  /// Reflective [Class] handle for [RepositoryTypeResolver].
  static final Class<RepositoryTypeResolver> CLASS =
      Class<RepositoryTypeResolver>(null, PackageNames.DATA);

  /// Returns the order (lower first).
  int getOrder() => 0;

  /// Returns a resolution, or `null` when this resolver does not apply.
  RepositoryTypeResolution? resolve(Method method, Object target);
}

/// {@template jetleaf_repository_type_resolver_registry}
/// Ordered collection of [RepositoryTypeResolver]s.
/// {@endtemplate}
abstract interface class RepositoryTypeResolverRegistry {
  /// Reflective [Class] handle for [RepositoryTypeResolverRegistry].
  static final Class<RepositoryTypeResolverRegistry> CLASS =
      Class<RepositoryTypeResolverRegistry>(null, PackageNames.DATA);

  /// Classifies [method] invoked on [target], defaulting to
  /// `RepositoryType.custom`.
  RepositoryTypeResolution resolve(Method method, Object target);
}

/// {@template jetleaf_default_repository_type_resolver_registry}
/// Default registry that sorts resolvers by [RepositoryTypeResolver.getOrder].
/// {@endtemplate}
final class DefaultRepositoryTypeResolverRegistry implements RepositoryTypeResolverRegistry {
  /// Reflective [Class] handle for [DefaultRepositoryTypeResolverRegistry].
  static final Class<DefaultRepositoryTypeResolverRegistry> CLASS =
      Class<DefaultRepositoryTypeResolverRegistry>(null, PackageNames.DATA);

  final List<RepositoryTypeResolver> _resolvers;

  /// {@macro jetleaf_default_repository_type_resolver_registry}
  DefaultRepositoryTypeResolverRegistry(Iterable<RepositoryTypeResolver> resolvers)
      : _resolvers = [...resolvers]..sort((left, right) => left.getOrder().compareTo(right.getOrder()));

  /// Builds the standard resolver set for the built-in repository contracts.
  factory DefaultRepositoryTypeResolverRegistry.standard() => DefaultRepositoryTypeResolverRegistry(const [
        ListCrudRepositoryTypeResolver(),
        CrudRepositoryTypeResolver(),
        ListPagingAndSortRepositoryTypeResolver(),
        PagingAndSortRepositoryTypeResolver(),
        BaseRepositoryTypeResolver(),
      ]);

  /// Returns the configured resolvers in order.
  List<RepositoryTypeResolver> getResolvers() => List.unmodifiable(_resolvers);

  @override
  RepositoryTypeResolution resolve(Method method, Object target) {
    for (final resolver in _resolvers) {
      final resolution = resolver.resolve(method, target);
      if (resolution != null) return resolution;
    }
    return const RepositoryTypeResolution(RepositoryType.custom);
  }
}

/// Resolves methods declared by `ListCrudRepository`.
final class ListCrudRepositoryTypeResolver implements RepositoryTypeResolver {
  /// Creates the resolver.
  const ListCrudRepositoryTypeResolver();

  @override
  int getOrder() => 0;

  @override
  RepositoryTypeResolution? resolve(Method method, Object target) {
    if (target is ListCrudRepository && ListCrudRepository.CLASS.getMethod(method.getName()) != null) {
      return const RepositoryTypeResolution(RepositoryType.listCrud, internal: true);
    }
    return null;
  }
}

/// Resolves methods declared by `CrudRepository`.
final class CrudRepositoryTypeResolver implements RepositoryTypeResolver {
  /// Creates the resolver.
  const CrudRepositoryTypeResolver();

  @override
  int getOrder() => 10;

  @override
  RepositoryTypeResolution? resolve(Method method, Object target) {
    if (target is CrudRepository && CrudRepository.CLASS.getMethod(method.getName()) != null) {
      return const RepositoryTypeResolution(RepositoryType.crud, internal: true);
    }
    return null;
  }
}

/// Resolves methods declared by `ListPagingAndSortRepository`.
final class ListPagingAndSortRepositoryTypeResolver implements RepositoryTypeResolver {
  /// Creates the resolver.
  const ListPagingAndSortRepositoryTypeResolver();

  @override
  int getOrder() => 20;

  @override
  RepositoryTypeResolution? resolve(Method method, Object target) {
    if (target is ListPagingAndSortRepository &&
        ListPagingAndSortRepository.CLASS.getMethod(method.getName()) != null) {
      return const RepositoryTypeResolution(RepositoryType.listPageable, internal: true);
    }
    return null;
  }
}

/// Resolves methods declared by `PagingAndSortRepository`.
final class PagingAndSortRepositoryTypeResolver implements RepositoryTypeResolver {
  /// Creates the resolver.
  const PagingAndSortRepositoryTypeResolver();

  @override
  int getOrder() => 30;

  @override
  RepositoryTypeResolution? resolve(Method method, Object target) {
    if (target is PagingAndSortRepository &&
        PagingAndSortRepository.CLASS.getMethod(method.getName()) != null) {
      return const RepositoryTypeResolution(RepositoryType.pageable, internal: true);
    }
    return null;
  }
}

/// Resolves methods declared by the base `Repository`.
final class BaseRepositoryTypeResolver implements RepositoryTypeResolver {
  /// Creates the resolver.
  const BaseRepositoryTypeResolver();

  @override
  int getOrder() => 40;

  @override
  RepositoryTypeResolution? resolve(Method method, Object target) {
    if (target is Repository && Repository.CLASS.getMethod(method.getName()) != null) {
      return const RepositoryTypeResolution(RepositoryType.base, internal: true);
    }
    return null;
  }
}
