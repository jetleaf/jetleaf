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

/// {@template jetleaf_firestore_order}
/// One ordering clause of a Firestore query: a field and a direction.
///
/// A [FirestoreQuery] holds an ordered list of these, applied from first to
/// last. The field name is the stored document field, not a Dart property, so a
/// caller that works from [EntityMetadata] must resolve the property first the
/// way `FirestoreDialect.buildSortDocument` does.
///
/// ### Contract and invariants
/// - Instances are immutable and value-equal through [EqualsAndHashCode].
/// - The field is never empty; the constructor rejects an empty or blank name
///   with [IllegalArgumentException].
///
/// ### See Also
/// - [FirestoreQuery]
/// {@endtemplate}
final class FirestoreOrder with EqualsAndHashCode {
  /// {@template jetleaf_firestore_order_class}
  /// Reflective [Class] handle for [FirestoreOrder].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it names a Dart type
  /// and the package it belongs to. It identifies this type in the materialized
  /// runtime registry so `Class<FirestoreOrder>()` comparisons and lookups work
  /// without mirrors. The handle is registered under [PackageNames.DATA] like
  /// the other data-layer descriptors.
  /// {@endtemplate}
  static final Class<FirestoreOrder> CLASS = Class<FirestoreOrder>(null, PackageNames.DATA);

  /// {@template jetleaf_firestore_order_field}
  /// The stored document field this clause orders by.
  ///
  /// It is read by [getField] and participates in equality. It is a plain field
  /// name; dotted names address nested map fields on transports that support
  /// them.
  /// {@endtemplate}
  final String _field;

  /// {@template jetleaf_firestore_order_descending}
  /// Whether the clause orders from greatest to smallest.
  ///
  /// `false` means ascending, which is also what a dialect sort document
  /// encodes as `1`; `true` corresponds to `-1`.
  /// {@endtemplate}
  final bool _descending;

  /// {@template jetleaf_firestore_order_constructor}
  /// Creates an ordering clause.
  ///
  /// ### Parameters
  /// - [field]: the stored document field to order by. It must not be blank.
  /// - [descending]: `true` for descending order; defaults to ascending.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [field] is empty or whitespace only.
  ///
  /// ### Example
  /// ```dart
  /// const newestFirst = FirestoreOrder('createdAt', descending: true);
  /// ```
  /// {@endtemplate}
  FirestoreOrder(this._field, {bool descending = false}) : _descending = descending {
    if (_field.trim().isEmpty) {
      throw IllegalArgumentException('FirestoreOrder field must not be empty');
    }
  }

  /// {@template jetleaf_firestore_order_get_field}
  /// Returns the stored document field this clause orders by.
  ///
  /// ### Returns
  /// The field supplied to the constructor, never blank.
  /// {@endtemplate}
  String getField() => _field;

  /// {@template jetleaf_firestore_order_is_descending}
  /// Reports whether the clause orders descending.
  ///
  /// ### Returns
  /// `true` when the direction is descending, `false` for ascending.
  ///
  /// ### See Also
  /// - [getDirection]
  /// {@endtemplate}
  bool isDescending() => _descending;

  /// {@template jetleaf_firestore_order_get_direction}
  /// Returns the direction as the `1`/`-1` value used in dialect sort
  /// documents.
  ///
  /// ### Returns
  /// `-1` when descending, `1` otherwise. It is the inverse of the encoding
  /// read by [FirestoreQuery.fromSortDocument].
  ///
  /// ### See Also
  /// - [isDescending]
  /// {@endtemplate}
  int getDirection() => _descending ? -1 : 1;

  @override
  List<Object?> equalizedProperties() => [_field, _descending];
}

/// {@template jetleaf_firestore_query}
/// An immutable description of one Firestore query against a collection path.
///
/// It bundles everything a transport needs to run a query or start a stream:
/// the collection path, a filter document, ordering clauses and optional limit
/// and offset. Keeping it as one value object means query and streaming
/// methods - on both [FirestoreTransport] and [FirestoreTransaction] - share a
/// single argument instead of repeating five parameters.
///
/// The filter document uses the same shape as `DocumentCapableClient`
/// filters: each entry maps a stored field to either a literal (equality) or an
/// operator map such as `{'$gte': 18}`. `FirestoreDialect` renders that shape;
/// a transport decides which operators it can honour.
///
/// ### Contract and invariants
/// - The filter and ordering list are copied into unmodifiable views, so the
///   instance cannot be changed afterwards.
/// - [getLimit] and [getOffset] are `null` or non-negative.
/// - An empty filter matches every document.
///
/// ### See Also
/// - [FirestoreTransport]
/// - [FirestoreOrder]
/// {@endtemplate}
final class FirestoreQuery with EqualsAndHashCode {
  /// {@template jetleaf_firestore_query_class}
  /// Reflective [Class] handle for [FirestoreQuery].
  ///
  /// It identifies the query descriptor in the runtime registry without
  /// mirrors and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirestoreQuery> CLASS = Class<FirestoreQuery>(null, PackageNames.DATA);

