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

/// {@template jetleaf_postgrest_rpc_shape}
/// The shape of a decoded PostgREST RPC payload.
///
/// PostgREST returns whatever the SQL function returns, so a single endpoint
/// can yield a scalar, one row object, an array of rows, an array of scalars or
/// no body at all. [PostgrestRpcResult] classifies the payload with this enum
/// so callers can branch on intent instead of re-checking raw JSON types.
///
/// ### See Also
/// - [PostgrestRpcResult]
/// {@endtemplate}
enum PostgrestRpcShape {
  /// {@template jetleaf_postgrest_rpc_shape_empty}
  /// No payload: the function returned `void`, or the response body was empty.
  /// {@endtemplate}
  empty,

  /// {@template jetleaf_postgrest_rpc_shape_scalar}
  /// A single JSON scalar: a string, number, boolean or `null`.
  /// {@endtemplate}
  scalar,

  /// {@template jetleaf_postgrest_rpc_shape_row}
  /// A single JSON object: one row of column-to-value entries.
  /// {@endtemplate}
  row,

  /// {@template jetleaf_postgrest_rpc_shape_rows}
  /// A JSON array whose items are all objects: zero or more rows.
  /// {@endtemplate}
  rows,

  /// {@template jetleaf_postgrest_rpc_shape_values}
  /// A JSON array whose items are not all objects, such as `RETURNS SETOF int`.
  ///
  /// It is named `valueList` because `values` is reserved by [Enum].
  /// {@endtemplate}
  valueList,
}

/// {@template jetleaf_postgrest_rpc_result}
/// One decoded PostgREST RPC response, with its count when one was requested.
///
/// Supabase exposes SQL functions at `POST /rest/v1/rpc/<function>`; the body
/// is a JSON object of named arguments and the response is the function's JSON
/// result. This type keeps that payload as returned and offers typed accessors
/// for the shapes PostgREST can produce ([PostgrestRpcShape]): a scalar, a row
/// map, a list of row maps or a list of scalar values. It also carries the
/// exact row count from the `Content-Range` header when the caller asked for
/// one.
///
/// ### Contract and invariants
/// - [getData] returns the payload exactly as decoded: `null`, a scalar, a
///   `Map<String, Object?>` or a `List<Object?>`.
/// - The typed accessors ([getScalar], [getRow], [getRows], [getValues]) throw
///   [IllegalStateException] when the payload has a different shape, so a
///   wrong assumption fails loudly instead of returning a partial value.
/// - [getCount] is non-null only when the request asked for a count and the
///   server reported one; it is the total number of matching rows, not the
///   size of the returned page.
/// - Instances compare by value, including the payload and the count.
///
/// ### Example
/// ```dart
/// final result = await client.rpc('add_todo', parameters: {'title': 'Write'});
/// if (result.isRow()) {
///   print(result.getRow()['id']);
/// }
/// ```
///
/// ### See Also
/// - [PostgrestRpcShape]
/// - `PostgrestGateway`
/// {@endtemplate}
final class PostgrestRpcResult with EqualsAndHashCode {
  /// {@template jetleaf_postgrest_rpc_result_data}
  /// The decoded payload exactly as PostgREST returned it.
  ///
  /// It is `null` for an empty body, a JSON scalar for a scalar function, a
  /// `Map<String, Object?>` for a single row and a `List<Object?>` for a set
  /// result. Prefer the typed accessors; this is the escape hatch for shapes
  /// the accessors do not model.
  /// {@endtemplate}
  final Object? _data;

  /// {@template jetleaf_postgrest_rpc_result_count}
  /// Total matching rows reported by the server, or `null`.
  ///
  /// PostgREST fills it from the `Content-Range` header only when the request
  /// carried `Prefer: count=exact`; it counts every row the function matched,
  /// not just the ones returned in this response.
  /// {@endtemplate}
  final int? _count;

