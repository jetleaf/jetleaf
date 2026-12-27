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

/// 🔥 **Jetleaf Firestore Transport**
///
/// Focused import for Firestore: the field codec, the query value objects and
/// the Admin SDK-backed transport. Use it instead of the main barrel when an
/// application only talks to Firestore, so Realtime Database types are not in
/// scope.
///
/// It exports [FirestoreFieldCodec] for value conversion and
/// [FirestoreRestTransport] for execution. Query descriptors
/// (`FirestoreQuery`, `FirestoreOrder`) and the transaction contract come from
/// `jetleaf_data_firebase`.
library;

export './src/firestore/firestore_field_codec.dart';
export './src/firestore/firestore_rest_transport.dart';