  /// {@template jetleaf_firestore_query_collection_path}
  /// The collection path the query addresses.
  ///
  /// Firestore paths may be nested (`users/ada/posts`); the value is passed to
  /// the transport verbatim.
  /// {@endtemplate}
  final String _collectionPath;

  /// {@template jetleaf_firestore_query_filter}
  /// The filter document, stored as an unmodifiable copy.
  ///
  /// Entries are field names mapped to a literal or an operator map. An empty
  /// map matches all documents.
  /// {@endtemplate}
  final Map<String, Object?> _filter;

  /// {@template jetleaf_firestore_query_order_by}
  /// The ordering clauses, applied in list order.
  ///
  /// Empty means the transport may return documents in any order.
  /// {@endtemplate}
  final List<FirestoreOrder> _orderBy;

  /// {@template jetleaf_firestore_query_limit}
  /// The maximum number of documents to return, or `null` for no limit.
  ///
  /// It is validated to be non-negative by the constructor.
  /// {@endtemplate}
  final int? _limit;

  /// {@template jetleaf_firestore_query_offset}
  /// The number of matching documents to discard before returning results, or
  /// `null` for none.
  ///
  /// It is validated to be non-negative by the constructor.
  /// {@endtemplate}
  final int? _offset;

  /// {@template jetleaf_firestore_query_constructor}
  /// Creates a query descriptor.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path to read. It must not be blank.
  /// - [filter]: field equality values or operator maps; defaults to empty,
  ///   which matches everything.
  /// - [orderBy]: ordering clauses; defaults to no ordering.
  /// - [limit]: maximum documents to return; `null` means unlimited.
  /// - [offset]: documents to skip; `null` means none.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [collectionPath] is blank or when [limit]
  /// or [offset] is negative.
  ///
  /// ### Example
  /// ```dart
  /// final query = FirestoreQuery(
  ///   'users',
  ///   filter: {'active': true},
  ///   orderBy: [FirestoreOrder('createdAt', descending: true)],
  ///   limit: 20,
  /// );
  /// ```
  /// {@endtemplate}
  FirestoreQuery(
    this._collectionPath, {
    Map<String, Object?> filter = const {},
    List<FirestoreOrder> orderBy = const [],
    int? limit,
    int? offset,
  })  : _filter = Map.unmodifiable(filter),
        _orderBy = List.unmodifiable(orderBy),
        _limit = limit,
        _offset = offset {
    if (_collectionPath.trim().isEmpty) {
      throw IllegalArgumentException('FirestoreQuery collection path must not be empty');
    }
    if (limit != null && limit < 0) {
      throw IllegalArgumentException('FirestoreQuery limit must not be negative, got $limit');
    }
    if (offset != null && offset < 0) {
      throw IllegalArgumentException('FirestoreQuery offset must not be negative, got $offset');
    }
  }

  /// {@template jetleaf_firestore_query_from_sort_document}
  /// Creates a query from a dialect sort document.
  ///
  /// It converts the `{field: 1 | -1}` map produced by
  /// `FirestoreDialect.buildSortDocument` into [FirestoreOrder] clauses. A
  /// value of `-1` means descending; every other value means ascending, which
  /// mirrors how document dialects encode direction.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path to read.
  /// - [sort]: the sort document, or `null` for no ordering.
  /// - [filter]: the filter document; defaults to empty.
  /// - [limit], [offset]: optional row bounds.
  ///
  /// ### Returns
  /// A query whose ordering follows the iteration order of [sort].
  ///
  /// ### Throws
  /// [IllegalArgumentException] for a blank path or negative bounds, as the
  /// constructor does.
  /// {@endtemplate}
  factory FirestoreQuery.fromSortDocument(
    String collectionPath, {
    Map<String, Object?>? sort,
    Map<String, Object?> filter = const {},
    int? limit,
    int? offset,
  }) {
    final clauses = <FirestoreOrder>[
      if (sort != null)
        for (final entry in sort.entries)
          FirestoreOrder(entry.key, descending: entry.value == -1),
    ];
    return FirestoreQuery(
      collectionPath,
      filter: filter,
      orderBy: clauses,
      limit: limit,
      offset: offset,
    );
  }

