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

/// 🔥 **Jetleaf Firebase Transport Driver**
///
/// The transport half of Jetleaf's Firebase support: it speaks to Firestore
/// and the Realtime Database and converts their wire formats to and from plain
/// Dart field maps. Adapter logic - entities, repositories and dialects - lives
/// in `jetleaf_data_firebase`; this package only implements the transports it
/// declares.
///
/// It exports:
/// - **Credentials**: [FirebaseCredentials] and [FirebaseAccessTokenSupplier]
///   for service-account loading and OAuth tokens.
/// - **Configuration**: [FirebaseDriverConfig] for environment loading and
///   [FirebaseDriverEndpoints] for derived Firestore and Realtime endpoints.
/// - **Firestore**: [FirestoreFieldCodec] for value conversion and
///   [FirestoreRestTransport], the Admin SDK-backed transport.
/// - **Realtime**: [RealtimeRestTransport] and [RealtimeChannelFactory].
/// - **Errors**: [FirebaseExceptionTranslator].
/// - **Auto-configuration**: [FirebaseDriverAutoConfiguration].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_firebase/firebase.dart';
/// import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';
///
/// final config = FirebaseDriverConfig.from(environment);
/// final transport = FirestoreRestTransport(config: config);
/// final users = await transport.queryDocuments(FirestoreQuery('users', limit: 10));
/// ```
library;

export './src/firebase_driver_auto_configuration.dart';
export './src/firebase_driver_config.dart';
export './src/firebase_exception_translator.dart';

export 'src/firebase_credentials.dart';

export './src/firestore/firestore_field_codec.dart';
export './src/firestore/firestore_rest_transport.dart';

export './src/realtime/realtime_rest_transport.dart';
