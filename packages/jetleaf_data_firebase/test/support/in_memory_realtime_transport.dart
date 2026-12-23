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
import 'dart:convert';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_firebase/realtime.dart';

/// An in-memory [RealtimeTransport] for tests.
///
/// Writes flatten maps into leaf paths, reads rebuild the nested value, and
/// `onValue`/`onChild` are controller-backed so cancelling a subscription
/// completes promptly. Set [failReads] to make reads throw a plain [Exception]
/// and exercise the client's error translation.
final class InMemoryRealtimeTransport implements RealtimeTransport {
  /// When true, every read throws `Exception('connection reset by peer')`.
  bool failReads = false;

  final Map<String, Object?> _tree = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int _sequence = 0;
  bool _closed = false;

  @override
  Future<Object?> get(String path) async {
    _checkOpen();
    if (failReads) throw Exception('connection reset by peer');
    final normalized = _normalize(path);
    if (_tree.containsKey(normalized) && _tree[normalized] is! Map) {
      return _tree[normalized];
    }
    final result = <String, Object?>{};
    final prefix = normalized == '/' ? '' : '$normalized/';
    for (final entry in _tree.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final relative = entry.key.substring(prefix.length).split('/');
      var cursor = result;
      for (var i = 0; i < relative.length - 1; i++) {
        final next = cursor[relative[i]];
        if (next is Map<String, Object?>) {
          cursor = next;
        } else {
          final created = <String, Object?>{};
          cursor[relative[i]] = created;
          cursor = created;
        }
      }
      cursor[relative.last] = entry.value;
    }
    if (result.isEmpty) return _tree[normalized];
    return result;
  }

  @override
  Future<void> set(String path, Object? value) async {
    _checkOpen();
    _write(path, value);
    notify();
  }

  @override
  Future<void> update(String path, Map<String, Object?> values) async {
    _checkOpen();
    for (final entry in values.entries) {
      _write(_join(path, entry.key), entry.value);
    }
    notify();
  }

  @override
  Future<String> push(String path, Object? value) async {
    _checkOpen();
    final key = 'key-${++_sequence}';
    _write(_join(path, key), value);
    notify();
    return key;
  }

  @override
  Future<void> remove(String path) async {
    _checkOpen();
    _write(path, null);
    notify();
  }

  @override
  Stream<RealtimeEvent> onValue(String path) {
    _checkOpen();
    final normalized = _normalize(path);
    late final StreamController<RealtimeEvent> controller;
    StreamSubscription<void>? changes;

    Future<void> emit() async {
      try {
        final value = await get(normalized);
        if (!controller.isClosed) controller.add(RealtimeEvent(normalized, value));
      } on Object catch (error, stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }
    }

    controller = StreamController<RealtimeEvent>(
      onListen: () {
        emit();
        changes = _changes.stream.listen((_) => emit());
      },
      onCancel: () async {
        await changes?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Stream<RealtimeChildEvent> onChild(String path) {
    _checkOpen();
    final normalized = _normalize(path);
    late final StreamController<RealtimeChildEvent> controller;
    StreamSubscription<void>? changes;
    var previous = <String, Object?>{};
    var initialized = false;
    var pending = Future<void>.value();

    Future<void> emit() async {
      final current = await _children(normalized);
      if (!initialized) {
        initialized = true;
        for (final entry in current.entries) {
          controller.add(RealtimeChildEvent(RealtimeChildEventType.added, normalized, entry.key, entry.value));
        }
      } else {
        for (final key in previous.keys) {
          if (!current.containsKey(key)) {
            controller.add(RealtimeChildEvent(RealtimeChildEventType.removed, normalized, key, null));
          }
        }
        for (final entry in current.entries) {
          if (!previous.containsKey(entry.key)) {
            controller.add(RealtimeChildEvent(RealtimeChildEventType.added, normalized, entry.key, entry.value));
          } else if (jsonEncode(previous[entry.key]) != jsonEncode(entry.value)) {
            controller.add(RealtimeChildEvent(RealtimeChildEventType.changed, normalized, entry.key, entry.value));
          }
        }
      }
      previous = current;
    }

    void schedule() {
      pending = pending.then((_) => emit()).catchError((Object error, StackTrace stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      });
    }

    controller = StreamController<RealtimeChildEvent>(
      onListen: () {
        schedule();
        changes = _changes.stream.listen((_) => schedule());
      },
      onCancel: () async {
        await changes?.cancel();
        await pending;
      },
    );
    return controller.stream;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _changes.close();
  }

  /// Emits one change event unless the transport is closed.
  void notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<Map<String, Object?>> _children(String path) async {
    final value = await get(path);
    if (value is! Map<String, Object?>) return <String, Object?>{};
    return value;
  }

  void _write(String path, Object? value) {
    final normalized = _normalize(path);
    final prefix = normalized == '/' ? '' : '$normalized/';
    _tree.removeWhere((key, _) => key == normalized || key.startsWith(prefix));
    if (value == null) return;
    if (value is Map) {
      for (final entry in value.entries) {
        _write(_join(normalized, '${entry.key}'), entry.value);
      }
      return;
    }
    _tree[normalized] = value is List ? List<Object?>.from(value) : value;
  }

  void _checkOpen() {
    if (_closed) throw IllegalStateException('The in-memory Realtime transport is closed');
  }

  String _normalize(String path) {
    final collapsed = path.trim().replaceAll(RegExp('/+'), '/');
    if (collapsed.isEmpty || collapsed == '/') return '/';
    var normalized = collapsed;
    if (normalized.startsWith('/')) normalized = normalized.substring(1);
    if (normalized.endsWith('/')) normalized = normalized.substring(0, normalized.length - 1);
    return normalized;
  }

  String _join(String parent, String child) {
    final base = _normalize(parent);
    final relative = _normalize(child);
    if (base == '/') return relative;
    if (relative == '/') return base;
    return '$base/$relative';
  }
}
