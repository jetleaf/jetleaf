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
import 'package:meta/meta.dart';

import './postgrest_count_mode.dart';
import './postgrest_filter_encoder.dart';
import './postgrest_gateway.dart';
import './postgrest_rpc_result.dart';

/// {@template jetleaf_supabase_postgrest_database_client}
/// Contract for a [DatabaseClient] that maps Jetleaf document operations onto
/// PostgREST.
///
/// Supabase's REST API exposes each table as a PostgREST resource. A client
/// treats a table as a document collection, a filter map as AND-combined
/// criteria, and a sort map as an `order` clause. It is the right choice when
/// you want HTTP access with Row Level Security, when the deployment cannot
/// open a Postgres socket, or when you only need CRUD without SQL.
///
/// The contract fixes the PostgREST shape - no SQL, document support and the
/// RPC surface - while leaving the transport and the document mapping to an
/// implementation. [DefaultSupabasePostgrestDatabaseClient] is the
/// implementation auto-configuration registers, and applications replace it
/// by declaring their own [SupabasePostgrestDatabaseClient] pod.
///
/// ### Capabilities
/// - Documents: [insertDocument], [updateDocuments], [deleteDocuments],
///   [findDocuments] and [countDocuments].
/// - SQL: not supported; `query` and `execute` throw
///   [UnsupportedOperationException].
/// - Procedures: [rpc] calls a PostgREST function, and the contract implements
///   `ProcedureMethodExecutor` so `@Procedure` repository pipelines can use it
///   with named arguments.
/// - Transactions: not supported by PostgREST; the inherited methods are
///   no-ops.
///
/// ### Mapping
/// | Jetleaf | PostgREST |
/// | --- | --- |
/// | collection | table |
/// | filter map | `column=operator.operand` |
/// | sort map | `order=column.direction.nullplacement` |
/// | limit / skip | `limit` / `offset` |
///
/// ### Example
/// ```dart
/// final client = SupabasePostgrestDatabaseClient(gateway);
/// final rows = await client.findDocuments(
///   'todos',
///   {'done': false},
///   sort: {'created_at': -1},
///   limit: 20,
/// );
/// ```
///
/// ### See Also
/// - [DefaultSupabasePostgrestDatabaseClient]
/// - [PostgrestGateway]
/// - [PostgrestFilterEncoder]
/// {@endtemplate}
abstract class SupabasePostgrestDatabaseClient extends DatabaseClient implements ProcedureMethodExecutor {
  /// {@template jetleaf_supabase_postgrest_database_client_class}
  /// Reflective [Class] handle for [SupabasePostgrestDatabaseClient].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the contract to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgrestDatabaseClient]
  /// {@endtemplate}
  static final Class<SupabasePostgrestDatabaseClient> CLASS = Class<SupabasePostgrestDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgrest_database_client_constructor}
  /// Creates the default PostgREST document client over [gateway].
  ///
  /// This factory keeps the original constructor usable while the contract is
  /// abstract: it redirects to [DefaultSupabasePostgrestDatabaseClient]. A
  /// custom implementation is built through its own constructor and extends
  /// this contract with [SupabasePostgrestDatabaseClient.protected].
  ///
  /// ### Parameters
  /// - [gateway]: the transport that talks to PostgREST.
  /// - [encoder]: the filter/sort translator; defaults to a shared
  ///   [PostgrestFilterEncoder].
  ///
  /// ### Returns
  /// A [DefaultSupabasePostgrestDatabaseClient].
  /// {@endtemplate}
  factory SupabasePostgrestDatabaseClient(
    PostgrestGateway gateway, {
    PostgrestFilterEncoder encoder,
  }) = DefaultSupabasePostgrestDatabaseClient;

  /// {@template jetleaf_supabase_postgrest_database_client_protected_constructor}
  /// Constructor for implementations of the contract.
  ///
  /// Subclasses call it from their own constructor. It is protected because
  /// code outside the hierarchy should use the factory or a registered pod.
  /// {@endtemplate}
  @protected
  const SupabasePostgrestDatabaseClient.protected();

  @override
  bool supportsSql() => false;

  @override
  bool supportsDocuments() => true;

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    throw UnsupportedOperationException('SupabasePostgrestDatabaseClient speaks PostgREST, not SQL. Use the document methods or a SupabasePostgresDatabaseClient.');
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    throw UnsupportedOperationException('SupabasePostgrestDatabaseClient speaks PostgREST, not SQL. Use the document methods or a SupabasePostgresDatabaseClient.');
  }

  /// {@template jetleaf_supabase_postgrest_database_client_rpc}
  /// Calls the PostgREST function [function] with named [parameters].
  ///
  /// Supabase exposes SQL functions at `POST /rest/v1/rpc/<function>`. The
  /// arguments are sent as one JSON object, so their keys must match the SQL
  /// function's parameter names, and the response is the function's JSON
  /// result: a scalar, a row map, a list of row maps or a list of values.
  /// [PostgrestRpcResult] classifies it and offers typed accessors.
  ///
  /// This is PostgREST's stored-procedure surface. Unlike a SQL `CALL`, it has
  /// no transaction spanning calls and no out-parameter channel; it returns
  /// whatever the function returns. The contract also implements
  /// `ProcedureMethodExecutor` on top of it (see [executeProcedure]).
  ///
  /// ### Parameters
  /// - [function]: the function name; must not be blank.
  /// - [parameters]: named arguments, keyed as the function declares them.
  /// - [countMode]: how to count the result; [PostgrestCountMode.none] asks
  ///   for nothing. [PostgrestCountMode.exact] is accurate but can be
  ///   expensive, while [PostgrestCountMode.planned] and
  ///   [PostgrestCountMode.estimated] use Postgres statistics. The total is
  ///   exposed by [PostgrestRpcResult.getCount].
  /// - [count]: compatibility shorthand for
  ///   `countMode: PostgrestCountMode.exact`; it applies only when
  ///   [countMode] is [PostgrestCountMode.none].
  /// - [head]: sends a HEAD request. With a count mode the total is still read
  ///   from the `Content-Range` header, and [parameters] travel in the query
  ///   string because HEAD has no body.
  /// - [readOnly]: sends a GET, asking PostgREST to run the function
  ///   read-only, with the arguments as query parameters.
  ///
  /// ### Returns
  /// The decoded result and, when requested, its count.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [function] is blank,
  /// [IllegalStateException] after [close], or a translated
  /// [DataAccessException] when the request fails.
  /// {@endtemplate}
  Future<PostgrestRpcResult> rpc(
    String function, {
    Map<String, Object?> parameters = const {},
    PostgrestCountMode countMode = PostgrestCountMode.none,
    bool count = false,
    bool head = false,
    bool readOnly = false,
  });

  /// {@template jetleaf_supabase_postgrest_database_client_rpc_scalar}
  /// Calls [function] and returns its single scalar value.
  ///
  /// Convenience over [rpc] for functions that `RETURN` a string, number,
  /// boolean or `null`.
  ///
  /// ### Parameters
  /// - [function]: the function name; must not be blank.
  /// - [parameters]: named arguments.
  /// - [readOnly]: runs the function read-only through a GET.
  ///
  /// ### Returns
  /// The scalar, which may be `null`.
  ///
  /// ### Throws
  /// [IllegalStateException] when the function returns a row or a list.
  /// {@endtemplate}
  Future<Object?> rpcScalar(
    String function, {
    Map<String, Object?> parameters = const {},
    bool readOnly = false,
  }) async => (await rpc(function, parameters: parameters, readOnly: readOnly)).getScalar();

  /// {@template jetleaf_supabase_postgrest_database_client_rpc_row}
  /// Calls [function] and returns its single row map.
  ///
  /// Convenience over [rpc] for functions that return one JSON object.
  ///
  /// ### Parameters
  /// - [function]: the function name; must not be blank.
  /// - [parameters]: named arguments.
  /// - [readOnly]: runs the function read-only through a GET.
  ///
  /// ### Returns
  /// A fresh map the caller owns.
  ///
  /// ### Throws
  /// [IllegalStateException] when the function returns a scalar or a list.
  /// {@endtemplate}
  Future<Map<String, Object?>> rpcRow(
    String function, {
    Map<String, Object?> parameters = const {},
    bool readOnly = false,
  }) async => (await rpc(function, parameters: parameters, readOnly: readOnly)).getRow();

  /// {@template jetleaf_supabase_postgrest_database_client_rpc_rows}
  /// Calls [function] and returns its rows.
  ///
  /// Convenience over [rpc] for functions that return a JSON array of
  /// objects. A single row comes back as a one-element list and an empty
  /// result as an empty list.
  ///
  /// ### Parameters
  /// - [function]: the function name; must not be blank.
  /// - [parameters]: named arguments.
  /// - [readOnly]: runs the function read-only through a GET.
  ///
  /// ### Returns
  /// A read-only list of fresh row maps.
  ///
  /// ### Throws
  /// [IllegalStateException] when the function returns a scalar or a list of
  /// non-object values.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> rpcRows(
    String function, {
    Map<String, Object?> parameters = const {},
    bool readOnly = false,
  }) async => (await rpc(function, parameters: parameters, readOnly: readOnly)).getRows();

  /// {@template jetleaf_supabase_postgrest_database_client_rpc_count}
  /// Calls [function] and returns the count PostgREST reports.
  ///
  /// Convenience over [rpc] with a count mode. The count is the total number
  /// of rows the function matched, not the size of the returned payload.
  ///
  /// ### Parameters
  /// - [function]: the function name; must not be blank.
  /// - [parameters]: named arguments.
  /// - [readOnly]: runs the function read-only through a GET.
  /// - [countMode]: [PostgrestCountMode.exact] by default;
  ///   [PostgrestCountMode.planned] and [PostgrestCountMode.estimated] are
  ///   cheaper on large results. [PostgrestCountMode.none] is rejected because
  ///   it would request no count.
  ///
  /// ### Returns
  /// The count, or `null` when the server sent no `Content-Range`.
  /// {@endtemplate}
  Future<int?> rpcCount(
    String function, {
    Map<String, Object?> parameters = const {},
    bool readOnly = false,
    PostgrestCountMode countMode = PostgrestCountMode.exact,
  }) async => (await rpc(
    function,
    parameters: parameters,
    countMode: countMode,
    readOnly: readOnly,
  )).getCount();

  @override
  bool supportsProcedures() => true;

  @override
  Future<Object?> executeProcedure(
    String procedureName, {
    List<Object?> parameters = const [],
    Map<String, Object?> namedParameters = const {},
  }) async {
    if (parameters.isNotEmpty) {
      throw UnsupportedOperationException('PostgREST RPC binds arguments by name; pass them in namedParameters instead of positional parameters (${parameters.length} given)');
    }
    final result = await rpc(procedureName, parameters: namedParameters);
    return result.getProcedureValue();
  }
}

