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

/// 🍃 **Jetleaf MongoDB testing support**
///
/// Import `package:jetleaf_data_mongo/testing.dart` in driver and application
/// tests to get a reusable in-memory document store instead of copying a fake
/// client into every test suite.
///
/// ### Exported groups
/// - [InMemoryDocumentClient] - a [DatabaseClient] backed by Dart collections
///   with document CRUD, filters, sorts, limits, cursors, tailable streams and
///   transactions/savepoints.
/// - [DocumentOperationRecorder] and [RecordedDocumentOperation] - the call log
///   used to assert what a repository or template sent to the driver.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_mongo/testing.dart';
///
/// final client = InMemoryDocumentClient();
/// await client.insertDocument('users', {'name': 'Ada'});
/// assert(client.recorder.ofKind('insert').single.collection == 'users');
/// ```
///
/// ### See Also
/// - `package:jetleaf_data_mongo/mongo.dart` for the production MongoDB surface.
library;

export './src/testing/in_memory_document_client.dart';