  /// {@template jetleaf_firestore_query_get_collection_path}
  /// Returns the collection path this query addresses.
  ///
  /// ### Returns
  /// The path supplied to the constructor, never blank.
  /// {@endtemplate}
  String getCollectionPath() => _collectionPath;

  /// {@template jetleaf_firestore_query_get_filter}
  /// Returns the unmodifiable filter document.
  ///
  /// ### Returns
  /// The filter map; empty when the query matches everything.
  /// {@endtemplate}
  Map<String, Object?> getFilter() => _filter;

  /// {@template jetleaf_firestore_query_get_order_by}
  /// Returns the unmodifiable ordering clauses.
  ///
  /// ### Returns
  /// The clauses in application order; empty when unordered.
  /// {@endtemplate}
  List<FirestoreOrder> getOrderBy() => _orderBy;

  /// {@template jetleaf_firestore_query_get_limit}
  /// Returns the maximum number of documents, or `null`.
  ///
  /// ### Returns
  /// The non-negative limit supplied to the constructor, or `null`.
  /// {@endtemplate}
  int? getLimit() => _limit;

  /// {@template jetleaf_firestore_query_get_offset}
  /// Returns how many matching documents to skip, or `null`.
  ///
  /// ### Returns
  /// The non-negative offset supplied to the constructor, or `null`.
  /// {@endtemplate}
  int? getOffset() => _offset;

  /// {@template jetleaf_firestore_query_has_ordering}
  /// Reports whether at least one ordering clause is present.
  ///
  /// ### Returns
  /// `true` when [getOrderBy] is not empty.
  /// {@endtemplate}
  bool hasOrdering() => _orderBy.isNotEmpty;

  @override
  List<Object?> equalizedProperties() => [
    _collectionPath,
    _canonicalValue(_filter),
    _orderBy.map((order) => '${order.getField()}:${order.getDirection()}').join(','),
    _limit,
    _offset,
  ];

  /// {@template jetleaf_firestore_query_canonical_value}
  /// Encodes a filter value as an order-stable string for equality.
  ///
  /// [EqualsAndHashCode] hashes and compares the entries of
  /// [equalizedProperties]; handing it a raw map or list would make equality
  /// depend on how the mixin treats collections. This encoder instead produces
  /// one string with a deterministic shape:
  /// - map entries are sorted by key, so `{'a': 1, 'b': 2}` and
  ///   `{'b': 2, 'a': 1}` encode identically;
  /// - lists keep their order, because list order is significant;
  /// - strings are quoted and prefixed with `s`, numbers with `n`, booleans
  ///   with `b`, `null` is `null`, dates use their UTC ISO-8601 form and any
  ///   other value falls back to its runtime type and `toString`.
  ///
  /// ### Parameters
  /// - [value]: the value to encode.
  ///
  /// ### Returns
  /// A single-line canonical string.
  /// {@endtemplate}
  String _canonicalValue(Object? value) {
    if (value == null) return 'null';
    if (value is Map) {
      final entries = value.entries
          .map((entry) => MapEntry('${entry.key}', entry.value))
          .toList()
        ..sort((left, right) => left.key.compareTo(right.key));
      return '{${entries.map((entry) => '${entry.key}:${_canonicalValue(entry.value)}').join(',')}}';
    }
    if (value is List) {
      return '[${value.map(_canonicalValue).join(',')}]';
    }
    if (value is String) return 's:"$value"';
    if (value is num) return 'n:$value';
    if (value is bool) return 'b:$value';
    if (value is DateTime) return 'd:${value.toUtc().toIso8601String()}';
    return '${value.runtimeType}:$value';
  }
}

