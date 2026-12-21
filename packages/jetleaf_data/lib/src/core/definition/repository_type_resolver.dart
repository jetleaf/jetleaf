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

import '../../../repository.dart';
import './repository_method_definition.dart';

/// {@template jetleaf_repository_type_resolution}
/// The outcome of classifying one repository method.
///
/// A [RepositoryTypeResolver] returns this value when it recognizes a method,
/// and [RepositoryTypeResolverRegistry] passes it on to
/// [DataRepositoryMethodDefinition]. It pairs the resolved [RepositoryType] with the
/// flag that says whether the method came from a framework repository
/// contract, so both pieces of metadata travel together.
///
/// Two resolutions are equal when they have the same type and the same
/// internal flag.
///
/// ### See Also
/// - [RepositoryTypeResolver]
/// - [RepositoryTypeResolverRegistry]
/// - [DataRepositoryMethodDefinition]
/// {@endtemplate}
final class RepositoryTypeResolution with EqualsAndHashCode {
  /// {@template jetleaf_data_repository_type_resolution_class_handle}
  /// Reflective [Class] handle for [RepositoryTypeResolution].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle is created
  /// with a `null` domain (the current [ProtectionDomain]) and
  /// [PackageNames.DATA], and identifies this type in the materialized runtime
  /// registry.
  /// {@endtemplate}
  static final Class<RepositoryTypeResolution> CLASS = Class<RepositoryTypeResolution>(null, PackageNames.DATA);

  /// {@template jetleaf_data_repository_type_resolution_type_field}
  /// The resolved [RepositoryType].
  ///
  /// It is set through the positional constructor argument and exposed by
  /// [getType]. It participates in equality.
  /// {@endtemplate}
  final RepositoryType _type;

  /// {@template jetleaf_data_repository_type_resolution_internal_field}
  /// Whether the method belongs to a framework repository contract.
  ///
  /// It defaults to `false` and is exposed by [isInternal]. It participates in
  /// equality.
  /// {@endtemplate}
  final bool _internal;

  /// {@template jetleaf_data_repository_type_resolution_constructor}
  /// Creates a resolution for a classified method.
  ///
  /// ### Parameters
  /// - [type]: the resolved [RepositoryType]. It is stored in a private field
  ///   and read through [getType].
  /// - [internal]: whether the method belongs to a framework repository
  ///   contract. Defaults to `false`; read through [isInternal].
  ///
  /// The constructor is `const`, so resolvers can return constant resolutions,
  /// as the built-in resolvers do.
  ///
  /// ### Example
  /// ```dart
  /// const resolution = RepositoryTypeResolution(
  ///   RepositoryType.crud,
  ///   internal: true,
  /// );
  /// ```
  /// {@endtemplate}
  const RepositoryTypeResolution(this._type, {bool internal = false}) : _internal = internal;

  /// {@template jetleaf_data_repository_type_resolution_get_type}
  /// Returns the resolved [RepositoryType].
  ///
  /// Consumers use it to decide how to dispatch the repository method, and
  /// [DataRepositoryMethodDefinition] stores it as the definition's classification.
  ///
  /// ### Returns
  /// The type passed to the constructor. It is never `null`.
  ///
  /// ### See Also
  /// - [isInternal]
  /// {@endtemplate}
  RepositoryType getType() => _type;

  /// {@template jetleaf_data_repository_type_resolution_is_internal}
  /// Returns whether the method belongs to a framework repository contract.
  ///
  /// This distinguishes methods declared by Jetleaf's repository interfaces
  /// from methods an application added to its own repository. It is the value
  /// passed as `internal` to the constructor, `false` by default.
  ///
  /// ### Returns
  /// `true` for framework contract methods, otherwise `false`.
  ///
  /// ### See Also
  /// - [getType]
  /// {@endtemplate}
  bool isInternal() => _internal;

  @override
  List<Object?> equalizedProperties() => [_type, _internal];
}

