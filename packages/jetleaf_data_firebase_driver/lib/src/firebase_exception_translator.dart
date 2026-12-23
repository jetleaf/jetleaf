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

import 'package:firebase_admin_sdk/firebase_admin_sdk.dart'
    show FirebaseAdminException;
import 'package:google_cloud_firestore/google_cloud_firestore.dart'
    show FirestoreClientErrorCode, FirestoreException;
import 'package:googleapis/firestore/v1.dart' show DetailedApiRequestError;
import 'package:http/http.dart' as http;
import 'package:jetleaf_data/jetleaf_data.dart';

import './firebase_http_error.dart';

/// {@template firebase_exception_translator}
/// Maps Firebase failures onto the Jetleaf Data exception hierarchy.
///
/// Failures arrive in three shapes: a [DetailedApiRequestError] from the
/// generated Firestore client, a [http.ClientException] when a REST request
/// never reached the service, or a `FirestoreException` /
/// `FirebaseAdminException` from the Firebase Admin SDK used by the Firestore
/// transport. Leaking them to application code would expose transport details,
/// so this translator converts them into [DataAccessException] subtypes that
/// repository and transaction code already handles:
///
/// | Failure | Jetleaf exception |
/// | --- | --- |
/// | HTTP 404, Firestore `notFound` | [EntityNotFoundException] |
/// | HTTP 409, Firestore `alreadyExists` | [DuplicateKeyException] |
/// | HTTP 412, Firestore `failedPrecondition` | [OptimisticLockException] |
/// | HTTP 429, Firestore `resourceExhausted` | [QueryTimeoutException] |
/// | HTTP 503, Firestore `unavailable` | [DataAccessResourceFailureException] |
/// | other 4xx/5xx, other Firestore codes | [DataAccessException] |
///
/// Admin SDK errors are classified by their `service/code` string: network
/// failures and timeouts map to the resource-failure and timeout exceptions,
/// and the rest keep a generic [DataAccessException] with the cause.
///
/// Errors that are not Firebase failures are delegated to
/// [DefaultDatabaseExceptionTranslator], so timeouts and connection errors
/// keep their usual classification.
///
/// ### Contract and invariants
/// - A [DataAccessException] passed in is returned unchanged.
/// - The original error is always kept as the cause; the message only adds
///   the HTTP status and the Firebase message.
///
/// ### Example
/// ```dart
/// const translator = FirebaseExceptionTranslator();
/// try {
///   await transport.getDocument('users', 'missing');
/// } on EntityNotFoundException catch (error) {
///   print(error.message);
/// }
/// ```
///
/// ### See Also
/// - [DatabaseExceptionTranslator]
/// - [DefaultDatabaseExceptionTranslator]
/// {@endtemplate}
final class FirebaseExceptionTranslator implements DatabaseExceptionTranslator {
  /// {@template firebase_exception_translator_fallback}
  /// Translator used for errors that are not HTTP failures.
  ///
  /// It is the framework default so classification stays consistent with
  /// other drivers.
  /// {@endtemplate}
  final DatabaseExceptionTranslator fallback;

  /// {@template firebase_exception_translator_constructor}
  /// Creates a translator.
  ///
  /// ### Parameters
  /// - [fallback]: translator for non-HTTP errors; defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  const FirebaseExceptionTranslator({
    this.fallback = const DefaultDatabaseExceptionTranslator(),
  });

  @override
  DataAccessException translate(
    Object error, {
    String? sql,
    List<Object?>? parameters,
  }) {
    if (error is DataAccessException) return error;

    final operation = sql == null ? '' : ' while $sql';
    if (error is DetailedApiRequestError) {
      return _translateStatus(
        error.status,
        'Firebase request failed$operation: ${error.message}',
        error,
      );
    }
    if (error is FirebaseHttpError) {
      return _translateStatus(
        error.status,
        'Firebase request failed$operation: ${error.message}',
        error,
      );
    }
    if (error is http.ClientException) {
      return DataAccessResourceFailureException(
        'The Firebase endpoint could not be reached$operation: '
        '${error.message}',
        error,
      );
    }
    if (error is FirestoreException) {
      return _translateStatus(
        _statusOf(error.errorCode),
        'Firestore request failed$operation: ${error.message}',
        error,
      );
    }
    if (error is FirebaseAdminException) {
      return _translateAdmin(error, operation);
    }
    return fallback.translate(error, sql: sql, parameters: parameters);
  }

  /// Maps a Firestore client error code to the HTTP status with the same
  /// meaning, so [_translateStatus] stays the single classification table.
  ///
  /// Firestore reports gRPC status codes, not HTTP ones; only the codes with a
  /// precise Jetleaf counterpart are mapped, the rest become a generic
  /// [DataAccessException].
  int? _statusOf(FirestoreClientErrorCode code) => switch (code) {
    FirestoreClientErrorCode.notFound => 404,
    FirestoreClientErrorCode.alreadyExists => 409,
    FirestoreClientErrorCode.failedPrecondition => 412,
    FirestoreClientErrorCode.resourceExhausted => 429,
    FirestoreClientErrorCode.unavailable => 503,
    _ => null,
  };

  /// Classifies a Firebase Admin SDK failure by its `service/code` string.
  ///
  /// The SDK uses `app/network-error`, `app/network-timeout` and similar codes
  /// for infrastructure failures, and service-specific codes for the rest
  /// (`app/duplicate-app`, `app/invalid-credential`, ...). Only the
  /// infrastructure ones have a precise counterpart here; everything else is
  /// a generic [DataAccessException] that keeps the cause.
  DataAccessException _translateAdmin(
    FirebaseAdminException error,
    String operation,
  ) {
    final code = error.code;
    final message =
        'Firebase Admin request failed$operation: ${error.message} ($code)';
    if (code.contains('network-timeout') || code.contains('deadline')) {
      return QueryTimeoutException(message, error);
    }
    if (code.contains('network')) {
      return DataAccessResourceFailureException(message, error);
    }
    if (code.contains('already-exists') || code.contains('duplicate')) {
      return DuplicateKeyException(message, error);
    }
    if (code.contains('failed-precondition')) {
      return OptimisticLockException(message, error);
    }
    if (code.contains('not-found') || code.contains('no-app')) {
      return EntityNotFoundException(message, cause: error);
    }
    return DataAccessException(message, error);
  }

  /// Maps an HTTP status to the closest Jetleaf Data exception.
  ///
  /// `404`, `409`, `412`, `429` and `503` have precise meanings in the Firebase
  /// APIs (missing document, already exists, failed precondition, quota
  /// exhausted, backend unavailable); every other status keeps the generic
  /// [DataAccessException] so the cause is still inspectable.
  DataAccessException _translateStatus(
    int? status,
    String message,
    Object cause,
  ) => switch (status) {
    404 => EntityNotFoundException(message, cause: cause),
    409 => DuplicateKeyException(message, cause),
    412 => OptimisticLockException(message, cause),
    429 => QueryTimeoutException(message, cause),
    503 => DataAccessResourceFailureException(message, cause),
    _ => DataAccessException(message, cause),
  };
}
