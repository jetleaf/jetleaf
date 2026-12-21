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

import '../annotation/query.dart';
import '../annotation/query_advanced.dart';
import '../mapping/entity_metadata.dart';
import './lock_mode.dart';
import './part_tree.dart';

/// {@template jetleaf_query_execution}
/// How a repository query method is resolved.
///
/// The mode decides which inputs are available: a derived query has a
/// [PartTree], a declared query has a `@Query` statement.
///
/// ### See Also
/// - [QueryMethod]
/// - [PartTree]
/// {@endtemplate}
enum QueryExecution {
  /// {@template jetleaf_query_query_execution_derived}
  /// Query derived from the method name via [PartTree].
  ///
  /// The predicate, ordering and limit all come from parsing the name.
  /// {@endtemplate}
  derived,

  /// {@template jetleaf_query_query_execution_declared}
  /// Query explicitly declared via `@Query`.
  ///
  /// The statement text is used as written (JQL is translated later by the
  /// repository proxy), and the method name is only used for parameter names.
  /// {@endtemplate}
  declared,
}

/// {@template jetleaf_return_kind}
/// The return type shape of a repository query method.
///
/// Resolution first asks the reflection model for the future's component type
/// and matches its simple name; if that fails it inspects the return type text
/// after unwrapping `Future`/`FutureOr`. An unrecognized type is [single].
///
/// ### See Also
/// - [QueryMethod.resolveReturnKind]
/// {@endtemplate}
enum ReturnKind {
  /// {@template jetleaf_query_return_kind_void}
  /// `Future<void>` - mutation with no result payload.
  ///
  /// Also covers a `Null` return type.
  /// {@endtemplate}
  void$,

  /// {@template jetleaf_query_return_kind_single}
  /// Single entity instance (`Future<T>` or `Future<T?>`).
  ///
  /// It is the fallback for any type that is not recognized as another kind.
  /// {@endtemplate}
  single,

  /// {@template jetleaf_query_return_kind_collection}
  /// Collection of entities (`Future<List<T>>`, `Future<Iterable<T>>`,
  /// `Future<Set<T>>` or `Future<Collection<T>>`).
  /// {@endtemplate}
  collection,

  /// {@template jetleaf_query_return_kind_page}
  /// Paginated `Page` result (`Future<Page<T>>`).
  ///
  /// The proxy runs a content query and a count query, and wraps both in a
  /// page object.
  /// {@endtemplate}
  page,

  /// {@template jetleaf_query_return_kind_slice}
  /// Paginated `Slice` result (`Future<Slice<T>>`).
  ///
  /// Like [page], but the total is not counted: the proxy reports the number
  /// of rows it fetched.
  /// {@endtemplate}
  slice,

  /// {@template jetleaf_query_return_kind_count}
  /// Integer count (`Future<int>` or `Future<long>`).
  ///
  /// The result is a number of matching rows, not entities.
  /// {@endtemplate}
  count,

  /// {@template jetleaf_query_return_kind_exists}
  /// Boolean existence flag (`Future<bool>`).
  ///
  /// The result is whether at least one row matches, not entities.
  /// {@endtemplate}
  exists,

  /// {@template jetleaf_query_return_kind_scalar}
  /// Numeric scalar (`Future<num>`, `Future<double>` or `Future<BigInt>`).
  ///
  /// The proxy executes a count query for it, so the first column of the first
  /// row is returned.
  /// {@endtemplate}
  scalar,

  /// {@template jetleaf_query_return_kind_stream}
  /// Streaming result (`Stream<T>`).
  ///
  /// The proxy executes the query as a collection and the generated method
  /// yields the rows as a stream. Streaming is a client-side view over a
  /// materialized result in this increment; no cursor is kept open.
  /// {@endtemplate}
  stream,
}