/// {@template jetleaf_repository_type_resolver}
/// Strategy that classifies a repository [Method] invoked on [target].
///
/// A resolver inspects the reflected method and the repository instance it was
/// invoked on and, when it recognizes the pair, returns a
/// [RepositoryTypeResolution]. Otherwise it returns `null` and the next
/// resolver is asked.
///
/// Resolvers are ordered by [Ordered]: a lower [getOrder] value runs first, and
/// the first non-null result wins. The interface's default order is `0`. New
/// repository interfaces are supported by registering another resolver instead
/// of editing the repository context.
///
/// ### Contract and invariants
/// - [resolve] must be free of side effects; it may be called for every
///   repository method.
/// - Returning `null` means "not mine", not "unclassifiable"; the registry
///   falls back to [RepositoryType.custom].
/// - A resolver should check the target type before the method, so a method
///   name that exists on several contracts is attributed to the most specific
///   one.
///
/// ### See Also
/// - [RepositoryTypeResolverRegistry]
/// - [RepositoryTypeResolution]
/// - [DefaultRepositoryTypeResolverRegistry]
/// {@endtemplate}
abstract interface class RepositoryTypeResolver implements Ordered {
  /// {@template jetleaf_data_repository_type_resolver_class_handle}
  /// Reflective [Class] handle for [RepositoryTypeResolver].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle is created
  /// with a `null` domain (the current [ProtectionDomain]) and
  /// [PackageNames.DATA], and identifies this interface in the materialized
  /// runtime registry.
  /// {@endtemplate}
  static final Class<RepositoryTypeResolver> CLASS = Class<RepositoryTypeResolver>(null, PackageNames.DATA);

  @override
  int getOrder() => 0;

  /// {@template jetleaf_data_repository_type_resolver_resolve}
  /// Classifies [method] for the repository instance [target].
  ///
  /// Implementations test whether [target] implements the interface they
  /// support and whether [method] is declared by that interface. The built-in
  /// resolvers use the interface's `CLASS.getMethod(method.getName())`, which
  /// only finds methods declared directly on that interface, not inherited
  /// ones.
  ///
  /// ### Parameters
  /// - [method]: the reflected repository method being invoked.
  /// - [target]: the repository object the method was invoked on.
  ///
  /// ### Returns
  /// A [RepositoryTypeResolution] when this resolver applies, or `null` to let
  /// the next resolver decide. It never throws for an unknown method.
  ///
  /// ### See Also
  /// - [RepositoryTypeResolution]
  /// {@endtemplate}
  RepositoryTypeResolution? resolve(Method method, Object target);
}

/// {@template jetleaf_repository_type_resolver_registry}
/// Ordered collection of [RepositoryTypeResolver]s.
///
/// The registry is the single entry point used by the repository context to
/// classify a method. It asks its resolvers in order and stops at the first
/// non-null answer. Implementations can also be replaced at runtime through
/// `RepositoryContext.setTypeResolverRegistry`, which is why the context
/// depends on this interface rather than on a concrete list.
///
/// ### Contract and invariants
/// - [resolve] always returns a resolution; it never returns `null`.
/// - When no resolver applies, the result is [RepositoryType.custom] with
///   `internal == false`.
///
/// ### See Also
/// - [RepositoryTypeResolver]
/// - [DefaultRepositoryTypeResolverRegistry]
/// {@endtemplate}
abstract interface class RepositoryTypeResolverRegistry {
  /// {@template jetleaf_data_repository_type_resolver_registry_class_handle}
  /// Reflective [Class] handle for [RepositoryTypeResolverRegistry].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle is created
  /// with a `null` domain (the current [ProtectionDomain]) and
  /// [PackageNames.DATA]. It is used as the dependency-resolution key when the
  /// repository context looks up the registry.
  /// {@endtemplate}
  static final Class<RepositoryTypeResolverRegistry> CLASS = Class<RepositoryTypeResolverRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_data_repository_type_resolver_registry_resolve}
  /// Classifies [method] invoked on [target].
  ///
  /// Resolvers are consulted in ascending order and the first non-null result
  /// is returned. If every resolver declines, the fallback is a resolution of
  /// [RepositoryType.custom] with `internal == false`.
  ///
  /// ### Parameters
  /// - [method]: the reflected repository method being invoked.
  /// - [target]: the repository object the method was invoked on.
  ///
  /// ### Returns
  /// A non-null [RepositoryTypeResolution].
  ///
  /// ### See Also
  /// - [RepositoryTypeResolver.resolve]
  /// {@endtemplate}
  RepositoryTypeResolution resolve(Method method, Object target);
}