/// {@template jetleaf_firestore_transaction}
/// A Firestore transaction as seen by [FirestoreDatabaseClient].
///
/// It mirrors the read and write operations of [FirestoreTransport] that make
/// sense inside one atomic unit: reads by id and by query, writes by id and by
/// filter, and the terminal [commit] and [rollback]. It deliberately omits
/// [FirestoreTransport.insertDocument] and [FirestoreTransport.newDocumentId]:
/// a client that needs to insert inside a transaction generates the id through
/// the owning transport and calls [setDocument] with it.
///
/// ### Contract and invariants
/// - Operations run against the transaction's snapshot, not the live store.
/// - Exactly one of [commit] or [rollback] ends the transaction; using it
///   afterwards is an error the implementation reports.
/// - A transport only hands one out when
///   [FirestoreTransport.supportsTransactions] is `true`.
///
/// ### See Also
/// - [FirestoreTransport]
/// {@endtemplate}
abstract interface class FirestoreTransaction {
  /// {@template jetleaf_firestore_transaction_get_document}
  /// Reads one document by id inside the transaction.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [documentId]: the id of the document.
  ///
  /// ### Returns
  /// The stored field map (including the id field when the transport adds
  /// one), or `null` when the document does not exist.
  ///
  /// ### Throws
  /// The transport's error type on a failed read; [FirestoreDatabaseClient]
  /// translates it through `DatabaseExceptionTranslator`.
  /// {@endtemplate}
  Future<Map<String, Object?>?> getDocument(String collectionPath, String documentId);

  /// {@template jetleaf_firestore_transaction_set_document}
  /// Writes one document by id inside the transaction.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [documentId]: the id to write.
  /// - [document]: the field map to store.
  /// - [merge]: when `true`, fields absent from [document] are kept; when
  ///   `false`, the document is replaced.
  ///
  /// ### Throws
  /// The transport's error type on a failed write.
  /// {@endtemplate}
  Future<void> setDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> document, {
    bool merge = false,
  });

  /// {@template jetleaf_firestore_transaction_update_document}
  /// Patches one document by id inside the transaction.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [documentId]: the id to patch.
  /// - [update]: field values or update operators to apply.
  ///
  /// ### Throws
  /// The transport's error type on a failed write.
  /// {@endtemplate}
  Future<void> updateDocument(String collectionPath, String documentId, Map<String, Object?> update);

  /// {@template jetleaf_firestore_transaction_delete_document}
  /// Deletes one document by id inside the transaction.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [documentId]: the id to delete.
  ///
  /// ### Throws
  /// The transport's error type on a failed delete.
  /// {@endtemplate}
  Future<void> deleteDocument(String collectionPath, String documentId);

  /// {@template jetleaf_firestore_transaction_update_documents}
  /// Applies [update] to every document matching [filter] inside the
  /// transaction.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [filter]: the match document.
  /// - [update]: field values or update operators to apply.
  /// - [limit]: optional maximum number of matching documents to touch.
  ///
  /// ### Returns
  /// The number of documents modified.
  /// {@endtemplate}
  Future<int> updateDocuments(
    String collectionPath,
    Map<String, Object?> filter,
    Map<String, Object?> update, {
    int? limit,
  });

  /// {@template jetleaf_firestore_transaction_delete_documents}
  /// Deletes every document matching [filter] inside the transaction.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [filter]: the match document.
  /// - [limit]: optional maximum number of matching documents to delete.
  ///
  /// ### Returns
  /// The number of documents deleted.
  /// {@endtemplate}
  Future<int> deleteDocuments(
    String collectionPath,
    Map<String, Object?> filter, {
    int? limit,
  });

  /// {@template jetleaf_firestore_transaction_query_documents}
  /// Runs [query] inside the transaction and materializes its documents.
  ///
  /// ### Parameters
  /// - [query]: the query descriptor.
  ///
  /// ### Returns
  /// The matching documents, ordered and bounded as the query requests.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> queryDocuments(FirestoreQuery query);

  /// {@template jetleaf_firestore_transaction_count_documents}
  /// Counts documents matching [filter] inside the transaction.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [filter]: the match document.
  ///
  /// ### Returns
  /// The number of matching documents.
  /// {@endtemplate}
  Future<int> countDocuments(String collectionPath, Map<String, Object?> filter);

  /// {@template jetleaf_firestore_transaction_commit}
  /// Commits the transaction, making its writes durable.
  ///
  /// ### Throws
  /// The transport's error type when the commit fails.
  /// {@endtemplate}
  Future<void> commit();

  /// {@template jetleaf_firestore_transaction_rollback}
  /// Rolls the transaction back, discarding its writes.
  ///
  /// ### Throws
  /// The transport's error type when the rollback fails.
  /// {@endtemplate}
  Future<void> rollback();
}

