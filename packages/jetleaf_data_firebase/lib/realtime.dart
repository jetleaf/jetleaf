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

/// 📡 **Jetleaf Realtime Database Adapter**
///
/// Everything a Realtime Database application needs from this package:
/// - [RealtimeTransport], [RealtimeEvent], [RealtimeChildEvent] and
///   [RealtimeChildEventType] - the transport seam and its stream payloads.
/// - [RealtimeDatabaseClient] - path-based get/set/update/push/remove and
///   `onValue`/`onChild` streams, plus a document view of the tree.
/// - [RealtimeConnectionFactory] - leases clients over one transport.
///
/// The real REST and streaming transport lives in
/// `jetleaf_data_firebase_driver`.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_firebase/realtime.dart';
///
/// final client = RealtimeDatabaseClient(transport);
/// await client.set('presence/ada', {'online': true});
/// ```
library;

export './src/realtime/realtime_connection_factory.dart';
export './src/realtime/realtime_database_client.dart';
export './src/transport/realtime_transport.dart';