/// {@template jetleaf_default_repository_type_resolver_registry}
/// Default registry that sorts resolvers by [RepositoryTypeResolver.getOrder].
///
/// The constructor copies the supplied resolvers into a private list and sorts
/// it ascending, so the lowest order (the highest priority) is consulted first.
/// [DefaultRepositoryTypeResolverRegistry.standard] builds the set used for the
/// built-in repository contracts.
///
/// ### Contract and invariants
/// - The order is fixed at construction; the registry exposes no mutator.
/// - [getResolvers] returns an unmodifiable copy, so callers cannot reorder
///   the resolvers behind the registry's back.
///
/// ### See Also
/// - [RepositoryTypeResolverRegistry]
/// - [RepositoryTypeResolver]
/// {@endtemplate}
final class DefaultRepositoryTypeResolverRegistry implements RepositoryTypeResolverRegistry {
  /// {@template jetleaf_data_default_repository_type_resolver_registry_class_handle}
  /// Reflective [Class] handle for [DefaultRepositoryTypeResolverRegistry].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle is created
  /// with a `null` domain (the current [ProtectionDomain]) and
  /// [PackageNames.DATA], and identifies this type in the materialized runtime
  /// registry.
  /// {@endtemplate}
  static final Class<DefaultRepositoryTypeResolverRegistry> CLASS = Class<DefaultRepositoryTypeResolverRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_data_default_repository_type_resolver_registry_resolvers_field}
  /// The resolvers, sorted ascending by order.
  ///
  /// The list is a private copy made in the constructor. It is never mutated
  /// afterwards, and [getResolvers] exposes an unmodifiable copy of it.
  /// {@endtemplate}
  final List<RepositoryTypeResolver> _resolvers;

  /// {@template jetleaf_data_default_repository_type_resolver_registry_constructor}
  /// Creates a registry from [resolvers], ordered by [RepositoryTypeResolver.getOrder].
  ///
  /// ### Parameters
  /// - [resolvers]: the resolvers to consult. The iterable is copied, so later
  ///   changes to it do not affect this registry.
  ///
  /// ### Behavior
  /// The copy is sorted ascending: a resolver with order `0` runs before one
  /// with order `10`. Dart's sort is not guaranteed to be stable, so resolvers
  /// with equal order may end up in any relative order; give resolvers distinct
  /// orders when their precedence matters.
  ///
  /// ### Example
  /// ```dart
  /// final registry = DefaultRepositoryTypeResolverRegistry([
  ///   BaseRepositoryTypeResolver(), // order 40
  ///   CrudRepositoryTypeResolver(), // order 10
  /// ]);
  /// // getResolvers() yields the CRUD resolver first.
  /// ```
  /// {@endtemplate}
  DefaultRepositoryTypeResolverRegistry(Iterable<RepositoryTypeResolver> resolvers)
      : _resolvers = _ordered(resolvers);

  /// {@template jetleaf_data_default_repository_type_resolver_registry_ordered}
  /// Copies [resolvers] and sorts them by ascending order.
  ///
  /// The registry never mutates the iterable it was given. It funnels every
  /// construction path through this helper so the same ordering rule -
  /// [OrderComparator] ascending - applies everywhere. Sorting is not stable,
  /// so resolvers with equal order may swap places; give resolvers distinct
  /// orders when their precedence matters.
  ///
  /// ### Parameters
  /// - [resolvers]: the resolvers to copy and order.
  ///
  /// ### Returns
  /// A new mutable list, lowest order first.
  ///
  /// ### See Also
  /// - [DefaultRepositoryTypeResolverRegistry.getResolvers]
  /// - [DefaultRepositoryTypeResolverRegistry.resolve]
  /// {@endtemplate}
  static List<RepositoryTypeResolver> _ordered(Iterable<RepositoryTypeResolver> resolvers) {
    final list = [...resolvers];
    OrderComparator.sortList(list);
    return list;
  }

  /// {@template jetleaf_data_default_repository_type_resolver_registry_standard}
  /// Builds the standard resolver set for the built-in repository contracts.
  ///
  /// The set, in ascending order, is:
  ///
  /// | Order | Resolver | Classifies |
  /// | --- | --- | --- |
  /// | 0 | [ListCrudRepositoryTypeResolver] | `ListCrudRepository` |
  /// | 10 | [CrudRepositoryTypeResolver] | `CrudRepository` |
  /// | 20 | [ListPagingAndSortRepositoryTypeResolver] | `ListPagingAndSortRepository` |
  /// | 30 | [PagingAndSortRepositoryTypeResolver] | `PagingAndSortRepository` |
  /// | 40 | [BaseRepositoryTypeResolver] | `Repository` |
  ///
  /// The more specific list contracts come before their parents, so a method
  /// re-declared by a list interface is classified as `listCrud` or
  /// `listPageable` rather than as its parent type.
  ///
  /// ### Returns
  /// A registry containing one const instance of each built-in resolver.
  ///
  /// ### Example
  /// ```dart
  /// final registry = DefaultRepositoryTypeResolverRegistry.standard();
  /// final resolution = registry.resolve(method, repository);
  /// ```
  /// {@endtemplate}
  factory DefaultRepositoryTypeResolverRegistry.standard() => DefaultRepositoryTypeResolverRegistry(const [
    ListCrudRepositoryTypeResolver(),
    CrudRepositoryTypeResolver(),
    ListPagingAndSortRepositoryTypeResolver(),
    PagingAndSortRepositoryTypeResolver(),
    BaseRepositoryTypeResolver(),
  ]);

  /// {@template jetleaf_data_default_repository_type_resolver_registry_get_resolvers}
  /// Returns the configured resolvers in order.
  ///
  /// ### Returns
  /// An unmodifiable list, lowest order first. It reflects exactly the order
  /// used by [resolve].
  ///
  /// ### See Also
  /// - [RepositoryTypeResolver.getOrder]
  /// {@endtemplate}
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

