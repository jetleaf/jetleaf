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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/driver.dart';

import '../transport/realtime_transport.dart';

/// {@template jetleaf_realtime_database_client}
/// A [DatabaseClient] over a [RealtimeTransport], exposing path-based reads,
/// writes and streams and a document view of the tree.
///
/// The Realtime Database stores a JSON tree, so the primary API is path based:
/// [get], [set], [update], [push], [remove], [onValue] and [onChild] forward to
/// the transport. On top of that, the `DocumentCapableClient` methods treat a
/// collection name as a tree path and each map-valued child as one document,
/// with the child key exposed as the `_id` field. That makes repository code
/// written for a document store usable against the tree without pretending the
/// two are identical.
///
/// ### Contract and invariants
/// - Paths are normalized: leading, trailing and duplicate `/` are ignored, so
///   `users/ada`, `/users/ada` and `users/ada/` address the same node.
/// - A materialized document is a child map plus `_id`, which mirrors the
///   child key. `_id` is never written back to the tree.
/// - Filter-based updates and deletes read the children, decide in Dart, then
///   write them back. They are not atomic; the transport seam exposes no
///   transaction API, and a concurrent writer can interleave.
/// - Transport failures are translated through [DatabaseExceptionTranslator].
/// - Unsupported capabilities throw [UnsupportedOperationException], and
///   operations after [close] throw [IllegalStateException].
///
/// ### Example
/// ```dart
/// final client = RealtimeDatabaseClient(transport);
/// await client.set('presence/ada', {'online': true});
/// print(await client.get('presence/ada'));
/// await for (final event in client.onValue('presence')) {
///   print(event.getValue());
/// }
/// ```
///
/// ### See Also
/// - [RealtimeTransport]
/// - [RealtimeEvent]
/// - [RealtimeChildEvent]
/// {@endtemplate}
final class RealtimeDatabaseClient extends DatabaseClient implements DocumentCapableClient {
  /// {@template jetleaf_realtime_database_client_class}
  /// Reflective [Class] handle for [RealtimeDatabaseClient].
  ///
  /// It identifies the client type in the runtime registry without mirrors
  /// and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<RealtimeDatabaseClient> CLASS = Class<RealtimeDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_realtime_database_client_document_id_field}
  /// The field a materialized document uses for its child key.
  ///
  /// It is `_id`, matching the Firestore client in this package. The value is
  /// added on read when the child map does not already have it and is stripped
  /// before any write, so the tree never stores the synthetic id.
  /// {@endtemplate}
  static const String DOCUMENT_ID_FIELD = '_id';

  /// {@template jetleaf_realtime_database_client_transport}
  /// The transport every operation is sent to.
  ///
  /// Set once in the constructor. [close] closes it only when
  /// [_ownsTransport] is `true`; a client leased by [RealtimeConnectionFactory]
  /// leaves the shared transport open for its siblings.
  /// {@endtemplate}
  final RealtimeTransport _transport;

  /// {@template jetleaf_realtime_database_client_owns_transport}
  /// Whether [close] is responsible for closing [_transport].
  ///
  /// `true` for a directly constructed client, `false` for one leased by
  /// [RealtimeConnectionFactory], which owns the shared transport.
  /// {@endtemplate}
  final bool _ownsTransport;

