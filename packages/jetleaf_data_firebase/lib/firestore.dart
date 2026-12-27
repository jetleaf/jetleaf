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

/// 🌩 **Jetleaf Firestore Adapter**
///
/// Everything a Firestore-backed application needs from this package:
/// - [FirestoreTransport], [FirestoreQuery], [FirestoreOrder] and
///   [FirestoreTransaction] - the transport seam.
/// - [FirestoreDatabaseClient] - the `DatabaseClient` over the seam.
/// - [FirestoreConnectionFactory] - leases clients over one transport.
/// - [FirestoreDialect], [FirestoreTypeMapper] and
///   [FirestoreDialectContributor] - query rendering and registration.
///
/// The real REST transport lives in `jetleaf_data_firebase_driver`.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_firebase/firestore.dart';
///
/// final query = FirestoreQuery('users', filter: {'active': true}, limit: 10);
/// final documents = await transport.queryDocuments(query);
/// ```
library;

export './src/firestore_dialect.dart';
export './src/firestore_dialect_contributor.dart';
export './src/firestore/firestore_connection_factory.dart';
export './src/firestore/firestore_database_client.dart';
export './src/transport/firestore_transport.dart';
