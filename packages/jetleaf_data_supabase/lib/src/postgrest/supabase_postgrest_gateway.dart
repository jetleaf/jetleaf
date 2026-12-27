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

import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:supabase/supabase.dart';

import '../config/supabase_config.dart';
import './postgrest_count_mode.dart';
import './postgrest_filter.dart';
import './postgrest_gateway.dart';
import './postgrest_rpc_result.dart';
import './postgrest_sort.dart';
import './supabase_postgrest_exception_translator.dart';

/// {@template jetleaf_supabase_postgrest_gateway}
/// [PostgrestGateway] backed by the `supabase` package's [PostgrestClient].
///
/// It turns the gateway's table operations into PostgREST builder calls and
/// translates every transport failure through
/// [SupabasePostgrestExceptionTranslator]. Requests carry the project key as
/// both the `apikey` header and a bearer token, which is what a Supabase
/// deployment expects, and the configured schema is selected per request.
///
/// ### Contract and invariants
/// - The gateway sends no SQL; only table, column, filter, order and paging
///   parameters.
/// - Reads and mutations use the same filter application, so a filter means
///   the same thing in `select`, `update`, `delete` and `count`.
/// - An offset without a limit is sent as a range ending at the largest
///   supported integer, which PostgREST clamps to its configured row cap.
/// - A HEAD request with a count mode bypasses the PostgREST builder and is
///   sent through the raw HTTP client, because the builder discards the
///   `Content-Range` header on HEAD responses.
/// - [close] disposes the client only when the gateway created it.
///
/// ### Example
/// ```dart
/// final gateway = SupabasePostgrestGateway(config);
/// final rows = await gateway.select('todos', filters: [PostgrestFilter('done', 'eq', false)]);
/// await gateway.close();
/// ```
///
/// ### See Also
/// - [PostgrestGateway]
/// - `SupabasePostgrestDatabaseClient`
/// {@endtemplate}
final class SupabasePostgrestGateway implements PostgrestGateway {
  /// {@template jetleaf_supabase_postgrest_gateway_class}
  /// Reflective [Class] handle for [SupabasePostgrestGateway].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the gateway to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgrestGateway]
  /// {@endtemplate}
  static final Class<SupabasePostgrestGateway> CLASS = Class<SupabasePostgrestGateway>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgrest_gateway_range_span}
  /// Span used to express "offset without limit" as a PostgREST range.
  ///
  /// PostgREST accepts an `offset` on its own, but the Dart builder only
  /// exposes it through `range(from, to)`. Ending the range at the largest
  /// 32-bit integer is effectively unbounded because PostgREST clamps the
  /// result to its configured maximum rows.
  /// {@endtemplate}
  static const int _unboundedRangeSpan = 0x7FFFFFFF;

  /// {@template jetleaf_supabase_postgrest_gateway_client}
  /// The PostgREST client every request goes through.
  /// {@endtemplate}
  final PostgrestClient _client;

  /// {@template jetleaf_supabase_postgrest_gateway_schema}
  /// Schema selected on every request.
  ///
  /// It comes from [SupabaseConfig.schema] and is used for the normal builder
  /// calls and for the raw HEAD request that reads the count header, so both
  /// paths agree on the exposed schema.
  /// {@endtemplate}
  final String _schema;

  /// {@template jetleaf_supabase_postgrest_gateway_owns_client}
  /// Whether [close] should dispose [_client].
  ///
  /// `true` when the constructor created the client, `false` when one was
  /// injected and is shared with its owner.
  /// {@endtemplate}
  final bool _ownsClient;

  /// {@template jetleaf_supabase_postgrest_gateway_translator}
  /// Translates PostgREST failures into Jetleaf Data exceptions.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_supabase_postgrest_gateway_closed}
  /// Whether [close] has run, so a second call is a no-op.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_supabase_postgrest_gateway_constructor}
  /// Creates a gateway for [config].
  ///
  /// ### Parameters
  /// - [config]: PostgREST settings; [SupabaseConfig.validateForPostgrest]
  ///   runs here.
  /// - [client]: an optional existing client. When omitted, the gateway builds
  ///   one from [SupabaseConfig.getRestUrl] with the project key and schema,
  ///   and owns it.
  /// - [translator]: error translator; defaults to
  ///   [SupabasePostgrestExceptionTranslator].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the URL, key or schema is missing.
  /// {@endtemplate}
  factory SupabasePostgrestGateway(
    SupabaseConfig config, {
    PostgrestClient? client,
    DatabaseExceptionTranslator translator = const SupabasePostgrestExceptionTranslator(),
  }) {
    config.validateForPostgrest();
    return SupabasePostgrestGateway._(
      client ?? _createClient(config),
      ownsClient: client == null,
      translator: translator,
      schema: config.schema.trim(),
    );
  }

  /// Wires an already validated client, its ownership flag and its schema.
  SupabasePostgrestGateway._(
    this._client, {
    required bool ownsClient,
    required DatabaseExceptionTranslator translator,
    required String schema,
  }) : _ownsClient = ownsClient,
       _translator = translator,
       _schema = schema;

  @override
  Future<List<Map<String, Object?>>> select(
    String table, {
    String columns = '*',
    List<PostgrestFilter> filters = const [],
    List<PostgrestSort> order = const [],
    int? limit,
    int? offset,
  }) async {
    final filtered = _applyFilters(
      _client.from(table).select(columns),
      filters,
    );

    PostgrestTransformBuilder<PostgrestList> transform = filtered;
    for (final sort in order) {
      transform = transform.order(
        sort.column,
        ascending: sort.ascending,
        nullsFirst: sort.nullsFirst,
      );
    }

    if (offset != null) {
      final to = limit == null
        ? offset + _unboundedRangeSpan
        : offset + limit - 1;
      transform = transform.range(offset, to);
    } else if (limit != null) {
      transform = transform.limit(limit);
    }

    final data = await _guard(() => transform, 'SELECT', table);
    return _rows(data);
  }

  @override
  Future<Map<String, Object?>> insert(
    String table,
    Map<String, Object?> document,
  ) async {
    final row = await _guard(
      () => _client.from(table).insert(document).select().single(),
      'INSERT',
      table,
    );
    return Map<String, Object?>.from(row);
  }

  @override
  Future<List<Map<String, Object?>>> update(
    String table,
    Map<String, Object?> values, {
    List<PostgrestFilter> filters = const [],
  }) async {
    final query = _applyFilters(
      _client.from(table).update(values),
      filters,
    ).select();
    final data = await _guard(() => query, 'UPDATE', table);
    return _rows(data);
  }

  @override
  Future<List<Map<String, Object?>>> delete(
    String table, {
    List<PostgrestFilter> filters = const [],
  }) async {
    final query = _applyFilters(_client.from(table).delete(), filters).select();
    final data = await _guard(() => query, 'DELETE', table);
    return _rows(data);
  }

  @override
  Future<int> count(
    String table, {
    List<PostgrestFilter> filters = const [],
  }) async {
    final query = _applyFilters(
      _client.from(table).select('*'),
      filters,
    ).count(CountOption.exact);
    final response = await _guard(() => query, 'COUNT', table);
    return response.count;
  }

  @override
  Future<PostgrestRpcResult> rpc(
    String function, {
    Map<String, Object?> parameters = const {},
    PostgrestCountMode countMode = PostgrestCountMode.none,
    bool count = false,
    bool head = false,
    bool readOnly = false,
  }) async {
    final name = function.trim();
    if (name.isEmpty) {
      throw IllegalArgumentException('A PostgREST RPC function name must not be empty');
    }

    final mode = countMode == PostgrestCountMode.none && count
        ? PostgrestCountMode.exact
        : countMode;

    if (head && mode.isRequested()) {
      // The Dart PostgREST builder drops the count header on HEAD responses,
      // so this path sends the HEAD request itself and reads Content-Range.
      return _headWithCount(name, parameters, mode);
    }

    final builder = _client.rpc<dynamic>(
      Uri.encodeComponent(name),
      params: parameters,
      get: readOnly,
    );

    if (head) {
      await _guard(() => builder.head(), 'RPC HEAD', name);
      return PostgrestRpcResult.empty;
    }

    if (mode.isRequested()) {
      final response = await _guard(
        () => builder.count(_countOption(mode)),
        'RPC COUNT',
        name,
      );
      return PostgrestRpcResult(data: response.data, count: response.count);
    }

    final data = await _guard(() => builder, 'RPC', name);
    return PostgrestRpcResult(data: data);
  }

  /// Sends a HEAD request through the raw HTTP client so the count header is
  /// visible, since the PostgREST builder discards it for HEAD responses.
  ///
  /// HEAD carries no body, so [parameters] are encoded into the query string
  /// exactly as the PostgREST builder does for GET calls. The request reuses
  /// the client's headers and the configured schema, and failures go through
  /// the same translator as every other call.
  Future<PostgrestRpcResult> _headWithCount(
    String name,
    Map<String, Object?> parameters,
    PostgrestCountMode mode,
  ) async {
    final base = _client.url.replaceFirst(RegExp(r'/+$'), '');
    var uri = Uri.parse('$base/rpc/${Uri.encodeComponent(name)}');
    if (parameters.isNotEmpty) {
      uri = uri.replace(
        queryParameters: {
          for (final entry in parameters.entries)
            entry.key: _rpcQueryValue(entry.value),
        },
      );
    }

    final request = http.Request('HEAD', uri)
      ..headers.addAll({
        ..._client.headers,
        'Accept-Profile': _schema,
        'Prefer': 'count=${mode.name}',
      });

    final ownsTransport = _client.httpClient == null;
    final transport = _client.httpClient ?? http.Client();

    try {
      final timeout = _client.requestTimeout;
      final pending = transport.send(request);
      final streamed = timeout == null ? await pending : await pending.timeout(timeout);
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw _translator.translate(
          PostgrestException(
            message: response.body.isEmpty ? 'PostgREST HEAD request failed' : response.body,
            code: '${response.statusCode}',
            details: response.reasonPhrase,
          ),
          sql: 'RPC HEAD $name',
        );
      }

      return PostgrestRpcResult(count: _parseCount(response.headers['content-range']));
    } on DataAccessException {
      rethrow;
    } on Object catch (error) {
      throw _translator.translate(error, sql: 'RPC HEAD $name');
    } finally {
      if (ownsTransport) transport.close();
    }
  }

  /// Maps a count mode onto the PostgREST builder's option.
  CountOption _countOption(PostgrestCountMode mode) => switch (mode) {
    PostgrestCountMode.exact => CountOption.exact,
    PostgrestCountMode.planned => CountOption.planned,
    PostgrestCountMode.estimated => CountOption.estimated,
    PostgrestCountMode.none => throw IllegalArgumentException('A count mode of none does not request a count'),
  };

  /// Renders an RPC argument for the query string of a HEAD request.
  String _rpcQueryValue(Object? value) {
    if (value is Iterable && value is! String) {
      return '{${value.join(',')}}';
    }
    return '$value';
  }

  /// Reads the total from a `Content-Range` header such as `0-9/42`.
  int? _parseCount(String? contentRange) {
    if (contentRange == null || contentRange.isEmpty) return null;
    final total = contentRange.split('/').last;
    if (total == '*') return null;
    return int.tryParse(total);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (_ownsClient) {
      await _client.dispose();
    }
  }

  /// Builds the default client with Supabase headers and schema.
  static PostgrestClient _createClient(SupabaseConfig config) {
    final key = config.getApiKey();
    return PostgrestClient(
      config.getRestUrl(),
      headers: {'apikey': key, 'Authorization': 'Bearer $key'},
      schema: config.schema.trim().isEmpty ? 'public' : config.schema.trim(),
    );
  }

  /// Applies every filter clause to [builder] in order.
  PostgrestFilterBuilder<T> _applyFilters<T>(PostgrestFilterBuilder<T> builder, List<PostgrestFilter> filters) {
    var current = builder;
    for (final filter in filters) {
      final operator = filter.getBaseOperator();
      if (filter.isNegated()) {
        current = current.not(filter.column, operator, _negatedValue(filter));
      } else if (operator == 'is') {
        current = current.isFilter(filter.column, _isValue(filter));
      } else {
        current = current.filter(filter.column, operator, filter.value);
      }
    }
    return current;
  }

  /// Operand for a negated clause; `not.is.null` needs a literal null.
  Object? _negatedValue(PostgrestFilter filter) {
    if (filter.getBaseOperator() == 'is') {
      return _isValue(filter)?.toString() ?? 'null';
    }
    return filter.value;
  }

  /// Parses the operand of an `is` clause, which PostgREST restricts to
  /// `true`, `false` or `null`.
  bool? _isValue(PostgrestFilter filter) {
    final value = filter.value;
    if (value == null) return null;
    if (value is bool) return value;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'null') return null;
      if (normalized == 'true') return true;
      if (normalized == 'false') return false;
    }
    throw IllegalArgumentException('The PostgREST "is" operator accepts true, false or null, got "$value" on "${filter.column}"');
  }

  /// Runs [action] and translates any failure.
  Future<T> _guard<T>(
    Future<T> Function() action,
    String operation,
    String table,
  ) async {
    try {
      return await action();
    } on Object catch (error) {
      throw _translator.translate(error, sql: '$operation $table');
    }
  }

  /// Copies PostgREST rows into caller-owned maps.
  List<Map<String, Object?>> _rows(List<PostgrestMap> data) => [
    for (final row in data) Map<String, Object?>.from(row),
  ];
}
