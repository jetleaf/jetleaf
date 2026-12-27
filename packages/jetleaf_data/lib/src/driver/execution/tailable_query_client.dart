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

/// {@template jetleaf_tailable_query_client}
/// Optional capability of a document client to serve a **tailable** query.
///
/// A tailable cursor stays open after it reaches the end of its result set and
/// yields documents appended later. It is only meaningful on capped collections
/// or, with await-data, on oplog-style streams, and not every driver supports
/// it, so it is a separate interface rather than a method on
/// `DatabaseClient`.
///
/// The contract lives in the engine-neutral package so a repository can decide
/// whether a `@Tailable` stream method is executable without importing a
/// concrete document engine. A driver implements it and the matching
/// annotation contract [TailableQuery].
///
/// ### Usage Example
/// ```dart
/// if (client is TailableQueryClient) {
///   await for (final entry in client.tailDocuments('logs', {'level': 'error'})) {
///     print(entry);
///   }
/// }
/// ```
///
/// ### See Also
/// - [TailableQuery]
/// {@endtemplate}
abstract interface class TailableQueryClient {
  /// {@template jetleaf_tailable_query_client_class}
  /// Reflective [Class] handle for [TailableQueryClient].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the capability contract to the
  /// container and reflection utilities.
  /// {@endtemplate}
  static final Class<TailableQueryClient> CLASS = Class<TailableQueryClient>(null, PackageNames.DATA);

  /// {@template jetleaf_tailable_query_client_tail}
  /// Streams documents of [collection] matching [filter], staying open for
  /// documents appended later.
  ///
  /// ### Parameters
  /// - [collection]: the capped collection to tail.
  /// - [filter]: the query filter; empty matches everything.
  /// - [awaitData]: whether to block briefly for new data before yielding an
  ///   empty batch.
  /// - [maxAwaitTimeMS]: cap in milliseconds for each await-data poll.
  ///
  /// ### Returns
  /// A stream that completes only when the subscription is cancelled or the
  /// cursor is exhausted by the driver.
  /// {@endtemplate}
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  });
}
