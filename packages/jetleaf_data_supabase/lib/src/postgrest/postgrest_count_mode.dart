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

/// {@template jetleaf_postgrest_count_mode}
/// How PostgREST should count the rows of a request.
///
/// PostgREST counts only when the request carries
/// `Prefer: count=<mode>`; the total then arrives in the `Content-Range`
/// response header. The three counting strategies trade accuracy for cost:
/// [exact] runs a real `COUNT(*)` over the result, while [planned] and
/// [estimated] read Postgres statistics and are much cheaper on large sets.
///
/// The enum mirrors the values PostgREST accepts, plus [none] for "do not ask
/// for a count at all".
///
/// ### Example
/// ```dart
/// final result = await client.rpc(
///   'open_todos',
///   countMode: PostgrestCountMode.planned,
/// );
/// print(result.getCount());
/// ```
///
/// ### See Also
/// - `PostgrestGateway.rpc`
/// - `PostgrestRpcResult.getCount`
/// {@endtemplate}
enum PostgrestCountMode {
  /// {@template jetleaf_postgrest_count_mode_none}
  /// Do not request a count; no `Prefer: count` header is sent and
  /// `PostgrestRpcResult.getCount` stays `null`.
  /// {@endtemplate}
  none,

  /// {@template jetleaf_postgrest_count_mode_exact}
  /// Ask for an exact count with `Prefer: count=exact`.
  ///
  /// PostgREST runs `COUNT(*)` over the result, so it is accurate but can be
  /// expensive on large functions or tables.
  /// {@endtemplate}
  exact,

  /// {@template jetleaf_postgrest_count_mode_planned}
  /// Ask for the query-planner estimate with `Prefer: count=planned`.
  ///
  /// It is fast and based on Postgres statistics, but it can be off for large
  /// or recently changed sets.
  /// {@endtemplate}
  planned,

  /// {@template jetleaf_postgrest_count_mode_estimated}
  /// Ask for a mixed estimate with `Prefer: count=estimated`.
  ///
  /// PostgREST uses an exact count for small results and the planner estimate
  /// for large ones, trading a little accuracy for a bounded cost.
  /// {@endtemplate}
  estimated;

  /// {@template jetleaf_postgrest_count_mode_is_requested}
  /// Reports whether a count was requested.
  ///
  /// ### Returns
  /// `true` for every mode except [none].
  /// {@endtemplate}
  bool isRequested() => this != PostgrestCountMode.none;
}