  /// {@template jetleaf_realtime_database_client_translator}
  /// The translator that turns transport errors into Jetleaf exceptions.
  ///
  /// Defaults to [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_realtime_database_client_closed}
  /// Whether [close] has run, making it idempotent and rejecting later calls.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_realtime_database_client_constructor}
  /// Creates a client over [transport].
  ///
  /// ### Parameters
  /// - [transport]: the Realtime Database transport.
  /// - [ownsTransport]: whether [close] should close [transport]. Defaults to
  ///   `true`; [RealtimeConnectionFactory] passes `false` because it shares
  ///   one transport between leases.
  /// - [translator]: the error translator; defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  RealtimeDatabaseClient(
    this._transport, {
    bool ownsTransport = true,
    DatabaseExceptionTranslator translator = const DefaultDatabaseExceptionTranslator(),
  })  : _ownsTransport = ownsTransport,
        _translator = translator;

  /// {@template jetleaf_realtime_database_client_get_transport}
  /// Returns the transport this client is bound to.
  ///
  /// ### Returns
  /// The transport supplied to the constructor, never `null`.
  /// {@endtemplate}
  RealtimeTransport getTransport() => _transport;

  @override
  bool supportsSql() => false;

  @override
  bool supportsDocuments() => true;

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) {
    throw UnsupportedOperationException('Realtime Database does not support SQL statements; use the path or document operations instead');
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) {
    throw UnsupportedOperationException('Realtime Database does not support SQL statements; use the path or document operations instead');
  }

  @override
  Future<int?> getLastInsertId() {
    throw UnsupportedOperationException('Realtime Database child keys are strings carried in $DOCUMENT_ID_FIELD; there is no integer last insert id');
  }

  @override
  Future<void> beginTransaction() {
    throw UnsupportedOperationException('jetleaf_data_firebase does not expose Realtime Database transactions; use a transport that supports them');
  }

  @override
  Future<void> commitTransaction() {
    throw UnsupportedOperationException('jetleaf_data_firebase does not expose Realtime Database transactions; there is nothing to commit');
  }

  @override
  Future<void> rollbackTransaction() {
    throw UnsupportedOperationException('jetleaf_data_firebase does not expose Realtime Database transactions; there is nothing to roll back');
  }

  @override
  Future<void> setReadOnly(bool readOnly) {
    throw UnsupportedOperationException('Realtime Database operations have no transaction to mark read-only');
  }

  @override
  bool supportsIsolationLevels() => false;

  @override
  Future<void> setIsolationLevel(Isolation isolation) {
    throw UnsupportedOperationException('Realtime Database does not support isolation levels');
  }

  @override
  bool supportsSavepoints() => false;

  @override
  Future<void> createSavepoint(String name) {
    throw UnsupportedOperationException('Realtime Database does not support savepoints');
  }

  @override
  Future<void> rollbackToSavepoint(String name) {
    throw UnsupportedOperationException('Realtime Database does not support savepoints');
  }

  @override
  Future<void> releaseSavepoint(String name) {
    throw UnsupportedOperationException('Realtime Database does not support savepoints');
  }

  /// {@template jetleaf_realtime_database_client_get}
  /// Reads the value at [path].
  ///
  /// ### Parameters
  /// - [path]: the slash-separated tree path; `''` and `'/'` address the root.
  ///
  /// ### Returns
  /// The JSON-like value at the path - `null`, a primitive, a list or a
  /// `Map<String, Object?>` - or `null` when the path is missing.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<Object?> get(String path) {
    _checkOpen();
    return _guard('get($path)', () => _transport.get(_normalize(path)));
  }

  /// {@template jetleaf_realtime_database_client_set}
  /// Replaces the value at [path].
  ///
  /// A `null` [value] deletes the node, which is how the Realtime Database
  /// expresses removal through a write.
  ///
  /// ### Parameters
  /// - [path]: the target path.
  /// - [value]: the new JSON-like value, or `null` to delete.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<void> set(String path, Object? value) {
    _checkOpen();
    return _guard('set($path)', () => _transport.set(_normalize(path), value));
  }

  /// {@template jetleaf_realtime_database_client_update}
  /// Merges [values] into the node at [path].
  ///
  /// The merge is shallow: a key replaces the whole value at that key. A key
  /// containing `/` is a multi-path update relative to [path], as the Realtime
  /// Database defines it.
  ///
  /// ### Parameters
  /// - [path]: the target path.
  /// - [values]: the keys to merge.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<void> update(String path, Map<String, Object?> values) {
    _checkOpen();
    return _guard('update($path)', () => _transport.update(_normalize(path), values));
  }

  /// {@template jetleaf_realtime_database_client_push}
  /// Appends [value] under a generated child key and returns that key.
  ///
  /// ### Parameters
  /// - [path]: the parent path.
  /// - [value]: the value to store.
  ///
  /// ### Returns
  /// The generated child key, which sorts chronologically with its siblings.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<String> push(String path, Object? value) {
    _checkOpen();
    return _guard('push($path)', () => _transport.push(_normalize(path), value));
  }

  /// {@template jetleaf_realtime_database_client_remove}
  /// Deletes the subtree at [path].
  ///
  /// Removing a missing path is not an error.
  ///
  /// ### Parameters
  /// - [path]: the subtree to delete.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<void> remove(String path) {
    _checkOpen();
    return _guard('remove($path)', () => _transport.remove(_normalize(path)));
  }

  /// {@template jetleaf_realtime_database_client_on_value}
  /// Streams the value at [path] on every change.
  ///
  /// ### Parameters
  /// - [path]: the subtree to watch.
  ///
  /// ### Returns
  /// A stream whose first event is the current value and whose later events
  /// carry each snapshot. Stream errors are translated like request errors.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed.
  /// {@endtemplate}
  Stream<RealtimeEvent> onValue(String path) {
    _checkOpen();
    return _guardStream('onValue($path)', _transport.onValue(_normalize(path)));
  }

  /// {@template jetleaf_realtime_database_client_on_child}
  /// Streams child-level changes under [path].
  ///
  /// ### Parameters
  /// - [path]: the parent path to watch.
  ///
  /// ### Returns
  /// A stream of added, changed and removed events for the direct children.
  /// Stream errors are translated like request errors.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed.
  /// {@endtemplate}
  Stream<RealtimeChildEvent> onChild(String path) {
    _checkOpen();
    return _guardStream('onChild($path)', _transport.onChild(_normalize(path)));
  }

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) {
    _checkOpen();
    final path = _normalize(collection);
    return _guard('insertDocument($collection)', () async {
      final explicitId = document[DOCUMENT_ID_FIELD];
      if (explicitId is String && explicitId.isNotEmpty) {
        await _transport.set(_join(path, explicitId), _stripId(document));
        return {...document, DOCUMENT_ID_FIELD: explicitId};
      }
      final id = await _transport.push(path, _stripId(document));
      return {...document, DOCUMENT_ID_FIELD: id};
    });
  }

  @override
  Future<int> updateDocuments(
    String collection,
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) {
    _checkOpen();
    final path = _normalize(collection);
    return _guard('updateDocuments($collection)', () async {
      final children = await _readChildren(path);
      var count = 0;
      for (final entry in children.entries) {
        if (!_matches(entry.value, filter)) continue;
        final updated = _applyUpdate(entry.value, update);
        await _transport.set(_join(path, entry.key), _stripId(updated));
        count++;
      }
      return count;
    });
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) {
    _checkOpen();
    final path = _normalize(collection);
    return _guard('deleteDocuments($collection)', () async {
      final children = await _readChildren(path);
      var count = 0;
      for (final entry in children.entries) {
        if (!_matches(entry.value, filter)) continue;
        await _transport.remove(_join(path, entry.key));
        count++;
      }
      return count;
    });
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    _checkOpen();
    if (limit != null && limit < 0) {
      throw IllegalArgumentException('findDocuments limit must not be negative, got $limit');
    }
    if (skip != null && skip < 0) {
      throw IllegalArgumentException('findDocuments skip must not be negative, got $skip');
    }
    final path = _normalize(collection);
    return _guard('findDocuments($collection)', () async {
      final children = await _readChildren(path);
      final documents = <Map<String, Object?>>[
        for (final document in children.values)
          if (_matches(document, filter)) document,
      ];
      _sort(documents, sort);
      final start = skip ?? 0;
      final end = limit == null ? documents.length : start + limit;
      if (start >= documents.length) return const <Map<String, Object?>>[];
      return documents.sublist(start, end > documents.length ? documents.length : end);
    });
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) {
    _checkOpen();
    final path = _normalize(collection);
    return _guard('countDocuments($collection)', () async {
      final children = await _readChildren(path);
      var count = 0;
      for (final document in children.values) {
        if (_matches(document, filter)) count++;
      }
      return count;
    });
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (_ownsTransport) await _transport.close();
  }

  /// {@template jetleaf_realtime_database_client_normalize}
  /// Normalizes a tree path for the transport.
  ///
  /// It trims the input, collapses repeated separators and removes leading
  /// and trailing ones. The root is represented as `/`; every other path has
  /// no leading slash, which is the form the transport contract uses.
  ///
  /// ### Parameters
  /// - [path]: the raw path.
  ///
  /// ### Returns
  /// `/` for an empty path, otherwise the path without leading or trailing
  /// separators.
  /// {@endtemplate}
  String _normalize(String path) {
    final collapsed = path.trim().replaceAll(RegExp('/+'), '/');
    if (collapsed.isEmpty || collapsed == '/') return '/';
    var normalized = collapsed;
    if (normalized.startsWith('/')) normalized = normalized.substring(1);
    if (normalized.endsWith('/')) normalized = normalized.substring(0, normalized.length - 1);
    return normalized;
  }

  /// {@template jetleaf_realtime_database_client_join}
  /// Joins a parent path and a child key into one normalized path.
  ///
  /// ### Parameters
  /// - [parent]: the normalized or raw parent path.
  /// - [child]: the child key or relative path.
  ///
  /// ### Returns
  /// The combined path, or [child] alone when the parent is the root.
  /// {@endtemplate}
  String _join(String parent, String child) {
    final base = _normalize(parent);
    final relative = _normalize(child);
    if (base == '/') return relative;
    if (relative == '/') return base;
    return '$base/$relative';
  }

  /// {@template jetleaf_realtime_database_client_read_children}
  /// Reads the map-valued children of [path] as documents.
  ///
  /// A child is a document only when its value is a map; primitive, list and
  /// `null` children are skipped because they have no field structure. Each
  /// document gets `_id` set to its child key when the stored map has no such
  /// field.
  ///
  /// ### Parameters
  /// - [path]: the normalized collection path.
  ///
  /// ### Returns
  /// A map from child key to materialized document, in the tree's iteration
  /// order. It is empty when the path is missing or holds no map children.
  /// {@endtemplate}
  Future<Map<String, Map<String, Object?>>> _readChildren(String path) async {
    final raw = await _transport.get(path);
    final tree = _asStringKeyedMap(raw);
    if (tree == null) return <String, Map<String, Object?>>{};
    final children = <String, Map<String, Object?>>{};
    for (final entry in tree.entries) {
      final child = _asStringKeyedMap(entry.value);
      if (child == null) continue;
      final document = Map<String, Object?>.from(child);
      document.putIfAbsent(DOCUMENT_ID_FIELD, () => entry.key);
      children[entry.key] = document;
    }
    return children;
  }

  /// {@template jetleaf_realtime_database_client_as_string_keyed_map}
  /// Converts a JSON-like value to a `Map<String, Object?>` when it is a map.
  ///
  /// The transport may return `Map<String, dynamic>` or a map with non-string
  /// keys, so the entries are copied with their keys stringified rather than
  /// cast, which would risk a [TypeError].
  ///
  /// ### Parameters
  /// - [value]: the raw value.
  ///
  /// ### Returns
  /// A new string-keyed map, or `null` when [value] is not a map.
  /// {@endtemplate}
  Map<String, Object?>? _asStringKeyedMap(Object? value) {
    if (value is! Map) return null;
    final result = <String, Object?>{};
    for (final entry in value.entries) {
      result['${entry.key}'] = entry.value;
    }
    return result;
  }

  /// {@template jetleaf_realtime_database_client_strip_id}
  /// Returns [document] without the synthetic `_id` field.
  ///
  /// The child key already identifies the node in the tree, so writing `_id`
  /// back would duplicate it as data. A map that never had the field is
  /// returned as a copy anyway, so callers cannot mutate stored state through
  /// it.
  ///
  /// ### Parameters
  /// - [document]: the materialized document.
  ///
  /// ### Returns
  /// A shallow copy with [DOCUMENT_ID_FIELD] removed.
  /// {@endtemplate}
  Map<String, Object?> _stripId(Map<String, Object?> document) =>
      Map<String, Object?>.from(document)..remove(DOCUMENT_ID_FIELD);

  /// {@template jetleaf_realtime_database_client_matches}
  /// Tests a document against a filter document.
  ///
  /// A filter entry whose value is a map of `$` operators is evaluated by
  /// [_matchesOperators]; any other value is an equality test. Dotted keys
  /// address nested map fields. An empty filter matches everything.
  ///
  /// ### Parameters
  /// - [document]: the materialized document.
  /// - [filter]: the filter document.
  ///
  /// ### Returns
  /// `true` when every entry matches.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for an unknown operator.
  /// {@endtemplate}
  bool _matches(Map<String, Object?> document, Map<String, Object?> filter) {
    for (final entry in filter.entries) {
      final actual = _readField(document, entry.key);
      final expected = entry.value;
      if (expected is Map) {
        final operators = _asStringKeyedMap(expected);
        if (operators != null && operators.keys.any((key) => key.startsWith('\$'))) {
          if (!_matchesOperators(actual, operators)) return false;
          continue;
        }
      }
      if (!_equals(actual, expected)) return false;
    }
    return true;
  }

  /// {@template jetleaf_realtime_database_client_matches_operators}
  /// Evaluates one operator map against a value.
  ///
  /// Supported operators are `$eq`, `$ne`, `$gt`, `$gte`, `$lt`, `$lte`,
  /// `$in`, `$nin`, `$exists`, `$regex` with `$options` and `$not`. All
  /// operators in the map must hold.
  ///
  /// ### Parameters
  /// - [actual]: the document value, or `null` when the field is missing.
  /// - [operators]: the operator map.
  ///
  /// ### Returns
  /// `true` when the value satisfies every operator.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for an unknown operator, and
  /// [IllegalArgumentException] for an invalid `$regex` pattern.
  /// {@endtemplate}
  bool _matchesOperators(Object? actual, Map<String, Object?> operators) {
    for (final entry in operators.entries) {
      final expected = entry.value;
      final matched = switch (entry.key) {
        '\$eq' => _equals(actual, expected),
        '\$ne' => !_equals(actual, expected),
        '\$gt' => _compareWith(actual, expected, (compared) => compared > 0),
        '\$gte' => _compareWith(actual, expected, (compared) => compared >= 0),
        '\$lt' => _compareWith(actual, expected, (compared) => compared < 0),
        '\$lte' => _compareWith(actual, expected, (compared) => compared <= 0),
        '\$in' => _inList(actual, expected, negate: false),
        '\$nin' => _inList(actual, expected, negate: true),
        '\$exists' => (actual != null) == (expected == true),
        '\$regex' => _matchesRegex(actual, expected, operators['\$options']),
        '\$options' => true,
        '\$not' => _notMatches(actual, expected),
        _ => throw UnsupportedOperationException('RealtimeDatabaseClient filter does not support operator "${entry.key}"'),
      };
      if (!matched) return false;
    }
    return true;
  }

  /// {@template jetleaf_realtime_database_client_matches_regex}
  /// Applies a `$regex` operator to a value.
  ///
  /// The pattern is the expected value's string form, and `$options` may carry
  /// `i` for case-insensitive matching. A non-string value never matches.
  ///
  /// ### Parameters
  /// - [actual]: the document value.
  /// - [pattern]: the regular expression source.
  /// - [options]: the `$options` value, typically `'i'`.
  ///
  /// ### Returns
  /// `true` when [actual] is a [String] that contains a match.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the pattern is not a valid regular
  /// expression; the core `FormatException` is not leaked.
  /// {@endtemplate}
  bool _matchesRegex(Object? actual, Object? pattern, Object? options) {
    if (actual is! String) return false;
    try {
      final expression = RegExp(
        pattern?.toString() ?? '',
        caseSensitive: options?.toString().contains('i') != true,
      );
      return expression.hasMatch(actual);
    } on FormatException catch (error) {
      throw IllegalArgumentException('Invalid \$regex pattern "$pattern": ${error.message}');
    }
  }

  /// {@template jetleaf_realtime_database_client_read_field}
  /// Reads a possibly dotted field path from a document.
  ///
  /// Each segment descends into a map; a missing segment yields `null`, which
  /// is indistinguishable from a stored `null`. That matches the filter
  /// semantics of `$exists` and equality in this client.
  ///
  /// ### Parameters
  /// - [document]: the document to read.
  /// - [field]: a field name, or a dotted path such as `profile.city`.
  ///
  /// ### Returns
  /// The value at the path, or `null`.
  /// {@endtemplate}
  Object? _readField(Map<String, Object?> document, String field) {
    Object? current = document;
    for (final segment in field.split('.')) {
      final map = _asStringKeyedMap(current);
      if (map == null || !map.containsKey(segment)) return null;
      current = map[segment];
    }
    return current;
  }

  /// {@template jetleaf_realtime_database_client_equals}
  /// Compares two document values for equality.
  ///
  /// It delegates to [Object.==] after normalizing numbers: an `int` and a
  /// `double` with the same value are equal, since JSON has one number type.
  ///
  /// ### Parameters
  /// - [left], [right]: the values to compare.
  ///
  /// ### Returns
  /// `true` when both are numbers of equal value, or when `left == right`.
  /// {@endtemplate}
  bool _equals(Object? left, Object? right) {
    if (left is num && right is num) return left == right;
    return left == right;
  }

  /// {@template jetleaf_realtime_database_client_compare}
  /// Orders two document values for range operators.
  ///
  /// Numbers, dates and strings compare naturally. Values that are not
  /// comparable (different types, `null`, booleans) yield `null` so a range
  /// operator never matches them instead of throwing mid-filter.
  ///
  /// ### Parameters
  /// - [left]: the document value.
  /// - [right]: the filter bound.
  ///
  /// ### Returns
  /// A negative number, zero or a positive number when the values compare,
  /// and `null` when they cannot be compared.
  /// {@endtemplate}
  int? _compare(Object? left, Object? right) {
    if (left is num && right is num) return left.compareTo(right);
    if (left is DateTime && right is DateTime) return left.compareTo(right);
    if (left is String && right is String) return left.compareTo(right);
    return null;
  }

  /// {@template jetleaf_realtime_database_client_compare_with}
  /// Applies a predicate to the ordering of two values.
  ///
  /// It exists so range operators can express "compare, but never match
  /// incomparable values" without repeating the null check in every switch
  /// arm.
  ///
  /// ### Parameters
  /// - [left]: the document value.
  /// - [right]: the filter bound.
  /// - [test]: the predicate applied to the comparison result.
  ///
  /// ### Returns
  /// `false` when the values cannot be compared; otherwise `test(comparison)`.
  /// {@endtemplate}
  bool _compareWith(Object? left, Object? right, bool Function(int comparison) test) {
    final comparison = _compare(left, right);
    return comparison != null && test(comparison);
  }

  /// {@template jetleaf_realtime_database_client_in_list}
  /// Evaluates `$in` or `$nin` against a value.
  ///
  /// ### Parameters
  /// - [actual]: the document value.
  /// - [expected]: the candidate list; must be iterable.
  /// - [negate]: `true` for `$nin`.
  ///
  /// ### Returns
  /// Whether the value is (or is not) a member of the candidates.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [expected] is not iterable.
  /// {@endtemplate}
  bool _inList(Object? actual, Object? expected, {required bool negate}) {
    if (expected is! Iterable) {
      throw IllegalArgumentException(
        '\$${negate ? 'nin' : 'in'} requires an iterable value, got ${expected.runtimeType}',
      );
    }
    final found = expected.any((item) => _equals(actual, item));
    return negate ? !found : found;
  }

  /// {@template jetleaf_realtime_database_client_not_matches}
  /// Negates a nested operator map for `$not`.
  ///
  /// ### Parameters
  /// - [actual]: the document value.
  /// - [expected]: the nested operator map.
  ///
  /// ### Returns
  /// `true` when the nested operators do not all hold.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [expected] is not a map.
  /// {@endtemplate}
  bool _notMatches(Object? actual, Object? expected) {
    final nested = _requireMap('\$not', expected);
    return !_matchesOperators(actual, nested);
  }

  /// {@template jetleaf_realtime_database_client_apply_update}
  /// Applies an update document to a materialized document.
  ///
  /// Plain keys set a field. Recognized operators are `$set`, `$unset`, `$inc`,
  /// `$push` and `$pull`. The input is not mutated: a copy is edited and
  /// returned. The synthetic `_id` is preserved by the caller, which strips it
  /// before writing.
  ///
  /// ### Parameters
  /// - [document]: the current document.
  /// - [update]: field values or operator maps.
  ///
  /// ### Returns
  /// The updated copy.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for an unknown `$` operator, and
  /// [IllegalArgumentException] when an operator's value has the wrong shape.
  /// {@endtemplate}
  Map<String, Object?> _applyUpdate(Map<String, Object?> document, Map<String, Object?> update) {
    final result = Map<String, Object?>.from(document);
    for (final entry in update.entries) {
      switch (entry.key) {
        case '\$set':
          result.addAll(_requireMap(entry.key, entry.value));
        case '\$unset':
          final fields = entry.value;
          if (fields is Iterable) {
            for (final field in fields) {
              result.remove('$field');
            }
          } else {
            result.remove('$fields');
          }
        case '\$inc':
          for (final change in _requireMap(entry.key, entry.value).entries) {
            final current = result[change.key];
            final delta = change.value;
            if (current != null && current is! num || delta is! num) {
              throw IllegalArgumentException('\$inc requires numeric values for "${change.key}", got ${current.runtimeType} and ${delta.runtimeType}');
            }
            result[change.key] = (current as num? ?? 0) + delta;
          }
        case '\$push':
          for (final change in _requireMap(entry.key, entry.value).entries) {
            final current = result[change.key];
            final list = current is List ? List<Object?>.from(current) : <Object?>[];
            list.add(change.value);
            result[change.key] = list;
          }
        case '\$pull':
          for (final change in _requireMap(entry.key, entry.value).entries) {
            final current = result[change.key];
            if (current is List) {
              result[change.key] = [
                for (final item in current)
                  if (!_equals(item, change.value)) item,
              ];
            }
          }
        default:
          if (entry.key.startsWith('\$')) {
            throw UnsupportedOperationException('RealtimeDatabaseClient update does not support operator "${entry.key}"');
          }
          result[entry.key] = entry.value;
      }
    }
    return result;
  }

  /// {@template jetleaf_realtime_database_client_require_map}
  /// Returns an operator's value as a string-keyed map.
  ///
  /// ### Parameters
  /// - [operator]: the operator name, used in the error message.
  /// - [value]: the operator's value.
  ///
  /// ### Returns
  /// The value as a `Map<String, Object?>`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [value] is not a map.
  /// {@endtemplate}
  Map<String, Object?> _requireMap(String operator, Object? value) {
    final map = _asStringKeyedMap(value);
    if (map == null) {
      throw IllegalArgumentException('$operator requires a map value, got ${value.runtimeType}');
    }
    return map;
  }

  /// {@template jetleaf_realtime_database_client_sort}
  /// Sorts documents in place by a sort document.
  ///
  /// A numeric value is ascending when positive and descending when negative;
  /// the strings `asc` and `desc` are accepted case-insensitively. Clauses are
  /// applied in map iteration order. `null` sorts after every value.
  ///
  /// ### Parameters
  /// - [documents]: the list to sort.
  /// - [sort]: the sort document, or `null` to leave the order unchanged.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for a direction that is neither a number nor
  /// `asc`/`desc`.
  /// {@endtemplate}
  void _sort(List<Map<String, Object?>> documents, Map<String, Object?>? sort) {
    if (sort == null || sort.isEmpty) return;
    final clauses = <(String, int)>[];
    for (final entry in sort.entries) {
      final direction = entry.value;
      final descending = switch (direction) {
        num value => value < 0,
        String value when value.toLowerCase() == 'desc' => true,
        String value when value.toLowerCase() == 'asc' => false,
        _ => throw IllegalArgumentException('Sort direction for "${entry.key}" must be a number or "asc"/"desc", got $direction'),
      };
      clauses.add((entry.key, descending ? -1 : 1));
    }
    documents.sort((left, right) {
      for (final (field, direction) in clauses) {
        final a = _readField(left, field);
        final b = _readField(right, field);
        if (a == null && b == null) continue;
        if (a == null) return 1;
        if (b == null) return -1;
        final compared = _compare(a, b);
        if (compared == null) continue;
        if (compared != 0) return compared * direction;
      }
      return 0;
    });
  }

  /// {@template jetleaf_realtime_database_client_guard}
  /// Runs [action], translating transport errors into Jetleaf exceptions.
  ///
  /// Jetleaf [RuntimeException]s are rethrown unchanged, other [Exception]s
  /// are translated with [description] as the failing operation, and Dart
  /// `Error`s propagate untouched.
  ///
  /// ### Parameters
  /// - [description]: the operation label used in the translated message.
  /// - [action]: the transport call.
  ///
  /// ### Returns
  /// The value produced by [action].
  ///
  /// ### Throws
  /// [DataAccessException] (or a subtype) for translated transport errors.
  /// {@endtemplate}
  Future<T> _guard<T>(String description, Future<T> Function() action) async {
    try {
      return await action();
    } on RuntimeException {
      rethrow;
    } on Exception catch (error) {
      throw _translator.translate(error, sql: description);
    }
  }

  /// {@template jetleaf_realtime_database_client_guard_stream}
  /// Wraps [source] so its errors are translated like [_guard]'s.
  ///
  /// ### Parameters
  /// - [description]: the operation label used in translated messages.
  /// - [source]: the transport stream.
  ///
  /// ### Returns
  /// A stream with the same data and done events and translated errors.
  /// {@endtemplate}
  Stream<T> _guardStream<T>(String description, Stream<T> source) {
    return source.transform(
      StreamTransformer<T, T>.fromHandlers(
        handleError: (error, stackTrace, sink) {
          if (error is RuntimeException) {
            sink.addError(error, stackTrace);
          } else if (error is Exception) {
            sink.addError(_translator.translate(error, sql: description), stackTrace);
          } else {
            sink.addError(error, stackTrace);
          }
        },
      ),
    );
  }

  /// {@template jetleaf_realtime_database_client_check_open}
  /// Throws when the client has already been closed.
  ///
  /// ### Throws
  /// [IllegalStateException] when [close] has run.
  /// {@endtemplate}
  void _checkOpen() {
    if (_closed) {
      throw IllegalStateException('This RealtimeDatabaseClient has been closed');
    }
  }
}
