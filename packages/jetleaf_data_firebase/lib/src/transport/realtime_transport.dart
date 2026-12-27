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

/// {@template jetleaf_realtime_event}
/// One value snapshot delivered by [RealtimeTransport.onValue].
///
/// A listener receives the whole value at a path whenever it changes, which
/// matches the Realtime Database `value` event: the payload is the current
/// subtree, not a delta. A removed subtree is delivered with a `null` value.
///
/// ### Contract and invariants
/// - [getPath] is the normalized path the listener subscribed to.
/// - [getValue] is a JSON-like value: `null`, a primitive, a list or a
///   `Map<String, Object?>`.
///
/// ### See Also
/// - [RealtimeChildEvent]
/// {@endtemplate}
final class RealtimeEvent with EqualsAndHashCode {
  /// {@template jetleaf_realtime_event_class}
  /// Reflective [Class] handle for [RealtimeEvent].
  ///
  /// It identifies the event value in the runtime registry without mirrors
  /// and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<RealtimeEvent> CLASS = Class<RealtimeEvent>(null, PackageNames.DATA);

  /// {@template jetleaf_realtime_event_path}
  /// The path whose value changed.
  ///
  /// It is stored as given by the transport and read by [getPath]. It is part
  /// of the value equality so two snapshots of different paths differ even
  /// when their values are equal.
  /// {@endtemplate}
  final String _path;

  /// {@template jetleaf_realtime_event_value}
  /// The current value at the path.
  ///
  /// `null` means the subtree was removed (or never existed). It is read by
  /// [getValue] and is not defensively copied, so treat maps and lists as
  /// read-only.
  /// {@endtemplate}
  final Object? _value;

  /// {@template jetleaf_realtime_event_constructor}
  /// Creates a value snapshot.
  ///
  /// ### Parameters
  /// - [path]: the path the listener subscribed to.
  /// - [value]: the current value, or `null` when the subtree was removed.
  ///
  /// ### Example
  /// ```dart
  /// final event = RealtimeEvent('users/ada', {'name': 'Ada'});
  /// print(event.getValue());
  /// ```
  /// {@endtemplate}
  const RealtimeEvent(this._path, this._value);

  /// {@template jetleaf_realtime_event_get_path}
  /// Returns the path whose value changed.
  ///
  /// ### Returns
  /// The path supplied to the constructor.
  /// {@endtemplate}
  String getPath() => _path;

  /// {@template jetleaf_realtime_event_get_value}
  /// Returns the current value at the path.
  ///
  /// ### Returns
  /// The JSON-like subtree, or `null` when it was removed.
  /// {@endtemplate}
  Object? getValue() => _value;

  /// {@template jetleaf_realtime_event_is_removed}
  /// Reports whether the snapshot represents a removed subtree.
  ///
  /// ### Returns
  /// `true` when [getValue] is `null`.
  /// {@endtemplate}
  bool isRemoved() => _value == null;

  @override
  List<Object?> equalizedProperties() => [_path, _value];
}

/// {@template jetleaf_realtime_child_event_type}
/// The kind of change reported by [RealtimeTransport.onChild].
///
/// It mirrors the Realtime Database child events: a new child appears, an
/// existing child changes, or a child disappears.
///
/// ### See Also
/// - [RealtimeChildEvent]
/// {@endtemplate}
enum RealtimeChildEventType {
  /// {@template jetleaf_realtime_child_event_type_added}
  /// A child key appeared under the watched path.
  /// {@endtemplate}
  added,

  /// {@template jetleaf_realtime_child_event_type_changed}
  /// An existing child's value changed.
  /// {@endtemplate}
  changed,

  /// {@template jetleaf_realtime_child_event_type_removed}
  /// A child key disappeared from the watched path.
  /// {@endtemplate}
  removed,
}

/// {@template jetleaf_realtime_child_event}
/// One child-level change delivered by [RealtimeTransport.onChild].
///
/// Unlike [RealtimeEvent], which carries the whole subtree, this event names a
/// single child [getKey] under the watched path and the [RealtimeChildEventType]
/// that happened to it. A listener can update one entry instead of replacing
/// the whole map.
///
/// ### Contract and invariants
/// - [getPath] is the parent path, not the child path; combine it with
///   [getKey] to address the child.
/// - [getValue] is the child's new value, and `null` for a
///   [RealtimeChildEventType.removed] event.
///
/// ### See Also
/// - [RealtimeEvent]
/// - [RealtimeChildEventType]
/// {@endtemplate}
final class RealtimeChildEvent with EqualsAndHashCode {
  /// {@template jetleaf_realtime_child_event_class}
  /// Reflective [Class] handle for [RealtimeChildEvent].
  ///
  /// It identifies the event value in the runtime registry without mirrors
  /// and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<RealtimeChildEvent> CLASS = Class<RealtimeChildEvent>(null, PackageNames.DATA);

