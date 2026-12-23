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

import 'package:jetleaf_data/jetleaf_data.dart';

/// {@template jetleaf_mongo_reference_resolver}
/// Builds lazy handles for `@DBRef` properties on top of the existing
/// [LazyReference] and [LazyLoader] contracts.
///
/// A read of a document reference hydrates an identifier-only stub (see
/// [MongoDocumentReferenceConverter]). Loading the rest of the target is a
/// separate step: this resolver wires a [LazyReference] whose loader asks a
/// [LazyLoader] to fetch the target by its foreign key, first from the active
/// [PersistenceContext] and then from the supplied repository.
///
/// ### Usage Example
/// ```dart
/// final reference = MongoReferenceResolver().lazy<AppUser>(
///   owner: session,
///   property: 'owner',
///   foreignKey: session.owner?.id,
///   repository: users,
/// );
/// final owner = await reference.get();
/// ```
///
/// ### Contract and invariants
/// - A `null` foreign key resolves to `null` without a query.
/// - Concurrent [LazyReference.get] calls share one in-flight load.
/// - The resolver keeps no state; a `const` instance can be shared.
///
/// ### Eager references
/// `@DBRef(lazy: false)` does not go through this resolver on read. The
/// repository resolves it after mapping with `DocumentReferenceResolver`,
/// which uses the persistence context first, then the same database client,
/// and caches each target per pass. This resolver remains the lazy path.
///
/// ### See Also
/// - [LazyReference]
/// - [LazyLoader]
/// - [MongoDocumentReferenceConverter]
/// {@endtemplate}
final class MongoReferenceResolver with EqualsAndHashCode {
  /// {@template jetleaf_mongo_reference_resolver_class}
  /// Reflective [Class] handle for [MongoReferenceResolver].
  /// {@endtemplate}
  static final Class<MongoReferenceResolver> CLASS =
      Class<MongoReferenceResolver>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_reference_resolver_loader}
  /// Loader used by [lazy], or `null` for a fresh [LazyLoader].
  /// {@endtemplate}
  final LazyLoader? _loader;

  /// {@macro jetleaf_mongo_reference_resolver}
  const MongoReferenceResolver([this._loader]);

  /// {@template jetleaf_mongo_reference_resolver_lazy}
  /// Creates a [LazyReference] for the reference property [property] of
  /// [owner].
  ///
  /// The loader runs at most once per loaded generation and delegates to
  /// [loadOne] with the same arguments.
  ///
  /// ### Parameters
  /// - [owner]: the entity holding the reference.
  /// - [property]: the reference property name, used for diagnostics.
  /// - [foreignKey]: the referenced identifier, usually read from the stub.
  /// - [repository]: repository used when the context has no managed target.
  /// - [context]: optional first-level cache consulted before the repository.
  ///
  /// ### Returns
  /// A reference whose [LazyReference.get] loads `T?`.
  /// {@endtemplate}
  LazyReference<T> lazy<T>({
    required Object owner,
    required String property,
    Object? foreignKey,
    CrudRepository<dynamic, dynamic>? repository,
    PersistenceContext? context,
  }) {
    late final LazyReference<T> reference;
    reference = LazyReference<T>(
      owner: owner,
      property: property,
      loader: () => loadOne<T>(
        owner: owner,
        property: property,
        reference: reference,
        foreignKey: foreignKey,
        repository: repository,
        context: context,
      ),
    );
    return reference;
  }

  /// {@template jetleaf_mongo_reference_resolver_load_one}
  /// Loads one referenced target and caches it in [reference].
  ///
  /// ### Parameters
  /// - [owner]: the entity holding the reference.
  /// - [property]: the reference property name.
  /// - [reference]: the cache to populate.
  /// - [foreignKey]: the referenced identifier; `null` caches `null`.
  /// - [repository]: repository used outside a managed context.
  /// - [context]: optional first-level cache.
  ///
  /// ### Returns
  /// The target, or `null` when the reference is absent.
  ///
  /// ### Throws
  /// [DataAccessException] when neither the context nor a repository can serve
  /// the lookup; the message names [property] and the owner type.
  /// {@endtemplate}
  Future<T?> loadOne<T>({
    required Object owner,
    required String property,
    required LazyReference<T> reference,
    Object? foreignKey,
    CrudRepository<dynamic, dynamic>? repository,
    PersistenceContext? context,
  }) {
    final loader = _loader ?? LazyLoader();
    return loader.loadOne<T>(
      owner: owner,
      property: property,
      reference: reference,
      foreignKey: foreignKey,
      context: context,
      repository: repository,
    );
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, _loader];
}
