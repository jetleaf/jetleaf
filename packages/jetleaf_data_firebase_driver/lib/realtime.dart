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

/// 🔥 **Jetleaf Realtime Database Transport**
///
/// Focused import for the Realtime Database: REST reads and writes plus
/// WebSocket listeners. Use it instead of the main barrel when an application
/// only talks to Realtime Database.
///
/// It exports [RealtimeRestTransport] for requests and listeners and
/// [RealtimeChannelFactory] for injecting the WebSocket in tests. The stream
/// payloads (`RealtimeEvent`, `RealtimeChildEvent`) come from
/// `jetleaf_data_firebase`.
library;

export './src/realtime/realtime_rest_transport.dart';
