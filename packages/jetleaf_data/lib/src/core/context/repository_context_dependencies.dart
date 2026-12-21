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

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_repository_context_dependencies}
/// The typed accessor the repository context uses to reach its collaborators.
///
/// A repository context needs many framework objects - the executor, the
/// dialect, the converter registry, the metadata registry, the auditor
/// provider, the event bus - and each may or may not be registered. Doing
/// `containsType` followed by `get` at every call site is noisy and easy to get
/// wrong, so this class centralizes it behind three operations:
///
/// | Method | When the type is registered | When it is not |
/// | --- | --- | --- |
/// | [resolveNullable] | the pod | `null` |
/// | [resolve] | the pod | the fallback factory's value |
/// | [podsOf] | every assignable pod, by name | an empty map |
///
/// ### Contract and invariants
/// - It does not cache: every call asks the context.
/// - It does not register or mutate anything.
/// - The wrapped [ApplicationContext] is final and never null.
/// - The constructor is `const`, so a resolver is cheap to create per use.
///
/// ### Why it exists
/// It keeps optional collaborators optional: a missing dialect or auditor is a
/// normal state, not an exception. It also keeps the context readable by
/// naming the intent (`resolve`, not "contains then get").
///
/// ### Example
/// ```dart
/// final dependencies = RepositoryContextDependencies(context);
///
/// final dialect = await dependencies.resolveNullable(DatabaseDialect.CLASS);
/// final checksum = await dependencies.resolve(
///   MigrationChecksum.CLASS,
///   FnV1aMigrationChecksum.new,
/// );
/// final configurers = await dependencies.podsOf(DataConfigurer.CLASS);
/// ```
///
/// ### See Also
/// - [ApplicationContext]
/// - [resolve]
/// - [resolveNullable]
/// - [podsOf]
/// {@endtemplate}
final class RepositoryContextDependencies with EqualsAndHashCode {
  /// {@template jl_ctx_repository_context_dependencies_class}
  /// Reflective [Class] handle for [RepositoryContextDependencies].
  ///
  /// A [Class] descriptor is the runtime identity of a Dart type, used as a key
  /// when resolving pods. The handle is scoped to [PackageNames.DATA].
  ///
  /// ### Contract and invariants
  /// - Shared `static final` instance per isolate.
  ///
  /// ### See Also
  /// - [RepositoryContextDependencies]
  /// {@endtemplate}
  static final Class<RepositoryContextDependencies> CLASS = Class<RepositoryContextDependencies>(null, PackageNames.DATA);

  /// {@template jl_ctx_repository_context_dependencies_context}
  /// The application context this resolver delegates to.
  ///
  /// Held privately and exposed by [getContext]; every resolve and lookup
  /// method forwards to it. It is final, so a resolver instance always points
  /// at the same context.
  ///
  /// ### See Also
  /// - [getContext]
  /// {@endtemplate}
  final ApplicationContext _context;

  /// {@template jl_ctx_repository_context_dependencies_constructor}
  /// Creates a resolver bound to the supplied [ApplicationContext].
  ///
  /// The constructor is `const` and stores the context without touching it, so
  /// it is cheap to build one per use instead of caching a resolver.
  ///
  /// ### See Also
  /// - [RepositoryContextDependencies]
  /// {@endtemplate}
  const RepositoryContextDependencies(this._context);

  /// {@template jl_ctx_repository_context_dependencies_get_context}
  /// Returns the application context this resolver was created with.
  ///
  /// Use it when you need to make calls that this wrapper does not expose,
  /// rather than holding a second reference to the same context.
  ///
  /// ### Returns
  /// The exact [ApplicationContext] passed to the constructor; never `null`.
  ///
  /// ### See Also
  /// - [_context]
  /// {@endtemplate}
  ApplicationContext getContext() => _context;

  /// {@template jl_ctx_repository_context_dependencies_resolve_nullable}
  /// Returns the pod registered for [type], or `null` when there is none.
  ///
  /// It checks `containsType` first and only then calls `get`, so a missing type
  /// is not an error. This is the building block for optional collaborators,
  /// such as the dialect, the auditor provider or a database client in the
  /// repository context.
  ///
  /// ### Parameters
  /// - [type]: reflective handle of the requested type.
  ///
  /// ### Returns
  /// The pod instance, or `null` when the context does not contain [type].
  ///
  /// ### See Also
  /// - [resolve]
  /// {@endtemplate}
  Future<T?> resolveNullable<T>(Class<T> type) async {
    if (!await _context.containsType(type)) return null;
    return _context.get(type);
  }

  /// {@template jl_ctx_repository_context_dependencies_resolve}
  /// Returns the pod for [type], falling back to [fallback] when absent.
  ///
  /// The fallback is a factory, so it only runs when the type is missing; use it
  /// for shared defaults such as a default registry's shared instance. Errors
  /// thrown by the fallback propagate to the caller.
  ///
  /// ### Parameters
  /// - [type]: reflective handle of the requested type.
  /// - [fallback]: builds the value when no pod is registered.
  ///
  /// ### Returns
  /// The pod, or the result of [fallback].
  ///
  /// ### See Also
  /// - [resolveNullable]
  /// {@endtemplate}
  Future<T> resolve<T>(Class<T> type, T Function() fallback) async => await resolveNullable(type) ?? fallback();

  /// {@template jl_ctx_repository_context_dependencies_pods_of}
  /// Returns every pod assignable to [type], keyed by pod name.
  ///
  /// Used to gather extension points that may have several implementations,
  /// such as data configurers or context participants. Callers that care about
  /// order must sort the returned values themselves.
  ///
  /// ### Parameters
  /// - [type]: reflective handle of the common assignable type.
  /// - [allowEagerInit]: when `true`, pods that are registered but not yet
  ///   instantiated are created before being returned. Leave it `false` to
  ///   only see pods that already exist as singletons.
  ///
  /// ### Returns
  /// A map from pod name to instance; empty when none is registered.
  ///
  /// ### Notes
  /// Extension points resolved from a lifecycle callback (such as
  /// [RepositoryContextParticipant]s during repository-context startup) must
  /// pass `true`: their definitions are registered after the repository
  /// context, so they are not instantiated yet when the callback runs.
  ///
  /// ### See Also
  /// - [ApplicationContext]
  /// {@endtemplate}
  Future<Map<String, T>> podsOf<T>(Class<T> type, {bool allowEagerInit = false}) =>
    _context.getPodsOf<T>(type, allowEagerInit: allowEagerInit);

  @override
  List<Object?> equalizedProperties() => [_context];
}