/// {@template jetleaf_query_method}
/// The analyzed form of one repository query method.
///
/// It pairs the reflective [Method] with everything needed to execute it:
/// - the target [EntityMetadata];
/// - either a parsed [PartTree] (derived) or a declared [Query];
/// - the optional [Modifying] annotation;
/// - the [QueryExecution] mode;
/// - the [ReturnKind] that decides the result shape.
///
/// Instances are created by [QueryMethod.of] and are immutable. Derivation
/// happens here: for a method without `@Query`, the factory parses the method
/// name and throws [QueryDerivationException] if it cannot.
///
/// ### See Also
/// - [PartTree]
/// - [Query]
/// - [ReturnKind]
/// - [QueryExecution]
/// {@endtemplate}
final class QueryMethod with EqualsAndHashCode {
  /// {@template jetleaf_query_query_method_class}
  /// Reflective [Class] handle for [QueryMethod].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<QueryMethod>()` comparisons and type lookups work without mirrors.
  /// {@endtemplate}
  static final Class<QueryMethod> CLASS = Class<QueryMethod>(null, PackageNames.DATA);

  /// {@template jetleaf_query_query_method_method_field}
  /// The reflected repository method.
  ///
  /// It supplies the name, the parameter list and the declared return type.
  ///
  /// A [Method] is the reflective handle for a member: name, parameter
  /// descriptors with their annotations, and declared return type.
  /// {@endtemplate}
  final Method _method;

  /// {@template jetleaf_query_query_method_metadata_field}
  /// The entity the repository manages.
  ///
  /// It describes the mapped `@Entity` - table, columns, relationships - and
  /// is used to resolve property paths and render statements.
  /// {@endtemplate}
  final EntityMetadata<dynamic> _metadata;

  /// {@template jetleaf_query_query_method_declared_query_field}
  /// The `@Query` annotation, or `null` for a derived method.
  ///
  /// A [Query] holds the statement text and the `nativeQuery` flag. It is
  /// non-null exactly when the method is declared.
  /// {@endtemplate}
  final Query? _declaredQuery;

  /// {@template jetleaf_query_query_method_modifying_field}
  /// The `@Modifying` annotation, or `null`.
  ///
  /// The annotation marks a declared query as a mutation and carries
  /// `clearAutomatically`. Its absence does not make the method a select; see
  /// [isModifying].
  /// {@endtemplate}
  final Modifying? _modifying;

  /// {@template jetleaf_query_query_method_tree_field}
  /// The parsed method name, or `null` for a declared query.
  ///
  /// The [PartTree] is the parsed AST of a derived name: subject, predicate,
  /// ordering and limit. It is `null` for declared queries.
  /// {@endtemplate}
  final PartTree? _tree;

  /// {@template jetleaf_query_query_method_execution_field}
  /// Whether the method is derived or declared.
  ///
  /// It tells the caller whether to use the tree or the declared query.
  /// {@endtemplate}
  final QueryExecution _execution;

  /// {@template jetleaf_query_query_method_return_kind_field}
  /// The classified return type shape.
  ///
  /// It captures the shape of the result - entity, collection, page, count,
  /// exists, scalar or void - which decides how the proxy shapes the raw
  /// result.
  /// {@endtemplate}
  final ReturnKind _returnKind;

  /// {@template jetleaf_query_query_method_constructor}
  /// Creates an analyzed method from already-resolved parts.
  ///
  /// Exactly one of [tree] and [declaredQuery] is non-null, matching
  /// [execution].
  ///
  /// ### Parameters
  /// - [method]: the reflected repository method being analyzed.
  /// - [metadata]: the entity the repository manages.
  /// - [declaredQuery]: the parsed `@Query`, or `null` for a derived method.
  /// - [modifying]: the `@Modifying` annotation, or `null`.
  /// - [tree]: the parsed method name, or `null` for a declared query.
  /// - [execution]: whether the method is declared or derived.
  /// - [returnKind]: the classified return type shape.
  ///
  /// {@macro jetleaf_query_method}
  /// {@endtemplate}
  const QueryMethod._({
    required Method method,
    required EntityMetadata<dynamic> metadata,
    required Query? declaredQuery,
    required Modifying? modifying,
    required PartTree? tree,
    required QueryExecution execution,
    required ReturnKind returnKind,
  })  : _method = method,
        _metadata = metadata,
        _declaredQuery = declaredQuery,
        _modifying = modifying,
        _tree = tree,
        _execution = execution,
        _returnKind = returnKind;