/// {@template jetleaf_firestore_transport}
/// The transport seam between Jetleaf Data and a Firestore backend.
///
/// This package is the adapter layer: it owns the client that maps Jetleaf 
/// document operations onto this interface, but it ships no network
/// implementation. `jetleaf_data_firebase_driver` implements the interface with
/// the Firestore REST API; applications and tests can implement it with an
/// in-memory store.
///
/// The surface covers:
/// - single-document CRUD: [insertDocument], [getDocument], [setDocument],
///   [updateDocument] and [deleteDocument];
/// - filter-based writes: [updateDocuments] and [deleteDocuments];
/// - batched reads: [queryDocuments] and [countDocuments] over a
///   [FirestoreQuery];
/// - optional streaming through [streamDocuments] and
///   [supportsStreaming];
/// - optional transactions through [beginTransaction] and
///   [supportsTransactions];
/// - id generation ([newDocumentId]) and lifecycle ([close]).
///
/// ### Contract and invariants
/// - Documents are plain `Map<String, Object?>` field maps. Implementations
///   must return copies owned by the caller, never live store handles.
/// - Filter entries are either equality literals or operator maps; a transport
///   documents which operators it honours and rejects the rest with
///   [UnsupportedOperationException].
/// - [supportsStreaming] and [supportsTransactions] are pure probes: they
///   perform no I/O and return a constant for the life of the transport.
/// - [streamDocuments] and [beginTransaction] throw
///   [UnsupportedOperationException] when the matching probe is `false`.
/// - [close] is idempotent; operations after it are rejected.
///
/// ### See Also
/// - [FirestoreDatabaseClient]
/// - [FirestoreQuery]
/// - [FirestoreTransaction]
/// {@endtemplate}
abstract interface class FirestoreTransport {
  /// {@template jetleaf_firestore_transport_class}
  /// Reflective [Class] handle for [FirestoreTransport].
  ///
  /// It identifies the transport contract in the runtime registry without
  /// mirrors and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirestoreTransport> CLASS = Class<FirestoreTransport>(null, PackageNames.DATA);

  /// {@template jetleaf_firestore_transport_new_document_id}
  /// Generates a client-side document id for an insert that does not supply
  /// one.
  ///
  /// Firestore ids are opaque strings; implementations may use a random
  /// generator (as the service does) or a monotonic counter (as an in-memory
  /// store does). The id is only unique within the transport.
  ///
  /// ### Returns
  /// A non-empty id that [insertDocument] can use.
  /// {@endtemplate}
  String newDocumentId();

  /// {@template jetleaf_firestore_transport_insert_document}
  /// Inserts [document] into [collectionPath] and returns the stored document.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [document]: the field map to store.
  /// - [documentId]: an explicit id, or `null` to let the transport generate
  ///   one with [newDocumentId].
  ///
  /// ### Returns
  /// The stored document, including the id field the transport adds (by
  /// convention `_id`), so a caller can address it afterwards.
  ///
  /// ### Throws
  /// The transport's error type when the write is rejected.
  /// {@endtemplate}
  Future<Map<String, Object?>> insertDocument(
    String collectionPath,
    Map<String, Object?> document, {
    String? documentId,
  });

  /// {@template jetleaf_firestore_transport_get_document}
  /// Reads one document by id.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [documentId]: the id of the document.
  ///
  /// ### Returns
  /// The stored field map, or `null` when the document does not exist.
  ///
  /// ### Throws
  /// The transport's error type on a failed read.
  /// {@endtemplate}
  Future<Map<String, Object?>?> getDocument(String collectionPath, String documentId);