/// {@template jetleaf_data_list_crud_repository_type_resolver_type}
/// Resolves methods declared by `ListCrudRepository`.
///
/// It applies when [target] is a [ListCrudRepository] and [method] is declared
/// directly on that interface, as checked by
/// `ListCrudRepository.CLASS.getMethod(method.getName())`. A match is reported
/// as [RepositoryType.listCrud] with `internal == true`.
///
/// With order `0` it is the first built-in resolver, so list-returning CRUD
/// methods are attributed to the list contract before the plain CRUD resolver
/// sees them.
///
/// ### See Also
/// - [CrudRepositoryTypeResolver]
/// - [DefaultRepositoryTypeResolverRegistry.standard]
/// {@endtemplate}
final class ListCrudRepositoryTypeResolver implements RepositoryTypeResolver {
  /// {@template jetleaf_data_list_crud_repository_type_resolver_constructor}
  /// Creates the resolver.
  ///
  /// The resolver is stateless, so a single `const` instance is enough; the
  /// standard registry creates one of each built-in resolver.
  ///
  /// ### Example
  /// ```dart
  /// const resolver = ListCrudRepositoryTypeResolver();
  /// ```
  /// {@endtemplate}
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

/// {@template jetleaf_data_crud_repository_type_resolver_type}
/// Resolves methods declared by `CrudRepository`.
///
/// It applies when [target] is a [CrudRepository] and [method] is declared
/// directly on that interface, as checked by
/// `CrudRepository.CLASS.getMethod(method.getName())`. A match is reported as
/// [RepositoryType.crud] with `internal == true`.
///
/// With order `10` it runs after [ListCrudRepositoryTypeResolver] and before
/// the paging resolvers.
///
/// ### See Also
/// - [ListCrudRepositoryTypeResolver]
/// - [DefaultRepositoryTypeResolverRegistry.standard]
/// {@endtemplate}
final class CrudRepositoryTypeResolver implements RepositoryTypeResolver {
  /// {@template jetleaf_data_crud_repository_type_resolver_constructor}
  /// Creates the resolver.
  ///
  /// The resolver is stateless, so a single `const` instance is enough; the
  /// standard registry creates one of each built-in resolver.
  ///
  /// ### Example
  /// ```dart
  /// const resolver = CrudRepositoryTypeResolver();
  /// ```
  /// {@endtemplate}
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

/// {@template jetleaf_data_list_paging_and_sort_repository_type_resolver_type}
/// Resolves methods declared by `ListPagingAndSortRepository`.
///
/// It applies when [target] is a [ListPagingAndSortRepository] and [method] is
/// declared directly on that interface, as checked by
/// `ListPagingAndSortRepository.CLASS.getMethod(method.getName())`. A match is
/// reported as [RepositoryType.listPageable] with `internal == true`.
///
/// With order `20` it runs before [PagingAndSortRepositoryTypeResolver], so a
/// list-returning paging method is attributed to the list contract first.
///
/// ### See Also
/// - [PagingAndSortRepositoryTypeResolver]
/// - [DefaultRepositoryTypeResolverRegistry.standard]
/// {@endtemplate}
final class ListPagingAndSortRepositoryTypeResolver implements RepositoryTypeResolver {
  /// {@template jetleaf_data_list_paging_and_sort_repository_type_resolver_constructor}
  /// Creates the resolver.
  ///
  /// The resolver is stateless, so a single `const` instance is enough; the
  /// standard registry creates one of each built-in resolver.
  ///
  /// ### Example
  /// ```dart
  /// const resolver = ListPagingAndSortRepositoryTypeResolver();
  /// ```
  /// {@endtemplate}
  const ListPagingAndSortRepositoryTypeResolver();