  /// {@template jetleaf_query_query_method_of}
  /// {@macro jetleaf_query_method}
  /// 
  /// Analyzes [method] against [metadata].
  ///
  /// ### Parameters
  /// - [method]: the repository method to inspect.
  /// - [metadata]: the entity the repository manages.
  ///
  /// ### Returns
  /// A method whose execution is [QueryExecution.declared] when the method
  /// carries `@Query`, and [QueryExecution.derived] otherwise.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the method has no `@Query` and its name
  /// cannot be parsed as a derived query.
  /// {@endtemplate}
  factory QueryMethod.of(Method method, EntityMetadata<dynamic> metadata) {
    final declaredQuery = method.getDirectAnnotation<Query>();
    final modifying = method.getDirectAnnotation<Modifying>();
    final returnKind = resolveReturnKind(method);

    if (declaredQuery != null) {
      return QueryMethod._(
        method: method,
        metadata: metadata,
        declaredQuery: declaredQuery,
        modifying: modifying,
        tree: null,
        execution: QueryExecution.declared,
        returnKind: returnKind,
      );
    }

    final named = metadata.getNamedQuery('${metadata.getSimpleName()}.${method.getName()}') ??
        metadata.getNamedQuery(method.getName());
    if (named != null) {
      return QueryMethod._(
        method: method,
        metadata: metadata,
        declaredQuery: Query(named),
        modifying: modifying,
        tree: null,
        execution: QueryExecution.declared,
        returnKind: returnKind,
      );
    }

    return QueryMethod._(
      method: method,
      metadata: metadata,
      declaredQuery: null,
      modifying: modifying,
      tree: PartTree.parse(method.getName(), metadata: metadata),
      execution: QueryExecution.derived,
      returnKind: returnKind,
    );
  }

  /// {@template jetleaf_query_query_method_get_method}
  /// Returns the reflective [Method].
  ///
  /// ### Returns
  /// The method supplied to [QueryMethod.of], with its parameters and return
  /// type.
  ///
  /// A [Method] is the reflective handle for a member: it exposes the name, the
  /// parameter descriptors (with their annotations) and the declared return
  /// type. Derivation and parameter binding both read it.
  /// {@endtemplate}
  Method getMethod() => _method;

  /// {@template jetleaf_query_query_method_get_metadata}
  /// Returns the target [EntityMetadata].
  ///
  /// ### Returns
  /// The entity metadata supplied to [QueryMethod.of].
  ///
  /// Entity metadata describes the mapped `@Entity` - table, columns,
  /// relationships - and is what resolves a property path or renders a
  /// statement.
  /// {@endtemplate}
  EntityMetadata<dynamic> getMetadata() => _metadata;

  /// {@template jetleaf_query_query_method_get_declared_query}
  /// Returns the `@Query` annotation, if declared.
  ///
  /// ### Returns
  /// The direct annotation, or `null` for a derived method.
  ///
  /// A [Query] carries the statement text and the `nativeQuery` flag. It is
  /// present exactly when [getExecution] is [QueryExecution.declared].
  /// {@endtemplate}
  Query? getDeclaredQuery() => _declaredQuery;

  /// {@template jetleaf_query_query_method_get_modifying}
  /// Returns the `@Modifying` annotation, if declared.
  ///
  /// ### Returns
  /// The direct annotation, or `null`. Note that a method can be modifying
  /// without it; see [isModifying].
  ///
  /// A [Modifying] marks a declared query as a mutation and carries
  /// `clearAutomatically`. Its absence does not mean the method is a select:
  /// see [isModifying].
  /// {@endtemplate}
  Modifying? getModifying() => _modifying;

