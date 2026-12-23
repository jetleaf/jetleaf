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

/// {@template jetleaf_statement_options}
/// Immutable tuning options for a single statement execution.
///
/// Drivers read the options they understand and ignore the rest, so the same
/// object can be passed to every client. When an option is `null` the driver
/// default is used, which is why the default instance has no values set.
///
/// ### Options
/// - [getFetchSize]: rows fetched per round trip for cursor-backed results.
/// - [getQueryTimeout]: maximum time the statement may run.
/// - [getMaxRows]: cap on the number of rows returned.
/// - [getHints]: engine-specific statement hints, such as `@QueryHint` values.
///
/// ### Contract and invariants
/// - Instances are immutable and value-equal through [EqualsAndHashCode].
/// - Numeric options are non-negative; the constructor asserts it.
///
/// ### Usage Example
/// ```dart
/// const options = StatementOptions(
///   fetchSize: 500,
///   queryTimeout: Duration(seconds: 30),
///   maxRows: 10000,
/// );
/// final result = await client.queryWithOptions('SELECT * FROM events', options: options);
/// ```
///
/// ### See Also
/// - `DatabaseClient.queryWithOptions`
/// - `DatabaseClient.executeWithOptions`
/// {@endtemplate}
final class StatementOptions with EqualsAndHashCode {
  /// {@template jetleaf_statement_options_class}
  /// Reflective [Class] handle for [StatementOptions].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the options type to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<StatementOptions> CLASS = Class<StatementOptions>(null, PackageNames.DATA);

  /// {@template jetleaf_statement_options_defaults}
  /// Shared instance with every option unset.
  ///
  /// It is the default argument of the `...WithOptions` client methods and
  /// equivalent to `const StatementOptions()`.
  /// {@endtemplate}
  static const StatementOptions defaults = StatementOptions();

  /// {@template jetleaf_statement_options_fetch_size}
  /// Rows to fetch per round trip, or `null` for the driver default.
  ///
  /// Stored by the constructor after the non-negative assertion and read by
  /// [getFetchSize] and [hasFetchSize].
  /// {@endtemplate}
  final int? _fetchSize;

  /// {@template jetleaf_statement_options_query_timeout}
  /// Maximum run time of the statement, or `null` for the driver default.
  ///
  /// Read by [getQueryTimeout] and [hasQueryTimeout]; the constructor does not
  /// validate it.
  /// {@endtemplate}
  final Duration? _queryTimeout;

  /// {@template jetleaf_statement_options_max_rows}
  /// Cap on returned rows, or `null` for no cap.
  ///
  /// Stored after the non-negative assertion and read by [getMaxRows] and
  /// [hasMaxRows].
  /// {@endtemplate}
  final int? _maxRows;

  /// {@template jetleaf_statement_options_hints}
  /// Engine-specific hints, keyed by name.
  ///
  /// Backing store for [getHints]. The constructor keeps the given map (a
  /// `const` default when none is supplied), and [getHints] returns an
  /// unmodifiable view, so callers cannot mutate it through the getter.
  /// {@endtemplate}
  final Map<String, Object?> _hints;

  /// {@template jetleaf_statement_options_constructor}
  /// Creates an options object.
  ///
  /// ### Parameters
  /// - [fetchSize]: rows fetched per round trip; `null` keeps the driver
  ///   default.
  /// - [queryTimeout]: maximum run time; `null` keeps the driver default.
  /// - [maxRows]: cap on returned rows; `null` means no cap.
  /// - [hints]: engine-specific hints; defaults to an empty map.
  ///
  /// ### Throws
  /// An [AssertionError] in checked mode when a numeric option is negative.
  /// {@endtemplate}
  const StatementOptions({
    int? fetchSize,
    Duration? queryTimeout,
    int? maxRows,
    Map<String, Object?> hints = const {},
  })  : assert(fetchSize == null || fetchSize >= 0, 'fetchSize must not be negative'),
        assert(maxRows == null || maxRows >= 0, 'maxRows must not be negative'),
        _fetchSize = fetchSize,
        _queryTimeout = queryTimeout,
        _maxRows = maxRows,
        _hints = hints;