  @override
  int getOrder() => 20;

  @override
  RepositoryTypeResolution? resolve(Method method, Object target) {
    if (target is ListPagingAndSortRepository && ListPagingAndSortRepository.CLASS.getMethod(method.getName()) != null) {
      return const RepositoryTypeResolution(RepositoryType.listPageable, internal: true);
    }
    return null;
  }
}

/// {@template jetleaf_data_paging_and_sort_repository_type_resolver_type}
/// Resolves methods declared by `PagingAndSortRepository`.
///
/// It applies when [target] is a [PagingAndSortRepository] and [method] is
/// declared directly on that interface, as checked by
/// `PagingAndSortRepository.CLASS.getMethod(method.getName())`. A match is
/// reported as [RepositoryType.pageable] with `internal == true`.
///
/// With order `30` it runs after the list paging resolver and before the base
/// repository resolver.
///
/// ### See Also
/// - [ListPagingAndSortRepositoryTypeResolver]
/// - [DefaultRepositoryTypeResolverRegistry.standard]
/// {@endtemplate}
final class PagingAndSortRepositoryTypeResolver implements RepositoryTypeResolver {
  /// {@template jetleaf_data_paging_and_sort_repository_type_resolver_constructor}
  /// Creates the resolver.
  ///
  /// The resolver is stateless, so a single `const` instance is enough; the
  /// standard registry creates one of each built-in resolver.
  ///
  /// ### Example
  /// ```dart
  /// const resolver = PagingAndSortRepositoryTypeResolver();
  /// ```
  /// {@endtemplate}
  const PagingAndSortRepositoryTypeResolver();

  @override
  int getOrder() => 30;

  @override
  RepositoryTypeResolution? resolve(Method method, Object target) {
    if (target is PagingAndSortRepository && PagingAndSortRepository.CLASS.getMethod(method.getName()) != null) {
      return const RepositoryTypeResolution(RepositoryType.pageable, internal: true);
    }
    return null;
  }
}

/// {@template jetleaf_data_base_repository_type_resolver_type}
/// Resolves methods declared by the base `Repository`.
///
/// It applies when [target] is a [Repository] and [method] is declared directly
/// on that interface, as checked by
/// `Repository.CLASS.getMethod(method.getName())`. A match is reported as
/// [RepositoryType.base] with `internal == true`.
///
/// With order `40` it is the last built-in resolver: every more specific
/// repository contract is tried first, and the base contract catches what is
/// left.
///
/// ### See Also
/// - [PagingAndSortRepositoryTypeResolver]
/// - [DefaultRepositoryTypeResolverRegistry.standard]
/// {@endtemplate}
final class BaseRepositoryTypeResolver implements RepositoryTypeResolver {
  /// {@template jetleaf_data_base_repository_type_resolver_constructor}
  /// Creates the resolver.
  ///
  /// The resolver is stateless, so a single `const` instance is enough; the
  /// standard registry creates one of each built-in resolver.
  ///
  /// ### Example
  /// ```dart
  /// const resolver = BaseRepositoryTypeResolver();
  /// ```
  /// {@endtemplate}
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