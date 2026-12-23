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

import 'dart:math';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/context.dart';
import 'package:meta/meta.dart';

import '../../annotation/id.dart';
import '../../annotation/inheritance.dart';
import '../../annotation/relationships.dart';
import '../../dialect/base/database_dialect.dart';
import '../../dialect/base/document_dialect.dart';
import '../../driver/client/database_client.dart';
import '../../driver/mapping/entity_row_mapper.dart';
import '../../exception/concurrency_exception.dart';
import '../../exception/mapping_exception.dart';
import '../../exception/result_exception.dart';
import '../../annotation/value_generation.dart';
import '../../callback/domain/domain_events_publisher.dart';
import '../../id_generation/default_identifier_generation_context.dart';
import '../../id_generation/identifier_generator.dart';
import '../../mapping/auditor_aware.dart';
import '../../mapping/column_metadata.dart';
import '../../mapping/default_type_converter_registry.dart';
import '../../mapping/entity_metadata.dart';
import '../../mapping/entity_metadata_registry.dart';
import '../../mapping/relationship_metadata.dart';
import '../../mapping/type_converter_registry.dart';
import '../../paging/page.dart';
import '../../paging/pageable.dart';
import '../../paging/simple_page.dart';
import '../../paging/sort.dart';
import '../../persistence/persistence_context_holder.dart';
import '../../persistence/collection_change.dart';
import '../../persistence/entity_state.dart';
import '../../persistence/context/persistence_context.dart';
import '../../persistence/reference/document_reference_resolver.dart';
import '../../query/part.dart';
import '../../query/part_tree.dart';
import '../../query/query_criteria.dart';
import '../../transaction/holder/zone_transaction_holder.dart';
import '../../value_generation/default_value_generation_context.dart';
import '../../value_generation/value_generator.dart';
import '../jetleaf_repository.dart';
import '../marker/persistable.dart';
import 'hierarchy_write_plan.dart';

part 'abstract_repository.dart';
part 'abstract_crud_repository.dart';

/// {@template jetleaf_simple_jetleaf_repository}
/// The default, fully functional repository implementation.
///
/// [SimpleJetleafRepository] extends [JetleafRepository] with real data access:
/// it maps entities to rows or documents, renders statements through a
/// [DatabaseDialect], executes them through a [DatabaseClient], and applies
/// auditing and optimistic locking. It is both a ready-to-use implementation
/// and the extensibility seam: an application can subclass it to add
/// company-wide helpers, and [RepositoryFactorySupport] can plug a custom base
/// implementation into every repository.
///
/// ### Composition
/// The class is split across part files:
/// - [AbstractRepository] owns the state (metadata, client, dialect,
///   converters, row mapper, auditor) and the low-level fetch/count helpers.
/// - [AbstractCrudRepository] implements the save, update, delete and read
///   operations, including id generation and auditing.
/// - This file adds the derived-query execution methods shared with the
///   proxy.
///
/// ### Execution model
/// - Inside a `@Transactional` boundary, statements run on the ambient
///   transaction's connection, zone-bound through [ZoneTransactionHolder].
/// - Otherwise each operation uses the [DatabaseClient] passed at
///   construction.
///
/// ### Auditing and optimistic locking
/// - `@CreatedDate` and `@LastModifiedDate` are stamped automatically.
/// - `@CreatedBy` and `@LastModifiedBy` are populated through [AuditorAware]
///   when one is configured.
/// - `@DataVersion` is incremented on update, and the version predicate guards
///   concurrent writes ([OptimisticLockException] on mismatch).
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type. |
/// | `ID` | The identifier type. |
///
/// ### Example
/// ```dart
/// final repository = factory.createSimple<User, String>();
/// final user = await repository.findById('user-1');
/// ```
///
/// ### See Also
/// - [JetleafRepository] for the contract.
/// - [RepositoryFactorySupport] for wiring.
/// {@endtemplate}
@Generic(SimpleJetleafRepository)
class SimpleJetleafRepository<T, ID> extends AbstractCrudRepository<T, ID> {
  /// {@template jetleaf_simple_jetleaf_repository_class}
  /// Reflective [Class] handle for [SimpleJetleafRepository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<SimpleJetleafRepository> CLASS = Class<SimpleJetleafRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_simple_jetleaf_repository_constructor}
  /// Creates a repository over the given infrastructure.
  ///
  /// ### Parameters
  /// - [metadata]: the entity mapping.
  /// - [client]: the fallback client used outside a transaction.
  /// - [dialect]: the rendering dialect.
  /// - [converters]: the converter registry; defaults to the shared instance.
  /// - [auditorAware]: the optional auditing provider.
  ///
  /// All arguments are forwarded to [AbstractCrudRepository].
  /// {@endtemplate}
  SimpleJetleafRepository(
    super.metadata,
    super.client,
    super.dialect, {
    super.converters,
    super.auditorAware,
    super.eventBus,
  });

