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

/// {@template jetleaf_repository_definition_type}
/// How a repository method is classified.
///
/// The classification tells the framework which contract declared the method,
/// and therefore how the executor should dispatch it: a fixed CRUD or paging
/// shape, a base query entry point, or custom derivation. Resolvers run in
/// order and the most specific contract wins ([listCrud] before [crud],
/// [listPageable] before [pageable]).
///
/// ### See Also
/// - [RepositoryMethodDefinition]
/// - `RepositoryTypeResolverRegistry`
/// {@endtemplate}
enum RepositoryType {
  /// {@template jetleaf_data_repository_type_custom}
  /// A method with no built-in repository semantics.
  ///
  /// This is the fallback value: it is what `RepositoryTypeResolverRegistry.resolve`
  /// returns when every registered `RepositoryTypeResolver` declines the
  /// method. Derived query methods and methods annotated with `@Query` are
  /// classified this way, so their behavior comes from the method name or the
  /// annotation rather than from a fixed CRUD or paging contract.
  ///
  /// ### See Also
  /// - [RepositoryType.base]
  /// - [RepositoryType.crud]
  /// {@endtemplate}
  custom,

  /// {@template jetleaf_data_repository_type_base}
  /// A method declared by the base `Repository` contract.
  ///
  /// These are the query entry points every repository inherits, such as
  /// `query()` and `queryList()`. They are classified by
  /// `BaseRepositoryTypeResolver` and are not tied to a specific entity or
  /// identifier operation.
  ///
  /// ### See Also
  /// - [RepositoryType.custom]
  /// - [RepositoryType.crud]
  /// {@endtemplate}
  base,

  /// {@template jetleaf_data_repository_type_crud}
  /// A method declared by the `CrudRepository` contract.
  ///
  /// Examples are `findById`, `save`, `delete` and `findAll`. The executor can
  /// dispatch these to a known statement shape instead of parsing a query from
  /// the method name.
  ///
  /// ### See Also
  /// - [RepositoryType.listCrud]
  /// {@endtemplate}
  crud,

  /// {@template jetleaf_data_repository_type_list_crud}
  /// A CRUD method whose result is a list.
  ///
  /// `ListCrudRepository` re-declares CRUD methods such as `findAll` and
  /// `saveAll` with `List<T>` return types. Because a list repository is also a
  /// CRUD repository, this value is resolved first (its resolver has a lower
  /// order) so the more specific contract wins.
  ///
  /// ### See Also
  /// - [RepositoryType.crud]
  /// {@endtemplate}
  listCrud,

  /// {@template jetleaf_data_repository_type_pageable}
  /// A method declared by the `PagingAndSortRepository` contract.
  ///
  /// These methods accept a `Pageable` or a `Sort` and return a page or a
  /// sorted result, for example `findPage` and `findAllSorted`.
  ///
  /// ### See Also
  /// - [RepositoryType.listPageable]
  /// {@endtemplate}
  pageable,

  /// {@template jetleaf_data_repository_type_list_pageable}
  /// A paging or sorting method whose result is a list.
  ///
  /// `ListPagingAndSortRepository` re-declares paging methods such as
  /// `findAllSorted` with `List<T>` return types. It is resolved before the
  /// plain pageable contract for the same reason as [RepositoryType.listCrud]:
  /// the more specific interface wins.
  ///
  /// ### See Also
  /// - [RepositoryType.pageable]
  /// {@endtemplate}
  listPageable,
}

/// {@template jetleaf_repository_definition}
/// The metadata of one repository method.
///
/// It describes:
/// - the reflected method being intercepted;
/// - the [RepositoryType] classification;
/// - whether the method is *internal* (declared by a framework contract rather
///   than an application repository).
///
/// Definitions are keyed by declaring class, method name and parameter
/// signature, and are what the interceptor resolves before a call.
///
/// ### See Also
/// - [DataRepositoryMethodDefinition]
/// - [RepositoryType]
/// {@endtemplate}
abstract class RepositoryMethodDefinition with EqualsAndHashCode {
  /// {@template jetleaf_data_repository_definition_class_handle}
  /// Reflective [Class] handle for [RepositoryMethodDefinition].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. This handle is built
  /// with a `null` domain, so it uses the current [ProtectionDomain], and with
  /// [PackageNames.DATA], so it is registered under the `jetleaf_data` package.
  /// It lets code identify and look up the type in the materialized runtime
  /// registry without using `dart:mirrors`.
  ///
  /// ### See Also
  /// - [DataRepositoryMethodDefinition.CLASS]
  /// {@endtemplate}
  static final Class<RepositoryMethodDefinition> CLASS = Class<RepositoryMethodDefinition>(null, PackageNames.DATA);

  /// {@template jetleaf_data_repository_definition_constructor}
  /// Creates a definition of a repository method.
  ///
  /// The base type stores no state of its own; concrete subclasses such as
  /// [DataRepositoryMethodDefinition] capture the reflected method, its
  /// [RepositoryType] and whether it is internal. The constructor is `const`
  /// so definitions can be shared as compile-time constants when their
  /// subclass supports it.
  ///
  /// ### See Also
  /// - [DataRepositoryMethodDefinition]
  /// {@endtemplate}
  const RepositoryMethodDefinition();

