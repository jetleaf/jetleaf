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

/// {@template jetleaf_data_repository_library}
/// 🗄 **Jetleaf Repository Contracts & Runtime Library**
///
/// The repository hierarchy, dynamic proxy/executor runtime and default
/// repository implementation:
/// - **Contracts**: [Repository], [CrudRepository], [ListCrudRepository],
///   [PagingAndSortRepository], [ListPagingAndSortRepository] and
///   [JetleafRepository].
/// - **Runtime**: [RepositoryExecutor], [DefaultRepositoryExecutor] and
///   [RepositoryFactorySupport] dispatch intercepted method calls.
/// - **Implementations**: [SimpleJetleafRepository] and [ProxyableRepository].
/// - **Pooling facade**: [PoolLeasingDatabaseClient], which leases one
///   connection per operation from a `ConnectionFactory`.
/// - **Markers and helpers**: [Persistable], [Streamable], [Window],
///   [RepositoryQueryLookupStrategy] and [GeneratedRepositoryDescriptor].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/annotation.dart';
/// import 'package:jetleaf_data/repository.dart';
///
/// @Repository()
/// abstract class UserRepository extends JetleafRepository<User, String> {
///   Future<User?> findByEmail(String email);
/// }
/// ```
/// {@endtemplate}
library;

import 'package:jetleaf_core/lang.dart';

import './src/paging/page.dart';
import './src/paging/pageable.dart';
import './src/paging/simple_page.dart';
import './src/repository/crud_repository.dart';
import './src/repository/executor/repository_executor.dart';

export './src/repository/crud_repository.dart';
export './src/repository/executor/default_repository_executor.dart';
export './src/repository/generated_repository_descriptor.dart';
export './src/repository/marker/persistable.dart';
export './src/repository/marker/streamable.dart';
export './src/repository/marker/window.dart';
export './src/repository/query_lookup_strategy.dart';
export './src/repository/jetleaf_repository.dart';
export './src/repository/paging_and_sort_repository.dart';
export './src/repository/executor/repository_executor.dart';
export './src/repository/factory_support/repository_factory_support.dart';
export './src/repository/proxyable/proxyable_repository.dart';
export './src/repository/core/simple_jetleaf_repository.dart';

/// {@template jetleaf_repository}
/// The base of every repository contract.
///
/// It holds the optional [RepositoryExecutor] and the entity type information,
/// and provides the query entry points that repository methods call. The CRUD,
/// paging and batch contracts extend it:
/// [CrudRepository], [ListCrudRepository], [PagingAndSortRepository],
/// [ListPagingAndSortRepository] and [JetleafRepository], with
/// [SimpleJetleafRepository] as the default implementation.
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
///
/// ### How a query runs
/// A repository method calls [query], [queryIterable], [queryStream],
/// [queryList] or [querySet]. The runtime proxy has bound the intercepted invocation in the
/// current zone, and the [executor] dispatches it: it parses the method name or
/// reads `@Query`, binds the arguments, renders the statement and maps the
/// rows. Outside an intercepted call there is no invocation, so the executor
/// returns nothing.
///
/// ### Executor lifecycle
/// The executor is optional. The repository factory or an aware processor
/// assigns it after construction; without one, the query methods return
/// neutral values (`null`, an empty iterable) instead of throwing.
///
/// ### Example
/// ```dart
/// @Repository()
/// abstract class UserRepository extends Repository<User, String> {
///   Future<User?> findByEmail(String email);
/// }
/// ```
/// {@endtemplate}
@Generic(Repository)
abstract class Repository<T, ID> {
  /// {@template jetleaf_repository_class_handle}
  /// Reflective [Class] handle for [Repository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<Repository> CLASS = Class<Repository>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_executor_field}
  /// The executor that performs repository operations, or `null`.
  ///
  /// It is the strategy that turns a bound method invocation into a statement
  /// and a result. The repository factory or an aware processor assigns it;
  /// application code normally does not. Changing it affects subsequent query
  /// calls only.
  /// {@endtemplate}
  RepositoryExecutor? executor;

  /// {@template jetleaf_repository_get_executor}
  /// Returns the assigned [RepositoryExecutor], or `null` if none is set.
  ///
  /// Query methods use it to dispatch; without one they return neutral values.
  /// {@endtemplate}
  RepositoryExecutor? getExecutor() => executor;

  /// {@template jetleaf_repository_set_executor}
  /// Sets the [RepositoryExecutor] used to perform repository operations.
  ///
  /// Passing `null` detaches the executor, so later queries return neutral
  /// values. The value is not validated; the assignment affects subsequent
  /// calls only.
  /// {@endtemplate}
  void setExecutor(RepositoryExecutor? executor) {
    this.executor = executor;
  }

  /// {@template jetleaf_repository_query}
  /// Executes the current repository invocation and returns one result.
  ///
  /// ### Type parameters
  /// - [U]: the expected result type. The executor casts to it, so a mismatch
  ///   surfaces as a cast error.
  ///
  /// ### Returns
  /// The single result, or `null` when no executor is attached, no invocation
  /// is bound, or nothing matched. It never throws for absence.
  ///
  /// ### Example
  /// ```dart
  /// Future<User?> findByEmail(String email) async => query();
  /// ```
  /// {@endtemplate}
  Future<U?> query<U>() async {
    final activeExecutor = getExecutor();
    if (activeExecutor == null) {
      return null;
    }
    return activeExecutor.execute<U>(this);
  }

