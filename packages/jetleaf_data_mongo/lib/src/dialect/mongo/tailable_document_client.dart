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
import 'package:jetleaf_data/driver.dart' show TailableQueryClient;

/// {@template jetleaf_tailable_document_client}
/// Optional capability of a document client to serve a **tailable cursor**.
///
/// A tailable cursor stays open after it reaches the end of its result set and
/// yields documents appended later; it is only meaningful on capped
/// collections or, with await-data, on oplog-style streams. Not every driver
/// implements it, so it is a separate interface instead of a method on
/// `DatabaseClient`: callers check `client is TailableDocumentClient` and
/// otherwise report that tailable queries are unsupported.
///
/// ### Usage Example
/// ```dart
/// if (client is TailableDocumentClient) {
///   final logs = client.tailDocuments('logs', {'level': 'error'});
///   await for (final entry in logs) {
///     print(entry);
///   }
/// }
/// ```
///
/// ### See Also
/// - `MongoTemplate.tail`
/// - `Tailable`
/// {@endtemplate}
abstract interface class TailableDocumentClient implements TailableQueryClient {
  /// {@template jetleaf_tailable_document_client_class}
  /// Reflective [Class] handle for [TailableDocumentClient].
  /// {@endtemplate}
  static final Class<TailableDocumentClient> CLASS =
      Class<TailableDocumentClient>(null, PackageNames.DATA);

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  });
}