  /// {@template jetleaf_postgrest_rpc_result_constructor}
  /// Creates a result from an already decoded payload.
  ///
  /// The constructor stores [data] and [count] as given; it does not validate
  /// the payload's shape. Gateways build results from HTTP responses and
  /// applications normally only read them, but a fake or alternative gateway
  /// can construct one directly.
  ///
  /// ### Parameters
  /// - [data]: the decoded JSON payload, or `null`.
  /// - [count]: the exact count from `Content-Range`, or `null`.
  /// {@endtemplate}
  const PostgrestRpcResult({Object? data, int? count})
    : _data = data,
      _count = count;

  /// {@template jetleaf_postgrest_rpc_result_empty}
  /// Shared empty result: no payload and no count.
  ///
  /// Returned for a HEAD request and for a function that returns nothing.
  /// Because instances are immutable it is safe to share.
  /// {@endtemplate}
  static const PostgrestRpcResult empty = PostgrestRpcResult();

  /// {@template jetleaf_postgrest_rpc_result_get_data}
  /// Returns the raw decoded payload.
  ///
  /// ### Returns
  /// `null`, a scalar, a `Map<String, Object?>` or a `List<Object?>`.
  /// {@endtemplate}
  Object? getData() => _data;

  /// {@template jetleaf_postgrest_rpc_result_get_count}
  /// Returns the exact count reported by the server.
  ///
  /// ### Returns
  /// The total matching rows, or `null` when no count was requested or the
  /// server did not report one.
  /// {@endtemplate}
  int? getCount() => _count;

  /// {@template jetleaf_postgrest_rpc_result_get_shape}
  /// Classifies the payload.
  ///
  /// A `null` payload is [PostgrestRpcShape.empty]; a JSON object is
  /// [PostgrestRpcShape.row]; a JSON array is [PostgrestRpcShape.rows] when all
  /// its items are objects (an empty array included) and
  /// [PostgrestRpcShape.valueList] otherwise; every other value is
  /// [PostgrestRpcShape.scalar].
  ///
  /// ### Returns
  /// The shape of [getData].
  /// {@endtemplate}
  PostgrestRpcShape getShape() {
    final data = _data;
    if (data == null) return PostgrestRpcShape.empty;
    if (data is Map) return PostgrestRpcShape.row;
    if (data is List) {
      return data.every((item) => item is Map)
          ? PostgrestRpcShape.rows
          : PostgrestRpcShape.valueList;
    }
    return PostgrestRpcShape.scalar;
  }

  /// {@template jetleaf_postgrest_rpc_result_is_empty}
  /// Reports whether the function returned nothing.
  ///
  /// ### Returns
  /// `true` when the payload is `null` or an empty list.
  /// {@endtemplate}
  bool isEmpty() {
    final data = _data;
    return data == null || (data is List && data.isEmpty);
  }

  /// {@template jetleaf_postgrest_rpc_result_is_scalar}
  /// Reports whether the payload is a single scalar value.
  ///
  /// ### Returns
  /// `true` when [getShape] is [PostgrestRpcShape.scalar].
  /// {@endtemplate}
  bool isScalar() => getShape() == PostgrestRpcShape.scalar;

  /// {@template jetleaf_postgrest_rpc_result_is_row}
  /// Reports whether the payload is a single row object.
  ///
  /// ### Returns
  /// `true` when [getShape] is [PostgrestRpcShape.row].
  /// {@endtemplate}
  bool isRow() => getShape() == PostgrestRpcShape.row;

  /// {@template jetleaf_postgrest_rpc_result_is_rows}
  /// Reports whether the payload is an array of row objects.
  ///
  /// ### Returns
  /// `true` when [getShape] is [PostgrestRpcShape.rows].
  /// {@endtemplate}
  bool isRows() => getShape() == PostgrestRpcShape.rows;

  /// {@template jetleaf_postgrest_rpc_result_is_values}
  /// Reports whether the payload is an array of non-object values.
  ///
  /// ### Returns
  /// `true` when [getShape] is [PostgrestRpcShape.valueList].
  /// {@endtemplate}
  bool isValues() => getShape() == PostgrestRpcShape.valueList;

  /// {@template jetleaf_postgrest_rpc_result_get_scalar}
  /// Returns the payload as a single scalar value.
  ///
  /// ### Returns
  /// The scalar, which may itself be `null`.
  ///
  /// ### Throws
  /// [IllegalStateException] when the payload is not a scalar.
  /// {@endtemplate}
  Object? getScalar() {
    if (!isScalar()) {
      throw IllegalStateException('Expected a scalar RPC result, got ${getShape().name}');
    }
    return _data;
  }