  /// {@template jetleaf_firestore_transport_set_document}
  /// Writes one document by id.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [documentId]: the id to write.
  /// - [document]: the field map.
  /// - [merge]: when `true`, keeps fields absent from [document]; when
  ///   `false`, replaces the document.
  ///
  /// ### Throws
  /// The transport's error type on a failed write.
  /// {@endtemplate}
  Future<void> setDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> document, {
    bool merge = false,
  });

  /// {@template jetleaf_firestore_transport_update_document}
  /// Patches one document by id.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [documentId]: the id to patch.
  /// - [update]: field values or update operators to apply.
  ///
  /// ### Throws
  /// The transport's error type on a failed write.
  /// {@endtemplate}
  Future<void> updateDocument(String collectionPath, String documentId, Map<String, Object?> update);

  /// {@template jetleaf_firestore_transport_delete_document}
  /// Deletes one document by id.
  ///
  /// Deleting a missing document is not an error in Firestore; implementations
  /// follow that rule.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [documentId]: the id to delete.
  ///
  /// ### Throws
  /// The transport's error type on a failed delete.
  /// {@endtemplate}
  Future<void> deleteDocument(String collectionPath, String documentId);

  /// {@template jetleaf_firestore_transport_update_documents}
  /// Applies [update] to every document matching [filter].
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [filter]: the match document; empty matches all.
  /// - [update]: field values or update operators. At minimum `$set`,
  ///   `$unset` and `$inc` are expected to be understood; a transport
  ///   documents anything beyond that.
  /// - [limit]: optional maximum number of documents to touch.
  ///
  /// ### Returns
  /// The number of documents modified; `0` when nothing matched.
  ///
  /// ### Throws
  /// The transport's error type on a failed write.
  /// {@endtemplate}
  Future<int> updateDocuments(
    String collectionPath,
    Map<String, Object?> filter,
    Map<String, Object?> update, {
    int? limit,
  });

  /// {@template jetleaf_firestore_transport_delete_documents}
  /// Deletes every document matching [filter].
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [filter]: the match document; empty matches all.
  /// - [limit]: optional maximum number of documents to delete.
  ///
  /// ### Returns
  /// The number of documents deleted; `0` when nothing matched.
  ///
  /// ### Throws
  /// The transport's error type on a failed delete.
  /// {@endtemplate}
  Future<int> deleteDocuments(
    String collectionPath,
    Map<String, Object?> filter, {
    int? limit,
  });

  /// {@template jetleaf_firestore_transport_query_documents}
  /// Runs [query] and materializes the matching documents.
  ///
  /// ### Parameters
  /// - [query]: the collection path, filter, ordering and bounds.
  ///
  /// ### Returns
  /// The matching documents in query order; empty when nothing matches.
  ///
  /// ### Throws
  /// The transport's error type on a failed read, or
  /// [UnsupportedOperationException] when the filter uses an operator the
  /// transport cannot honour.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> queryDocuments(FirestoreQuery query);

  /// {@template jetleaf_firestore_transport_count_documents}
  /// Counts documents matching [filter].
  ///
  /// It is the cheap existence and paging-total probe: implementations should
  /// avoid materializing the documents when the backend can count.
  ///
  /// ### Parameters
  /// - [collectionPath]: the collection path.
  /// - [filter]: the match document; empty counts all.
  ///
  /// ### Returns
  /// The number of matching documents.
  ///
  /// ### Throws
  /// The transport's error type on a failed read.
  /// {@endtemplate}
  Future<int> countDocuments(String collectionPath, Map<String, Object?> filter);

  /// {@template jetleaf_firestore_transport_supports_streaming}
  /// Reports whether [streamDocuments] is implemented.
  ///
  /// ### Returns
  /// `true` when the transport can stream query changes. The default is
  /// `false`, and [streamDocuments] then throws
  /// [UnsupportedOperationException].
  /// {@endtemplate}
  bool supportsStreaming() => false;

  /// {@template jetleaf_firestore_transport_stream_documents}
  /// Streams the documents matched by [query].
  ///
  /// Each event is the full current result set for the query, not a delta, so
  /// a listener can render it without keeping its own state. The stream stays
  /// open until the subscriber cancels or the transport is closed.
  ///
  /// ### Parameters
  /// - [query]: the query to watch.
  ///
  /// ### Returns
  /// A stream of materialized result sets.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsStreaming] is `false`.
  /// {@endtemplate}
  Stream<List<Map<String, Object?>>> streamDocuments(FirestoreQuery query) {
    throw UnsupportedOperationException(
      '$runtimeType does not support Firestore query streaming',
    );
  }

  /// {@template jetleaf_firestore_transport_supports_transactions}
  /// Reports whether [beginTransaction] is implemented.
  ///
  /// ### Returns
  /// `true` when the transport can start transactions. The default is
  /// `false`, and [beginTransaction] then throws
  /// [UnsupportedOperationException].
  /// {@endtemplate}
  bool supportsTransactions() => false;

  /// {@template jetleaf_firestore_transport_begin_transaction}
  /// Starts a transaction on this transport.
  ///
  /// ### Returns
  /// A transaction whose reads and writes are isolated until it commits or
  /// rolls back.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsTransactions] is `false`.
  /// {@endtemplate}
  Future<FirestoreTransaction> beginTransaction() {
    throw UnsupportedOperationException('$runtimeType does not support Firestore transactions');
  }

  /// {@template jetleaf_firestore_transport_close}
  /// Closes the transport and releases its resources.
  ///
  /// It is idempotent and terminal: after it completes, operations are
  /// rejected. A transport shared by connection leases is closed by its
  /// owning connection factory, not by every lease.
  ///
  /// ### Returns
  /// A future that completes when the resources are released.
  /// {@endtemplate}
  Future<void> close();
}