  /// {@template jetleaf_realtime_child_event_event_type}
  /// The kind of change: added, changed or removed.
  ///
  /// Read by [getType]; it decides whether [getValue] is a new value or `null`.
  /// {@endtemplate}
  final RealtimeChildEventType _type;

  /// {@template jetleaf_realtime_child_event_path}
  /// The parent path the listener watched.
  ///
  /// Read by [getPath]; the affected child is [getKey] under it.
  /// {@endtemplate}
  final String _path;

  /// {@template jetleaf_realtime_child_event_key}
  /// The child key that changed.
  ///
  /// It is one segment of the tree below [getPath], read by [getKey].
  /// {@endtemplate}
  final String _key;

  /// {@template jetleaf_realtime_child_event_value}
  /// The child's new value, or `null` for a removed child.
  ///
  /// Read by [getValue].
  /// {@endtemplate}
  final Object? _value;

  /// {@template jetleaf_realtime_child_event_constructor}
  /// Creates a child-level change event.
  ///
  /// ### Parameters
  /// - [type]: the kind of change.
  /// - [path]: the parent path.
  /// - [key]: the affected child key.
  /// - [value]: the child's new value; `null` for a removal.
  ///
  /// ### Example
  /// ```dart
  /// const event = RealtimeChildEvent(
  ///   RealtimeChildEventType.added,
  ///   'users',
  ///   'ada',
  ///   {'name': 'Ada'},
  /// );
  /// ```
  /// {@endtemplate}
  const RealtimeChildEvent(this._type, this._path, this._key, this._value);

  /// {@template jetleaf_realtime_child_event_get_type}
  /// Returns the kind of change.
  ///
  /// ### Returns
  /// The event type supplied to the constructor.
  /// {@endtemplate}
  RealtimeChildEventType getType() => _type;

  /// {@template jetleaf_realtime_child_event_get_path}
  /// Returns the parent path the listener watched.
  ///
  /// ### Returns
  /// The path supplied to the constructor.
  /// {@endtemplate}
  String getPath() => _path;

  /// {@template jetleaf_realtime_child_event_get_key}
  /// Returns the child key that changed.
  ///
  /// ### Returns
  /// The key supplied to the constructor.
  /// {@endtemplate}
  String getKey() => _key;

  /// {@template jetleaf_realtime_child_event_get_value}
  /// Returns the child's new value.
  ///
  /// ### Returns
  /// The new value, or `null` for a [RealtimeChildEventType.removed] event.
  /// {@endtemplate}
  Object? getValue() => _value;

  /// {@template jetleaf_realtime_child_event_get_child_path}
  /// Returns the full path of the affected child.
  ///
  /// ### Returns
  /// [getPath] and [getKey] joined with `/`, collapsing a trailing slash on
  /// the parent and omitting the separator when the parent is empty or `/`.
  /// {@endtemplate}
  String getChildPath() {
    final parent = _path.endsWith('/') ? _path.substring(0, _path.length - 1) : _path;
    if (parent.isEmpty || parent == '/') return '/$_key';
    return '$parent/$_key';
  }

  @override
  List<Object?> equalizedProperties() => [_type, _path, _key, _value];
}