  /// {@template jetleaf_postgrest_rpc_result_get_row}
  /// Returns the payload as one row map.
  ///
  /// ### Returns
  /// A fresh `Map<String, Object?>` the caller owns.
  ///
  /// ### Throws
  /// [IllegalStateException] when the payload is not a single row.
  /// {@endtemplate}
  Map<String, Object?> getRow() {
    if (!isRow()) {
      throw IllegalStateException('Expected a single-row RPC result, got ${getShape().name}');
    }
    return Map<String, Object?>.from(_data as Map);
  }

  /// {@template jetleaf_postgrest_rpc_result_get_rows}
  /// Returns the payload as a list of row maps.
  ///
  /// A single row is returned as a one-element list and an empty payload as an
  /// empty list, so callers that only care about rows do not need to branch on
  /// the shape first.
  ///
  /// ### Returns
  /// A read-only list of fresh `Map<String, Object?>` instances.
  ///
  /// ### Throws
  /// [IllegalStateException] when the payload is a scalar or a list of
  /// non-object values.
  /// {@endtemplate}
  List<Map<String, Object?>> getRows() {
    switch (getShape()) {
      case PostgrestRpcShape.empty:
        return const [];
      case PostgrestRpcShape.row:
        return List.unmodifiable([Map<String, Object?>.from(_data as Map)]);
      case PostgrestRpcShape.rows:
        return List.unmodifiable([
          for (final item in _data as List) Map<String, Object?>.from(item as Map),
        ]);
      case PostgrestRpcShape.scalar:
      case PostgrestRpcShape.valueList:
        throw IllegalStateException('Expected row RPC result, got ${getShape().name}');
    }
  }

  /// {@template jetleaf_postgrest_rpc_result_get_values}
  /// Returns the payload as a list of non-object values.
  ///
  /// ### Returns
  /// A read-only list for a `RETURNS SETOF <scalar>` function.
  ///
  /// ### Throws
  /// [IllegalStateException] when the payload is not a list of values.
  /// {@endtemplate}
  List<Object?> getValues() {
    if (!isValues()) {
      throw IllegalStateException('Expected a value-list RPC result, got ${getShape().name}');
    }
    return List.unmodifiable(_data as List);
  }

  /// {@template jetleaf_postgrest_rpc_result_get_affected_rows}
  /// Returns how many results the call produced.
  ///
  /// PostgREST does not report an affected-row count for RPC, so this is
  /// derived from the payload: the row count for row lists, the item count for
  /// value lists, `1` for one row or one non-null scalar, and `0` otherwise.
  ///
  /// ### Returns
  /// The derived result count.
  /// {@endtemplate}
  int getAffectedRows() {
    switch (getShape()) {
      case PostgrestRpcShape.empty:
        return 0;
      case PostgrestRpcShape.scalar:
        return _data == null ? 0 : 1;
      case PostgrestRpcShape.row:
        return 1;
      case PostgrestRpcShape.rows:
      case PostgrestRpcShape.valueList:
        return (_data as List).length;
    }
  }

  /// {@template jetleaf_postgrest_rpc_result_get_procedure_value}
  /// Returns the payload normalized for the Jetleaf procedure abstraction.
  ///
  /// `ProcedureMethodExecutor` expects a scalar, a row map or a list of row
  /// maps. This method returns exactly that: row maps become
  /// `Map<String, Object?>`, row and value lists become read-only lists, and
  /// scalars pass through.
  ///
  /// ### Returns
  /// The normalized result.
  /// {@endtemplate}
  Object? getProcedureValue() {
    switch (getShape()) {
      case PostgrestRpcShape.empty:
        return null;
      case PostgrestRpcShape.row:
        return getRow();
      case PostgrestRpcShape.rows:
        return getRows();
      case PostgrestRpcShape.valueList:
        return getValues();
      case PostgrestRpcShape.scalar:
        return _data;
    }
  }

  @override
  List<Object?> equalizedProperties() => [_data, _count];
}