  /// {@template jetleaf_data_repository_definition_get_method}
  /// Returns the reflected repository [Method] this definition describes.
  ///
  /// The [Method] is the meta-model handle for the intercepted repository
  /// method: its name, parameters, return type and declaring class. Callers
  /// use it to key definitions, to match a definition against the method being
  /// invoked, and to build the executor invocation for it.
  ///
  /// ### Returns
  /// The method supplied when the definition was created. It is never `null`
  /// for a well-formed definition.
  ///
  /// ### See Also
  /// - [getType]
  /// - [isInternalMethod]
  /// {@endtemplate}
  Method getMethod();

  /// {@template jetleaf_data_repository_definition_get_type}
  /// Returns the [RepositoryType] that classifies this repository method.
  ///
  /// The classification tells the framework which contract the method belongs
  /// to (base, CRUD, list CRUD, pageable, list pageable) or that it is a
  /// custom method. Interceptors and executors use it to choose how to
  /// dispatch the invocation.
  ///
  /// ### Returns
  /// The type resolved for the method. It is never `null`.
  ///
  /// ### See Also
  /// - [RepositoryType]
  /// - [getMethod]
  /// {@endtemplate}
  RepositoryType getType();

  /// {@template jetleaf_data_repository_definition_is_internal_method}
  /// Indicates whether the method belongs to a framework repository contract.
  ///
  /// Internal methods are declared by Jetleaf's own repository interfaces
  /// rather than by an application repository. The default implementation
  /// returns `false`; [DataRepositoryMethodDefinition] overrides it to return the
  /// value supplied at construction.
  ///
  /// ### Returns
  /// `true` when the method belongs to a framework contract, otherwise
  /// `false`.
  ///
  /// ### See Also
  /// - [DataRepositoryMethodDefinition]
  /// {@endtemplate}
  bool isInternalMethod() => false;
}

/// {@template jetleaf_data_repository_definition}
/// The concrete [RepositoryMethodDefinition].
///
/// It stores the method, its classification and the internal flag, and exposes
/// them through the base getters. Instances are immutable and `const`-
/// constructible, so a definition with constant arguments is a compile-time
/// constant.
///
/// ### See Also
/// - [RepositoryMethodDefinition]
/// - [RepositoryType]
/// {@endtemplate}
final class DataRepositoryMethodDefinition extends RepositoryMethodDefinition {
  /// {@template jetleaf_data_data_repository_definition_class_handle}
  /// Reflective [Class] handle for [DataRepositoryMethodDefinition].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle is created
  /// with a `null` domain (the current [ProtectionDomain]) and
  /// [PackageNames.DATA], and identifies this concrete definition in the
  /// materialized runtime registry.
  ///
  /// ### See Also
  /// - [RepositoryMethodDefinition.CLASS]
  /// {@endtemplate}
  static final Class<DataRepositoryMethodDefinition> CLASS = Class<DataRepositoryMethodDefinition>(null, PackageNames.DATA);

  /// {@template jetleaf_data_data_repository_definition_is_internal_field}
  /// Whether the described method belongs to a framework repository contract.
  ///
  /// It is supplied to the constructor and read by the overridden
  /// [isInternalMethod]. Being `final`, it cannot change after construction,
  /// and it participates in equality through `equalizedProperties`.
  /// {@endtemplate}
  final bool _isInternal;

  /// {@template jetleaf_data_data_repository_definition_method_field}
  /// The reflected repository [Method] this definition describes.
  ///
  /// It is the identity of the definition: `RepositoryContext` keys definitions
  /// by declaring class, method name and parameter signature. It is returned by
  /// the overridden [getMethod] and takes part in equality.
  /// {@endtemplate}
  final Method _method;

  /// {@template jetleaf_data_data_repository_definition_type_field}
  /// The [RepositoryType] classification of the described method.
  ///
  /// It is produced by a [RepositoryTypeResolverRegistry] and returned by the
  /// overridden [getType]. It takes part in equality, so two definitions with
  /// different classifications are not equal.
  /// {@endtemplate}
  final RepositoryType _type;

  /// {@template jetleaf_data_data_repository_definition_constructor}
  /// Creates a definition for one repository method.
  ///
  /// ### Parameters
  /// - [isInternal]: whether the method belongs to a framework repository
  ///   contract. Exposed through [isInternalMethod].
  /// - [method]: the reflected repository method. Exposed through [getMethod]
  ///   and used as the definition's identity.
  /// - [type]: the resolved [RepositoryType]. Exposed through [getType].
  ///
  /// All parameters are required and named. The constructor is `const`, so a
  /// definition with constant arguments can be created at compile time.
  ///
  /// ### Example
  /// ```dart
  /// final definition = DataRepositoryMethodDefinition(
  ///   isInternal: false,
  ///   method: method,
  ///   type: RepositoryType.custom,
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [RepositoryMethodDefinition]
  /// - `RepositoryTypeResolution`
  /// {@endtemplate}
  const DataRepositoryMethodDefinition({
    required bool isInternal,
    required Method method,
    required RepositoryType type,
  })  : _isInternal = isInternal,
        _method = method,
        _type = type;

  @override
  List<Object?> equalizedProperties() => [_isInternal, _method, _type];

  @override
  Method getMethod() => _method;

  @override
  RepositoryType getType() => _type;

  @override
  bool isInternalMethod() => _isInternal;
}