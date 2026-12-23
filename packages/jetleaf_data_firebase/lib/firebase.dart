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

/// 🔥 **Jetleaf Firebase Adapter**
///
/// The transport-agnostic Firebase layer for Jetleaf Data:
/// - [FirestoreTransport] and [FirestoreTransaction] - the seam a Firestore
///   driver implements.
/// - [FirestoreDatabaseClient] and [FirestoreConnectionFactory] - the
///   `DatabaseClient` and `ConnectionFactory` over that seam.
/// - [RealtimeTransport] - the seam a Realtime Database driver implements.
/// - [RealtimeDatabaseClient] and [RealtimeConnectionFactory] - path-based
///   reads, writes and streams over that seam.
/// - [FirestoreDialect] and [FirestoreDialectContributor] - Firestore query
///   rendering and dialect registration.
/// - [FirebaseConfig] and [FirebaseAutoConfiguration] - connection settings
///   and auto-configuration.
///
/// This package contains no network code. `jetleaf_data_firebase_driver`
/// supplies the REST transports; application code and tests can supply
/// in-memory ones.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_firebase/firebase.dart';
///
/// final client = FirestoreDatabaseClient(transport);
/// await client.insertDocument('users', {'name': 'Ada'});
/// ```
library;

export './firestore.dart';
export './realtime.dart';
export './src/firebase_auto_configuration.dart';
export './src/firebase_config.dart';