  // =========================================================================
  // Derived-query execution (shared with DynamicRepositoryProxy)
  // =========================================================================

  /// {@template jetleaf_simple_jetleaf_repository_execute_query_list}
  /// Executes a derived [tree] with ordered [values] and maps rows to
  /// entities.
  ///
  /// ### Parameters
  /// - [tree]: the parsed method name.
  /// - [values]: the bound positional values, in part order.
  /// - [sort]: an explicit ordering; a page's sort, when present, wins.
  /// - [pageable]: an optional page; when paged, its size and offset bound the
  ///   query.
  ///
  /// ### Returns
  /// The mapped entities, in result order.
  ///
  /// ### Behavior
  /// Builds select criteria through [_buildCriteria] and fetches them. Sort
  /// precedence is the page's sort, then [sort], then the tree's `OrderBy`.
  /// The limit is the page size when paged, otherwise the tree limit.
  /// {@endtemplate}
  Future<List<T>> executeQueryList(
    PartTree tree,
    List<Object?> values, {
    Sort? sort,
    Pageable? pageable,
  }) async {
    final criteria = _buildCriteria(QueryType.select, tree, values, sort, pageable);
    return _fetchRows(criteria);
  }

  /// {@template jetleaf_simple_jetleaf_repository_execute_query_stream}
  /// Executes a derived [tree] with ordered [values] and streams the mapped
  /// entities.
  ///
  /// It is the cursor-backed counterpart of [executeQueryList]: the criteria
  /// are built exactly the same way, but the rows are read through
  /// [AbstractRepository.streamCriteria] instead of being materialized, so
  /// nothing runs before the stream is listened to and each entity is yielded
  /// as it arrives.
  ///
  /// ### Parameters
  /// - [tree]: the parsed method name.
  /// - [values]: the bound positional values, in part order.
  /// - [sort]: an explicit ordering; a page's sort, when present, wins.
  /// - [pageable]: an optional page; when paged, its size and offset bound the
  ///   query.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities, in result order.
  ///
  /// ### Notes
  /// Collection fetch paths are not hydrated while streaming; see
  /// [AbstractRepository.streamCriteria].
  /// {@endtemplate}
  Stream<T> executeQueryStream(
    PartTree tree,
    List<Object?> values, {
    Sort? sort,
    Pageable? pageable,
  }) {
    final criteria = _buildCriteria(QueryType.select, tree, values, sort, pageable);
    return streamCriteria(criteria);
  }

  /// {@template jetleaf_simple_jetleaf_repository_execute_criteria_stream}
  /// Streams the entities matching an already-built [criteria].
  ///
  /// Used by callers that build a [QueryCriteria] directly (query-by-example,
  /// the proxy) and want incremental delivery instead of a list.
  ///
  /// ### Parameters
  /// - [criteria]: the query to run.
  ///
  /// ### Returns
  /// A single-subscription stream of mapped entities.
  /// {@endtemplate}
  Stream<T> executeCriteriaStream(QueryCriteria criteria) => streamCriteria(criteria);

  /// {@template jetleaf_simple_jetleaf_repository_execute_criteria}
  /// Executes an already-built [criteria] and maps its rows.
  ///
  /// Used by higher-level repository features (such as query-by-example) that
  /// build a [QueryCriteria] directly instead of going through a [PartTree].
  /// The criteria already carry the metadata, predicate, values, sort, limit
  /// and offset, so nothing is derived here; the rows are fetched and mapped
  /// with the repository's row mapper.
  ///
  /// ### Parameters
  /// - [criteria]: the query to run.
  ///
  /// ### Returns
  /// The mapped entities, in result order.
  /// {@endtemplate}
  Future<List<T>> executeCriteria(QueryCriteria criteria) => _fetchRows(criteria);

  /// {@template jetleaf_simple_jetleaf_repository_execute_query_one}
  /// Executes a derived [tree] expecting at most one row.
  ///
  /// ### Parameters
  /// - [tree]: the parsed method name.
  /// - [values]: the bound positional values.
  ///
  /// ### Returns
  /// The single mapped entity, or `null` when nothing matched.
  ///
  /// ### Throws
  /// [IncorrectResultSizeDataAccessException] when more than one row matches.
  ///
  /// ### Behavior
  /// It caps the query at two rows - enough to detect a violation without
  /// loading the whole result set.
  /// {@endtemplate}
  Future<T?> executeQueryOne(PartTree tree, List<Object?> values) async {
    final criteria = _buildCriteria(QueryType.select, tree, values, null, null).copyWith(limit: 2);
    final rows = await _fetchRows(criteria);

    if (rows.length > 1) {
      throw IncorrectResultSizeDataAccessException(
        'Expected at most one ${_metadata.getSimpleName()}, got ${rows.length}',
        1,
        rows.length,
      );
    }

    return rows.isEmpty ? null : rows.first;
  }