  /// {@template jetleaf_query_query_method_get_lock}
  /// Returns the `@Lock` annotation of the method, or `null`.
  ///
  /// The proxy forwards its [LockModeType] to the rendered criteria so a
  /// pessimistic query acquires a row lock.
  /// {@endtemplate}
  Lock? getLock() => _method.getDirectAnnotation<Lock>();

  /// {@template jetleaf_query_query_method_get_entity_graph}
  /// Returns the `@EntityGraph` annotation of the method, or `null`.
  ///
  /// Its attribute paths are merged into the query's fetch paths by the
  /// proxy.
  /// {@endtemplate}
  EntityGraph? getEntityGraph() => _method.getDirectAnnotation<EntityGraph>();

  /// {@template jetleaf_query_query_method_get_tree}
  /// Returns the parsed [PartTree] for derived queries, or `null` for
  /// `@Query`-declared methods.
  ///
  /// ### Returns
  /// The tree when [getExecution] is [QueryExecution.derived].
  ///
  /// The [PartTree] is the parsed AST of a derived method name: subject,
  /// predicate, ordering and limit. It is `null` for declared queries.
  /// {@endtemplate}
  PartTree? getTree() => _tree;

  /// {@template jetleaf_query_query_method_get_execution}
  /// Returns the [QueryExecution] mode (`derived` or `declared`).
  ///
  /// ### Returns
  /// Which input - the tree or the declared query - should be used.
  ///
  /// It tells the caller which input to use: the [getTree] for
  /// [QueryExecution.derived] or the [getDeclaredQuery] for
  /// [QueryExecution.declared].
  /// {@endtemplate}
  QueryExecution getExecution() => _execution;

  /// {@template jetleaf_query_query_method_get_return_kind}
  /// Returns the semantic [ReturnKind] of the method.
  ///
  /// ### Returns
  /// The shape resolved from the declared return type; see
  /// [resolveReturnKind].
  ///
  /// It captures the shape of the result - entity, collection, page, count,
  /// exists, scalar or void - which decides how the proxy shapes the raw
  /// result.
  /// {@endtemplate}
  ReturnKind getReturnKind() => _returnKind;

  /// {@template jetleaf_query_query_method_get_name}
  /// Returns the method name.
  ///
  /// ### Returns
  /// The simple name of the reflected method, used for derivation and error
  /// messages.
  ///
  /// It is the simple method name, used for derivation, error messages and
  /// diagnostics.
  /// {@endtemplate}
  String getName() => _method.getName();

  /// {@template jetleaf_query_query_method_is_modifying}
  /// Returns `true` if this method executes a data-modifying statement.
  ///
  /// ### Returns
  /// `true` when any of these holds:
  /// - `@Modifying` is present;
  /// - the derived subject is delete/remove;
  /// - the declared query starts (after trimming) with `update`, `delete`,
  ///   `insert` or `merge`, case-insensitively.
  /// {@endtemplate}
  bool isModifying() {
    final query = _declaredQuery;
    return _modifying != null || (_tree?.isDelete() ?? false) || (query != null && _isMutationSql(query.value));
  }

  /// {@template jetleaf_query_query_method_is_count_query}
  /// Returns `true` if this method is a derived `count` query.
  ///
  /// ### Returns
  /// `true` only for a derived query whose subject is `count`. A declared
  /// query always returns `false`, even when it selects a count.
  /// {@endtemplate}
  bool isCountQuery() => _tree?.isCount() ?? false;

