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

import './postgrest_count_mode.dart';
import './postgrest_filter.dart';
import './postgrest_rpc_result.dart';
import './postgrest_sort.dart';

/// {@template jetleaf_postgrest_gateway}
/// Transport seam between the document client and a PostgREST endpoint.
///
/// [SupabasePostgrestDatabaseClient] implements the Jetleaf document contract
/// in terms of table operations; this interface is the smallest set of
/// operations it needs. The production implementation is
/// `SupabasePostgrestGateway`, which drives the `supabase` package's
/// `PostgrestClient`. Tests and applications can supply another implementation
/// to record calls, add headers, or front a different HTTP stack without
/// touching the client's mapping logic.
///
/// ### Contract and invariants
/// - A table is addressed by name; the schema is configured on the
///   implementation, not per call.
/// - Filters are already encoded as [PostgrestFilter] clauses and are combined
///   with AND.
/// - Reads return plain maps, one per row; mutations return the rows the
///   server echoed back.
/// - Implementations translate transport errors into Jetleaf 
///   `DataAccessException`s rather than leaking vendor exceptions.
///
/// ### See Also
/// - `SupabasePostgrestGateway`
/// - `SupabasePostgrestDatabaseClient`
/// {@endtemplate}
abstract interface class PostgrestGateway {
  /// {@template jetleaf_postgrest_gateway_class}
  /// Reflective [Class] handle for [PostgrestGateway].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; the container and reflection utilities use it to
  /// find implementations without importing them.
  ///
  /// ### See Also
  /// - [PostgrestGateway]
  /// {@endtemplate}
  static final Class<PostgrestGateway> CLASS = Class<PostgrestGateway>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_postgrest_gateway_select}
  /// Reads rows from [table].
  ///
  /// ### Parameters
  /// - [table]: the table or view name.
  /// - [columns]: the PostgREST column list, `*` by default.
  /// - [filters]: AND-combined filter clauses.
  /// - [order]: order clauses, applied in list order.
  /// - [limit]: maximum rows, or `null` for the server default.
  /// - [offset]: rows to skip, or `null` to start at the first.
  ///
  /// ### Returns
  /// The matching rows.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> select(
    String table, {
    String columns = '*',
    List<PostgrestFilter> filters = const [],
    List<PostgrestSort> order = const [],
    int? limit,
    int? offset,
  });

  /// {@template jetleaf_postgrest_gateway_insert}
  /// Inserts [document] into [table] and returns the stored row.
  ///
  /// ### Parameters
  /// - [table]: the target table.
  /// - [document]: column-to-value pairs; omitted columns take their default.
  ///
  /// ### Returns
  /// The row as stored, including generated columns.
  /// {@endtemplate}
  Future<Map<String, Object?>> insert(
    String table,
    Map<String, Object?> document,
  );

  /// {@template jetleaf_postgrest_gateway_update}
  /// Updates rows of [table] matching [filters] with [values].
  ///
  /// ### Parameters
  /// - [table]: the target table.
  /// - [values]: columns to set.
  /// - [filters]: AND-combined match clauses; empty means every row.
  ///
  /// ### Returns
  /// The updated rows echoed by the server.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> update(
    String table,
    Map<String, Object?> values, {
    List<PostgrestFilter> filters = const [],
  });

  /// {@template jetleaf_postgrest_gateway_delete}
  /// Deletes rows of [table] matching [filters].
  ///
  /// ### Parameters
  /// - [table]: the target table.
  /// - [filters]: AND-combined match clauses; empty means every row.
  ///
  /// ### Returns
  /// The deleted rows echoed by the server.
  /// {@endtemplate}
  Future<List<Map<String, Object?>>> delete(
    String table, {
    List<PostgrestFilter> filters = const [],
  });

  /// {@template jetleaf_postgrest_gateway_count}
  /// Counts rows of [table] matching [filters].
  ///
  /// ### Parameters
  /// - [table]: the target table.
  /// - [filters]: AND-combined match clauses; empty counts every row.
  ///
  /// ### Returns
  /// The exact count reported by PostgREST.
  /// {@endtemplate}
  Future<int> count(String table, {List<PostgrestFilter> filters = const []});

  /// {@template jetleaf_postgrest_gateway_rpc}
  /// Calls the PostgREST function [function] with named [parameters].
  ///
  /// PostgREST exposes SQL functions at `POST /rest/v1/rpc/<function>`, with
  /// the arguments as a JSON object body. This is the stored-procedure surface
  /// of the gateway: the function runs on the database, and its JSON result
  /// comes back unchanged.
  ///
  /// ### Parameters
  /// - [function]: the function name; must not be blank.
  /// - [parameters]: named arguments, keyed exactly as the SQL function
  ///   declares them. Defaults to no arguments.
  /// - [countMode]: how to count the result; [PostgrestCountMode.none] sends
  ///   no count header. The total is exposed by [PostgrestRpcResult.getCount].
  /// - [count]: compatibility shorthand for
  ///   `countMode: PostgrestCountMode.exact`; it applies only when
  ///   [countMode] is [PostgrestCountMode.none].
  /// - [head]: when `true`, sends a HEAD request. The payload is discarded by
  ///   the server; with a count mode the total is still read from
  ///   `Content-Range`.
  /// - [readOnly]: when `true`, sends a GET so the function runs in
  ///   read-only mode and the arguments travel as query parameters.
  ///
  /// ### Returns
  /// The decoded payload and, when requested, the count.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [function] is blank, or the
  /// implementation's translated [DataAccessException] when the request fails.
  /// {@endtemplate}
  Future<PostgrestRpcResult> rpc(
    String function, {
    Map<String, Object?> parameters = const {},
    PostgrestCountMode countMode = PostgrestCountMode.none,
    bool count = false,
    bool head = false,
    bool readOnly = false,
  });

  /// {@template jetleaf_postgrest_gateway_close}
  /// Releases any resources owned by this gateway.
  ///
  /// It must be idempotent. The client calls it from its own `close`, so an
  /// implementation that borrows a shared HTTP client should not shut that
  /// client down.
  /// {@endtemplate}
  Future<void> close();
}
