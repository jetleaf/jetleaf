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

/// {@template firebase_http_error}
/// A non-success HTTP response from a Firebase REST endpoint.
///
/// The Firestore generated client raises its own `DetailedApiRequestError`,
/// but the Realtime Database is called through plain `http` requests, so its
/// failures arrive as a status code and a body. This small value object
/// carries them to the shared translator, which maps statuses to
/// `DataAccessException` subtypes in one place.
///
/// It is not an exception and is never handed to application code directly; it
/// exists so both transports produce the same classification.
///
/// ### Contract and invariants
/// - [status] is the HTTP status code.
/// - [message] is the server-provided error text, or the reason phrase when the
///   body is empty.
/// - [uri] identifies the failing request and is used in diagnostics.
/// {@endtemplate}
final class FirebaseHttpError with EqualsAndHashCode {
  /// {@template firebase_http_error_status}
  /// The HTTP status code of the failed response, for example `404`.
  /// {@endtemplate}
  final int status;

  /// {@template firebase_http_error_message}
  /// The error text returned by Firebase.
  /// {@endtemplate}
  final String message;

  /// {@template firebase_http_error_uri}
  /// The URI of the request that failed, with query parameters included.
  /// {@endtemplate}
  final Uri uri;

  /// {@template firebase_http_error_constructor}
  /// Creates an HTTP error description.
  ///
  /// ### Parameters
  /// - [status]: the response status code.
  /// - [message]: the server error text.
  /// - [uri]: the request URI.
  /// {@endtemplate}
  const FirebaseHttpError(this.status, this.message, this.uri);

  @override
  List<Object?> equalizedProperties() => [status, message, uri];

  @override
  String toString() => 'HTTP $status from $uri: $message';
}