/// {@template jetleaf_realtime_transport}
/// The transport seam between Jetleaf Data and a Realtime Database backend.
///
/// This package is the adapter layer: it owns the client that exposes
/// path-based reads, writes and streams, but it ships no network
/// implementation. `jetleaf_data_firebase_driver` implements this interface
/// with the Realtime Database REST and streaming APIs; applications and tests
/// can implement it with an in-memory tree.
///
/// The Realtime Database is a JSON tree, not a collection of documents, so the
/// surface is path based: [get], [set], [update], [push] and [remove] operate on
/// a slash-separated path, and [onValue] / [onChild] expose the two stream
/// shapes the service offers.
///
/// ### Contract and invariants
/// - Paths are slash separated. Implementations normalize leading, trailing
///   and duplicate separators so `users/ada`, `/users/ada` and `users/ada/`
///   address the same node.
/// - [get] returns `null` for a missing path; [remove] of a missing path is
///   not an error.
/// - [update] is a shallow merge of the given keys at the path; a key that
///   contains `/` is a multi-path update relative to the path.
/// - [onValue] and [onChild] emit the current state first, then every change,
///   and end when the subscription is cancelled or the transport closes.
/// - [close] is idempotent and terminal.
///
/// ### See Also
/// - [RealtimeDatabaseClient]
/// - [RealtimeEvent]
/// - [RealtimeChildEvent]
/// {@endtemplate}
abstract interface class RealtimeTransport {
  /// {@template jetleaf_realtime_transport_class}
  /// Reflective [Class] handle for [RealtimeTransport].
  ///
  /// It identifies the transport contract in the runtime registry without
  /// mirrors and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<RealtimeTransport> CLASS = Class<RealtimeTransport>(null, PackageNames.DATA);

  /// {@template jetleaf_realtime_transport_get}
  /// Reads the value at [path].
  ///
  /// ### Parameters
  /// - [path]: the slash-separated tree path.
  ///
  /// ### Returns
  /// The JSON-like value at the path - `null`, a primitive, a list or a
  /// `Map<String, Object?>` - or `null` when the path is missing.
  ///
  /// ### Throws
  /// The transport's error type on a failed read.
  /// {@endtemplate}
  Future<Object?> get(String path);

  /// {@template jetleaf_realtime_transport_set}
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
  /// The transport's error type on a failed write.
  /// {@endtemplate}
  Future<void> set(String path, Object? value);

  /// {@template jetleaf_realtime_transport_update}
  /// Merges [values] into the node at [path] without replacing its siblings.
  ///
  /// ### Parameters
  /// - [path]: the target path.
  /// - [values]: keys to merge; a key containing `/` is a multi-path update
  ///   relative to [path].
  ///
  /// ### Throws
  /// The transport's error type on a failed write.
  /// {@endtemplate}
  Future<void> update(String path, Map<String, Object?> values);

  /// {@template jetleaf_realtime_transport_push}
  /// Appends [value] under a new, chronologically ordered child key.
  ///
  /// The Realtime Database generates keys that sort by creation time, so a
  /// list can be read back in insertion order.
  ///
  /// ### Parameters
  /// - [path]: the parent path.
  /// - [value]: the value to store; `null` is allowed but stores nothing
  ///   useful.
  ///
  /// ### Returns
  /// The generated child key, so the caller can address the new node.
  ///
  /// ### Throws
  /// The transport's error type on a failed write.
  /// {@endtemplate}
  Future<String> push(String path, Object? value);

  /// {@template jetleaf_realtime_transport_remove}
  /// Deletes the node at [path] and everything below it.
  ///
  /// Removing a missing path is not an error.
  ///
  /// ### Parameters
  /// - [path]: the subtree to delete.
  ///
  /// ### Throws
  /// The transport's error type on a failed delete.
  /// {@endtemplate}
  Future<void> remove(String path);

  /// {@template jetleaf_realtime_transport_on_value}
  /// Streams the value at [path] whenever it changes.
  ///
  /// ### Parameters
  /// - [path]: the subtree to watch.
  ///
  /// ### Returns
  /// A stream whose first event is the current value and whose later events
  /// carry each new snapshot. A removed subtree emits a [RealtimeEvent] whose
  /// value is `null`.
  /// {@endtemplate}
  Stream<RealtimeEvent> onValue(String path);

  /// {@template jetleaf_realtime_transport_on_child}
  /// Streams child-level changes under [path].
  ///
  /// ### Parameters
  /// - [path]: the parent path to watch.
  ///
  /// ### Returns
  /// A stream of added, changed and removed events for the direct children of
  /// [path]. The initial state is delivered as one event per existing child.
  /// {@endtemplate}
  Stream<RealtimeChildEvent> onChild(String path);

  /// {@template jetleaf_realtime_transport_close}
  /// Closes the transport and releases its resources.
  ///
  /// It is idempotent and terminal: after it completes, operations are
  /// rejected and streams end.
  ///
  /// ### Returns
  /// A future that completes when the resources are released.
  /// {@endtemplate}
  Future<void> close();
}