  /// {@template jetleaf_query_query_method_is_mutation_sql}
  /// Whether [value] begins with a mutation keyword.
  ///
  /// Trims leading whitespace, lowercases, then checks for `update`, `delete`,
  /// `insert` or `merge`. It is a prefix check, not a full parse.
  ///
  /// ### Parameters
  /// - [value]: the declared statement text.
  ///
  /// ### Returns
  /// `true` when the trimmed statement starts with a mutation keyword.
  /// {@endtemplate}
  static bool _isMutationSql(String value) {
    final trimmed = value.trimLeft().toLowerCase();
    return trimmed.startsWith('update') ||
        trimmed.startsWith('delete') ||
        trimmed.startsWith('insert') ||
        trimmed.startsWith('merge');
  }

  /// {@template jetleaf_query_query_method_resolve_return_kind}
  /// Resolves the [ReturnKind] of [method] from its declared return type.
  ///
  /// ### Parameters
  /// - [method]: the method whose return type is classified.
  ///
  /// ### Returns
  /// One of the [ReturnKind] values. The component type of the future is
  /// matched by simple name first (`List`, `Page`, `int`, `bool`, ...); if
  /// that is unavailable, the raw return type text is unwrapped and matched.
  /// Anything unrecognized is [ReturnKind.single].
  /// {@endtemplate}
  static ReturnKind resolveReturnKind(Method method) {
    final rawReturn = method.getReturnType().toString().trim();
    if (rawReturn.startsWith('Stream<')) {
      return ReturnKind.stream;
    }

    try {
      final component = method.componentType<dynamic>();
      if (component != null) {
        final name = component.getSimpleName();
        if (name == 'List' || name == 'Iterable' || name == 'Set' || name == 'Collection') {
          return ReturnKind.collection;
        }
        if (name == 'Page') return ReturnKind.page;
        if (name == 'Slice') return ReturnKind.slice;
        if (name == 'int' || name == 'long') return ReturnKind.count;
        if (name == 'bool') return ReturnKind.exists;
        if (name == 'num' || name == 'double' || name == 'BigInt') {
          return ReturnKind.scalar;
        }
        return ReturnKind.single;
      }
    } catch (_) {
      // Fallback to return type string inspection.
    }

    final raw = method.getReturnType().toString();
    final inner = _unwrapFuture(raw).replaceAll(' ', '');

    if (inner == 'void' || inner == 'Null') return ReturnKind.void$;
    if (inner.startsWith('List<') || inner.startsWith('Iterable<') || inner.startsWith('Set<') || inner.startsWith('Collection<')) {
      return ReturnKind.collection;
    }
    if (inner.startsWith('Page<')) return ReturnKind.page;
    if (inner.startsWith('Slice<')) return ReturnKind.slice;
    if (inner == 'int' || inner == 'long') return ReturnKind.count;
    if (inner == 'bool') return ReturnKind.exists;
    if (inner.startsWith('num') || inner.startsWith('double') || inner.startsWith('BigInt')) {
      return ReturnKind.scalar;
    }

    return ReturnKind.single;
  }

  /// {@template jetleaf_query_query_method_unwrap_future}
  /// Strips nested `Future<...>` and `FutureOr<...>` wrappers from [raw].
  ///
  /// ### Parameters
  /// - [raw]: a return type rendered as text.
  ///
  /// ### Returns
  /// The innermost type text, trimmed. A type without a future wrapper is
  /// returned unchanged.
  /// {@endtemplate}
  static String _unwrapFuture(String raw) {
    var current = raw.trim();
    while (true) {
      if (current.startsWith('Future<') && current.endsWith('>')) {
        current = current.substring('Future<'.length, current.length - 1).trim();
        continue;
      }
      if (current.startsWith('FutureOr<') && current.endsWith('>')) {
        current = current.substring('FutureOr<'.length, current.length - 1).trim();
        continue;
      }
      return current;
    }
  }

  @override
  List<Object?> equalizedProperties() => [
    _method,
    _metadata.getEntityType(),
    _execution,
    _returnKind,
  ];

  @override
  String toString() => 'QueryMethod(${_method.getName()}; execution: $_execution; return: $_returnKind)';
}