/// {@template jetleaf_default_supabase_postgrest_database_client}
/// Default [SupabasePostgrestDatabaseClient] over a [PostgrestGateway].
///
/// It is the implementation [SupabaseAutoConfiguration] registers when the
/// application has not declared its own client pod. It maps the Jetleaf
/// document contract onto gateway table operations and exposes the gateway's
/// RPC surface with typed helpers.
///
/// ### Contract and invariants
/// - Every operation rejects a blank collection or function name before it
///   reaches the URL.
/// - After [close] every operation fails with [IllegalStateException].
/// - [close] closes the gateway once and is idempotent.
///
/// ### See Also
/// - [SupabasePostgrestDatabaseClient]
/// - [PostgrestGateway]
/// {@endtemplate}
final class DefaultSupabasePostgrestDatabaseClient extends SupabasePostgrestDatabaseClient {
  /// {@template jetleaf_default_supabase_postgrest_database_client_class}
  /// Reflective [Class] handle for [DefaultSupabasePostgrestDatabaseClient].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the implementation to the container
  /// and reflection utilities.
  ///
  /// ### See Also
  /// - [DefaultSupabasePostgrestDatabaseClient]
  /// {@endtemplate}
  static final Class<DefaultSupabasePostgrestDatabaseClient> CLASS = Class<DefaultSupabasePostgrestDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_default_supabase_postgrest_database_client_gateway}
  /// Transport that performs the PostgREST calls.
  ///
  /// Injected so tests can observe the exact clauses and applications can add
  /// headers or swap the HTTP stack.
  /// {@endtemplate}
  final PostgrestGateway _gateway;

  /// {@template jetleaf_default_supabase_postgrest_database_client_encoder}
  /// Translates Jetleaf filters and sorts into PostgREST clauses.
  /// {@endtemplate}
  final PostgrestFilterEncoder _encoder;

  /// {@template jetleaf_default_supabase_postgrest_database_client_closed}
  /// Whether [close] has run; every later operation fails.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_default_supabase_postgrest_database_client_constructor}
  /// Creates a document client over [gateway].
  ///
  /// ### Parameters
  /// - [gateway]: the transport that talks to PostgREST.
  /// - [encoder]: the filter/sort translator; defaults to a shared
  ///   [PostgrestFilterEncoder].
  /// {@endtemplate}
  DefaultSupabasePostgrestDatabaseClient(
    PostgrestGateway gateway, {
    PostgrestFilterEncoder encoder = const PostgrestFilterEncoder(),
  }) : _gateway = gateway,
       _encoder = encoder,
       super.protected();

  @override
  Future<PostgrestRpcResult> rpc(
    String function, {
    Map<String, Object?> parameters = const {},
    PostgrestCountMode countMode = PostgrestCountMode.none,
    bool count = false,
    bool head = false,
    bool readOnly = false,
  }) async {
    _ensureOpen();
    _ensureFunction(function);
    return _gateway.rpc(
      function,
      parameters: parameters,
      countMode: countMode,
      count: count,
      head: head,
      readOnly: readOnly,
    );
  }

  @override
  Future<Map<String, Object?>> insertDocument(
    String collection,
    Map<String, Object?> document,
  ) async {
    _ensureOpen();
    _ensureTable(collection);
    return _gateway.insert(collection, document);
  }

  @override
  Future<int> updateDocuments(
    String collection,
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) async {
    _ensureOpen();
    _ensureTable(collection);
    final rows = await _gateway.update(
      collection,
      update,
      filters: _encoder.encode(filter),
    );
    return rows.length;
  }

  @override
  Future<int> deleteDocuments(
    String collection,
    Map<String, Object?> filter,
  ) async {
    _ensureOpen();
    _ensureTable(collection);
    final rows = await _gateway.delete(
      collection,
      filters: _encoder.encode(filter),
    );
    return rows.length;
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    _ensureOpen();
    _ensureTable(collection);
    return _gateway.select(
      collection,
      filters: _encoder.encode(filter),
      order: _encoder.encodeSort(sort ?? const {}),
      limit: limit,
      offset: skip,
    );
  }

  @override
  Future<int> countDocuments(
    String collection,
    Map<String, Object?> filter,
  ) async {
    _ensureOpen();
    _ensureTable(collection);
    return _gateway.count(collection, filters: _encoder.encode(filter));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _gateway.close();
  }

  /// Rejects use after [close].
  void _ensureOpen() {
    if (_closed) {
      throw IllegalStateException('This SupabasePostgrestDatabaseClient has already been closed');
    }
  }

  /// Rejects a blank table name before it reaches the URL.
  void _ensureTable(String table) {
    if (table.trim().isEmpty) {
      throw IllegalArgumentException('A PostgREST collection (table) name must not be empty');
    }
  }

  /// Rejects a blank RPC function name before it reaches the URL.
  void _ensureFunction(String function) {
    if (function.trim().isEmpty) {
      throw IllegalArgumentException('A PostgREST RPC function name must not be empty');
    }
  }
}
