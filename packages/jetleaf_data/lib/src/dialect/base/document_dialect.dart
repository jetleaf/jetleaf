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

import '../../driver/execution/statement_options.dart';
import '../../mapping/entity_metadata.dart';
import '../../paging/sort.dart';
import '../../query/query_criteria.dart';
import './database_dialect.dart';
import './document_type_mapper.dart';

/// {@template jetleaf_document_dialect}
/// Abstract base class for document-oriented NoSQL dialects (MongoDB,
/// DocumentDB, DynamoDB and similar engines).
///
/// It extends [DatabaseDialect] with the document-specific building blocks:
/// translating a [QueryCriteria], a [Sort] and an [EntityMetadata] into
/// structured filter, sort, insert, update and id-filter documents that a
/// document client executes.
///
/// A concrete dialect supplies its own [DocumentTypeMapper] and implements the
/// document builders. [isRelational] is fixed to `false` here, so callers can
/// branch on the storage family without knowing the engine.
///
/// ### Contract and invariants
/// - [isRelational] always returns `false` for this family.
/// - [getTypeMapper] must return a [DocumentTypeMapper], never a SQL mapper.
/// - The builders return plain maps keyed by document field name; they never
///   execute anything.
///
/// ### See Also
/// - [DatabaseDialect]
/// - [DocumentTypeMapper]
/// - `SqlDialect`
/// {@endtemplate}
abstract class DocumentDialect extends DatabaseDialect {
  /// {@template jetleaf_document_dialect_class}
  /// Reflective [Class] handle for [DocumentDialect].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor: it names a Dart type and
  /// its package. It identifies this dialect family in the materialized
  /// runtime registry, so `Class<DocumentDialect>()` comparisons and lookups
  /// work without mirrors.
  ///
  /// ### See Also
  /// - [DocumentDialect]
  /// {@endtemplate}
  static final Class<DocumentDialect> CLASS = Class<DocumentDialect>(null, PackageNames.DATA);

  /// {@template jetleaf_document_dialect_constructor}
  /// Creates a document dialect.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: forwarded to [DatabaseDialect] to resolve related
  ///   entity metadata. When omitted, [getMetadataRegistry] falls back to the
  ///   shared runtime registry.
  ///
  /// ### Notes
  /// The constructor is `const`: a dialect holds no connection state, only the
  /// optional registry reference.
  /// {@endtemplate}
  const DocumentDialect([super.metadataRegistry]);

  @override
  bool isRelational() => false;

  @override
  DocumentTypeMapper getTypeMapper();

  /// {@template jetleaf_document_dialect_build_filter_document}
  /// Builds the filter document for [criteria].
  ///
  /// ### Parameters
  /// - [criteria]: the dialect-agnostic query description; its predicate and
  ///   positional or named values supply the filter.
  ///
  /// ### Returns
  /// A document map such as `{'age': {'$gt': 18}}` that a document client
  /// passes as its query filter. An unconditional criteria yields an empty map.
  ///
  /// ### See Also
  /// - [buildIdFilter]
  /// - [QueryCriteria.getPredicate]
  /// {@endtemplate}
  Map<String, Object?> buildFilterDocument(QueryCriteria criteria);

  /// {@template jetleaf_document_dialect_build_sort_document}
  /// Builds the sort document (`{ field: 1 | -1 }`) for [sort] against
  /// [metadata].
  ///
  /// ### Parameters
  /// - [sort]: the ordering, a list of property/direction pairs.
  /// - [metadata]: resolves a Dart property name to its stored field name.
  ///
  /// ### Returns
  /// A map from document field to `1` (ascending) or `-1` (descending).
  /// [Sort.UNSORTED] yields an empty map.
  ///
  /// ### See Also
  /// - [Sort]
  /// {@endtemplate}
  Map<String, Object?> buildSortDocument(Sort sort, EntityMetadata<dynamic> metadata);

  /// {@template jetleaf_document_dialect_build_insert_document}
  /// Builds the document payload to insert for [metadata] from column-keyed
  /// [values].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity; supplies the field mapping.
  /// - [values]: values keyed by column/property name.
  ///
  /// ### Returns
  /// A document map ready for an insert, with generated or non-insertable
  /// columns omitted as the dialect decides.
  ///
  /// ### See Also
  /// - [buildUpdateDocument]
  /// {@endtemplate}
  Map<String, Object?> buildInsertDocument(EntityMetadata<dynamic> metadata, Map<String, Object?> values);

  /// {@template jetleaf_document_dialect_build_update_document}
  /// Builds the update document (for example `{ '$set': values }`) for
  /// [metadata].
  ///
  /// ### Parameters
  /// - [metadata]: the target entity; supplies the field mapping.
  /// - [values]: values keyed by column/property name.
  ///
  /// ### Returns
  /// A document map holding the update operators and the fields to change.
  ///
  /// ### See Also
  /// - [buildInsertDocument]
  /// {@endtemplate}
  Map<String, Object?> buildUpdateDocument(EntityMetadata<dynamic> metadata, Map<String, Object?> values);

  /// {@template jetleaf_document_dialect_build_id_filter}
  /// Builds the identifier (and optional optimistic-lock version) filter
  /// document for single-document update and delete operations.
  ///
  /// ### Parameters
  /// - [metadata]: the target entity; identifies the id and version columns.
  /// - [idValue]: the primary key value to match.
  /// - [versionValue]: the expected version, or `null` when no optimistic lock
  ///   applies.
  ///
  /// ### Returns
  /// A filter map such as `{'_id': id, 'version': version}`; the version entry
  /// is present only when [versionValue] is not `null`.
  ///
  /// ### See Also
  /// - [buildFilterDocument]
  /// {@endtemplate}
  Map<String, Object?> buildIdFilter(
    EntityMetadata<dynamic> metadata,
    Object? idValue,
    Object? versionValue,
  );

  /// {@template jetleaf_document_dialect_build_find_options}
  /// Maps the query hints of [criteria] onto document find options.
  ///
  /// The base implementation supports no hints: it returns
  /// [StatementOptions.defaults] when none are present and throws
  /// [UnsupportedOperationException] otherwise, so a hint is never dropped
  /// silently. An engine dialect overrides it to translate the hint names it
  /// understands; the MongoDB dialect maps `hint`, `comment` and `maxTimeMS`.
  ///
  /// ### Parameters
  /// - [criteria]: the query whose `@QueryHint` values should be applied.
  ///
  /// ### Returns
  /// Options carrying hints, a timeout or a row cap for the find.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when a hint name is not supported by this
  /// dialect.
  /// {@endtemplate}
  StatementOptions buildFindOptions(QueryCriteria criteria) {
    final hints = criteria.getQueryHints();
    if (hints.isEmpty) return StatementOptions.defaults;
    throw UnsupportedOperationException(
      '${getName()} does not support document query hint(s): '
      '${hints.keys.join(', ')}.',
    );
  }
}