  /// {@template jetleaf_simple_jetleaf_repository_execute_query_count}
  /// Executes a derived count [tree].
  ///
  /// ### Parameters
  /// - [tree]: the parsed method name; its predicate is used.
  /// - [values]: the bound positional values.
  ///
  /// ### Returns
  /// The number of matching entities.
  ///
  /// ### Behavior
  /// Builds count criteria and delegates to [countByCriteria]. Sort, limit and
  /// offset are not part of a count.
  /// {@endtemplate}
  Future<int> executeQueryCount(PartTree tree, List<Object?> values) async {
    final criteria = _buildCriteria(QueryType.count, tree, values, null, null);
    return countByCriteria(criteria);
  }

  /// {@template jetleaf_simple_jetleaf_repository_execute_query_exists}
  /// Executes a derived exists [tree].
  ///
  /// ### Parameters
  /// - [tree]: the parsed method name.
  /// - [values]: the bound positional values.
  ///
  /// ### Returns
  /// `true` when at least one row matches.
  ///
  /// ### Behavior
  /// Builds exists criteria and fetches them. The SQL dialect renders an
  /// exists probe as `SELECT 1 ... LIMIT 1`, so this checks whether the result
  /// is non-empty without loading entities.
  /// {@endtemplate}
  Future<bool> executeQueryExists(PartTree tree, List<Object?> values) async {
    final criteria = _buildCriteria(QueryType.exists, tree, values, null, null);
    final rows = await _fetchRows(criteria);
    return rows.isNotEmpty;
  }

  /// {@template jetleaf_simple_jetleaf_repository_execute_query_delete}
  /// Executes a derived delete [tree].
  ///
  /// ### Parameters
  /// - [tree]: the parsed method name.
  /// - [values]: the bound positional values.
  ///
  /// ### Returns
  /// The number of deleted rows or documents.
  ///
  /// ### Behavior
  /// A document dialect deletes by the rendered filter. A SQL dialect renders
  /// the delete statement and executes it with its parameters.
  /// {@endtemplate}
  Future<int> executeQueryDelete(PartTree tree, List<Object?> values) async {
    final criteria = _buildCriteria(QueryType.delete, tree, values, null, null);

    if (_dialect is DocumentDialect) {
      final filter = _dialect.buildFilterDocument(criteria);
      return getActiveClient().deleteDocuments(_metadata.getTableName(), filter);
    }

    final strategy = _metadata.getInheritanceStrategy();
    final multiTable = strategy == InheritanceType.joined ||
        (strategy == InheritanceType.tablePerClass && _metadata.getRootEntityType() == null);
    if (multiTable) {
      // One DELETE cannot span a joined hierarchy or a table-per-class root.
      // Select the matching owners and reuse the fan-out that removes
      // collection/join rows and each hierarchy table leaf-to-root.
      final matches = await _fetchRows(
        QueryCriteria.select(
          metadata: _metadata,
          predicate: criteria.getPredicate(),
          values: criteria.getValues(),
        ),
      );
      final ids = matches.map(readId).whereType<ID>().toList(growable: false);
      if (ids.isEmpty) return 0;
      await _deleteAllByIds(ids);
      return ids.length;
    }

    final rendered = _dialect.renderQuery(criteria);
    return getActiveClient().execute(
      rendered.getSql(),
      parameters: rendered.getParameters(),
    );
  }

  /// {@template jetleaf_simple_jetleaf_repository_build_criteria}
  /// Builds criteria for one derived query.
  ///
  /// ### Parameters
  /// - [type]: the statement kind.
  /// - [tree]: the parsed method name, for the predicate, sort, limit and
  ///   distinct flag.
  /// - [values]: the bound positional values.
  /// - [sort]: an explicit ordering, overridden by a paged [pageable].
  /// - [pageable]: an optional page.
  ///
  /// ### Returns
  /// Criteria with:
  /// - the page's sort when sorted, else [sort], else the tree sort - applied
  ///   only to select;
  /// - the page size when paged, else the tree limit;
  /// - the page offset when paged;
  /// - distinct only for select.
  /// {@endtemplate}
  QueryCriteria _buildCriteria(
    QueryType type,
    PartTree tree,
    List<Object?> values,
    Sort? sort,
    Pageable? pageable,
  ) {
    final effectiveSort = pageable?.getSort().isSorted() ?? false
      ? pageable!.getSort()
      : (sort ?? tree.getSort());

    return QueryCriteria(
      metadata: _metadata,
      type: type,
      predicate: tree.getPredicate(),
      values: values,
      sort: type == QueryType.select ? effectiveSort : Sort.UNSORTED,
      limit: pageable?.isPaged() ?? false
        ? pageable!.getPageSize()
        : tree.getLimit(),
      offset: pageable?.isPaged() ?? false ? pageable!.getOffset() : null,
      distinct: tree.isDistinct() && type == QueryType.select,
    );
  }
}