  /// {@template jetleaf_repository_query_iterable}
  /// Executes the current repository invocation and returns multiple results.
  ///
  /// It backs [queryList] and [querySet].
  ///
  /// ### Type parameters
  /// - [U]: the element type.
  ///
  /// ### Returns
  /// An iterable of results, empty when no executor is attached, no invocation
  /// is bound, or nothing matched.
  /// {@endtemplate}
  Future<Iterable<U>> queryIterable<U>() async {
    final activeExecutor = getExecutor();
    if (activeExecutor == null) {
      return [];
    }
    return activeExecutor.executeIterable<U>(this);
  }

  /// {@template jetleaf_repository_query_stream}
  /// Executes the current repository invocation and returns its results as a
  /// stream.
  ///
  /// Unlike [queryIterable], which resolves the whole result before it
  /// completes, this returns a lazy stream: the statement is not rendered or
  /// executed until the returned stream is listened to, and each element is
  /// delivered as it is read. Repository methods that declare a `Stream<U>`
  /// return type use it, so a large result can be consumed incrementally and a
  /// cancelled subscription stops reading.
  ///
  /// The backing executor opens a `QueryCursor` through
  /// `DatabaseClient.openCursor`, maps each row to the entity as it arrives and
  /// closes the cursor when the stream completes, fails or is cancelled.
  /// Drivers without a native cursor still work: `openCursor` materializes the
  /// result and the cursor walks it, so the API is identical but memory use is
  /// that of the full result set.
  ///
  /// ### Type parameters
  /// - [U]: the element type. It is preserved end to end, so a `Stream<User>`
  ///   yields `User` instances rather than `dynamic`.
  ///
  /// ### Returns
  /// A single-subscription stream of results, empty when no executor is
  /// attached or no invocation is bound.
  ///
  /// ### See Also
  /// - [queryIterable] for an eagerly resolved collection.
  /// - `RowCursor` for the cursor contract.
  /// {@endtemplate}
  Stream<U> queryStream<U>() {
    final activeExecutor = getExecutor();
    if (activeExecutor == null) {
      return const Stream.empty();
    }
    return activeExecutor.executeStream<U>(this);
  }

  /// {@template jetleaf_repository_query_list}
  /// Executes the current invocation and collects the results into a [List].
  ///
  /// ### Returns
  /// A new list built from [queryIterable]; empty when nothing matched.
  /// {@endtemplate}
  Future<List<U>> queryList<U>() async => List.from(await queryIterable<U>());

  /// {@template jetleaf_repository_query_set}
  /// Executes the current invocation and collects the results into a [Set].
  ///
  /// ### Returns
  /// A new set built from [queryIterable]; duplicates are removed and order
  /// is not preserved.
  /// {@endtemplate}
  Future<Set<U>> querySet<U>() async => Set.from(await queryIterable<U>());

  /// {@template jetleaf_repository_create_page}
  /// Creates a strongly typed [Page] for this repository's entity type.
  ///
  /// The proxy engine runs with erased metadata and can only build a
  /// `SimplePage<dynamic>`. This method is declared on `Repository<T, ID>` and
  /// is invoked on an instance whose type arguments are reified (for example
  /// `JetleafRepository<Account, String>`), so the page it constructs is a real
  /// `Page<T>`. It is used as the page factory of the executor.
  ///
  /// ### Parameters
  /// - [rows]: raw mapped entities.
  /// - [pageable]: the request metadata.
  /// - [total]: the total number of matching rows.
  ///
  /// ### Returns
  /// A [SimplePage] of [T] over a fixed-length copy of [rows].
  ///
  /// ### Throws
  /// A cast error if a row is not a [T].
  /// {@endtemplate}
  Page<T> createPage(Iterable<dynamic> rows, Pageable pageable, int total) =>
      SimplePage<T>(rows.cast<T>().toList(growable: false), pageable, total);

  /// {@template jetleaf_repository_get_dart_type}
  /// Returns the [Class] representing the entity type [T].
  ///
  /// It relies on the instance being reified, so `Class<T>()` carries the real
  /// entity type rather than `dynamic`. Use it for registry lookups and generic
  /// inference.
  /// {@endtemplate}
  Class<T> getDartType() => Class<T>();

  /// {@template jetleaf_repository_get_id_type}
  /// Returns the [Class] representing the ID type [ID].
  ///
  /// The mirror-free counterpart of [getId], used where a `Class` is required.
  /// {@endtemplate}
  Class<ID> getIdType() => Class<ID>();

  /// {@template jetleaf_repository_get_type}
  /// Returns the Dart runtime [Type] of the entity [T].
  ///
  /// The repository factory uses it to resolve metadata and to key its cache.
  /// {@endtemplate}
  Type getType() => T;

  /// {@template jetleaf_repository_get_id}
  /// Returns the Dart runtime [Type] of the entity identifier [ID].
  ///
  /// It is informational: the identifier type does not select the dialect.
  /// {@endtemplate}
  Type getId() => ID;
}