  /// {@template jetleaf_statement_options_get_fetch_size}
  /// Returns the requested fetch size, or `null` for the driver default.
  ///
  /// Fetch size hints how many rows a cursor should buffer per round trip:
  /// larger values reduce network chatter but use more memory.
  /// {@endtemplate}
  int? getFetchSize() => _fetchSize;

  /// {@template jetleaf_statement_options_get_query_timeout}
  /// Returns the requested statement timeout, or `null` for the driver
  /// default.
  ///
  /// The duration is an upper bound on the whole statement, including fetch
  /// time for materialized results.
  /// {@endtemplate}
  Duration? getQueryTimeout() => _queryTimeout;

  /// {@template jetleaf_statement_options_get_max_rows}
  /// Returns the maximum number of rows to return, or `null` for no cap.
  ///
  /// Drivers may truncate the result once the cap is reached; the affected-row
  /// count of a query is not changed by truncation.
  /// {@endtemplate}
  int? getMaxRows() => _maxRows;

  /// {@template jetleaf_statement_options_has_fetch_size}
  /// Reports whether a fetch size was requested.
  ///
  /// ### Returns
  /// `true` when [getFetchSize] is non-null, i.e. the driver should not use
  /// its default.
  /// {@endtemplate}
  bool hasFetchSize() => _fetchSize != null;

  /// {@template jetleaf_statement_options_has_query_timeout}
  /// Reports whether a query timeout was requested.
  ///
  /// ### Returns
  /// `true` when [getQueryTimeout] is non-null, i.e. the driver should not use
  /// its default.
  /// {@endtemplate}
  bool hasQueryTimeout() => _queryTimeout != null;

  /// {@template jetleaf_statement_options_has_max_rows}
  /// Reports whether a row cap was requested.
  ///
  /// ### Returns
  /// `true` when [getMaxRows] is non-null.
  /// {@endtemplate}
  bool hasMaxRows() => _maxRows != null;

  /// {@template jetleaf_statement_options_get_hints}
  /// Returns the engine-specific hints supplied for the statement.
  ///
  /// The repository derives them from `@QueryHint`/`@QueryHints`. A dialect
  /// that understands a hint consumes it; one that does not must reject it
  /// rather than ignore it silently. The returned map is an unmodifiable view.
  /// {@endtemplate}
  Map<String, Object?> getHints() => Map.unmodifiable(_hints);

  /// {@template jetleaf_statement_options_has_hints}
  /// Reports whether any hint was supplied.
  /// {@endtemplate}
  bool hasHints() => _hints.isNotEmpty;

  /// {@template jetleaf_statement_options_copy_with}
  /// Returns a copy with the supplied options replaced.
  ///
  /// Omitted arguments keep their current value; pass a value to override it.
  /// Because `null` means "keep", this method cannot clear an option; build a
  /// new [StatementOptions] for that.
  ///
  /// ### Parameters
  /// - [fetchSize]: new fetch size, when supplied.
  /// - [queryTimeout]: new timeout, when supplied.
  /// - [maxRows]: new row cap, when supplied.
  /// - [hints]: new hint map, when supplied.
  ///
  /// ### Returns
  /// A new options instance.
  /// {@endtemplate}
  StatementOptions copyWith({
    int? fetchSize,
    Duration? queryTimeout,
    int? maxRows,
    Map<String, Object?>? hints,
  }) => StatementOptions(
    fetchSize: fetchSize ?? _fetchSize,
    queryTimeout: queryTimeout ?? _queryTimeout,
    maxRows: maxRows ?? _maxRows,
    hints: hints ?? _hints,
  );

  @override
  List<Object?> equalizedProperties() => [_fetchSize, _queryTimeout, _maxRows, _hints];
}