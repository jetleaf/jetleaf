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
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:postgres/postgres.dart';

/// {@template jetleaf_supabase_postgres_exception_translator}
/// [DatabaseExceptionTranslator] for errors raised by the `postgres` package.
///
/// The driver reports server failures as [ServerException] carrying the
/// five-character SQLSTATE code, and client-side failures as [PgException] or
/// ordinary Dart errors. This translator maps the SQLSTATE classes Jetleaf can
/// name to the matching [DataAccessException] subtype and delegates everything
/// else to [DefaultDatabaseExceptionTranslator], so callers always receive a
/// Jetleaf exception.
///
/// ### Code mapping
/// | SQLSTATE | Result |
/// | --- | --- |
/// | `23505` | [DuplicateKeyException] |
/// | `23502`, `23503`, `23514` | [DataAccessException] (integrity) |
/// | `42P01`, `42703`, `42601` | [BadSqlGrammarException] |
/// | `40001`, `40P01` | [PessimisticLockingFailureException] |
/// | `57P01`, `08000`, `08001`, `08006` | [DataAccessResourceFailureException] |
/// | fatal or panic severity | [DataAccessResourceFailureException] |
///
/// ### Contract and invariants
/// - An input that is already a [DataAccessException] is returned unchanged.
/// - The original error is preserved as the cause.
/// - A Jetleaf runtime exception ([RuntimeException]) is never wrapped.
///
/// ### Example
/// ```dart
/// const translator = SupabasePostgresExceptionTranslator();
/// final exception = translator.translate(error, sql: 'INSERT ...');
/// ```
///
/// ### See Also
/// - [DatabaseExceptionTranslator]
/// - [DefaultDatabaseExceptionTranslator]
/// {@endtemplate}
final class SupabasePostgresExceptionTranslator implements DatabaseExceptionTranslator {
  /// {@template jetleaf_supabase_postgres_exception_translator_class}
  /// Reflective [Class] handle for [SupabasePostgresExceptionTranslator].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the translator to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgresExceptionTranslator]
  /// {@endtemplate}
  static final Class<SupabasePostgresExceptionTranslator> CLASS = Class<SupabasePostgresExceptionTranslator>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgres_exception_translator_fallback}
  /// Translator used for errors this class does not recognize.
  ///
  /// It is [DefaultDatabaseExceptionTranslator], whose message heuristics
  /// still cover timeouts, duplicate keys, syntax errors and connection loss.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _fallback;

  /// {@template jetleaf_supabase_postgres_exception_translator_constructor}
  /// Creates the translator.
  ///
  /// ### Parameters
  /// - [fallback]: translator for unrecognized errors. Defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  const SupabasePostgresExceptionTranslator([
    this._fallback = const DefaultDatabaseExceptionTranslator(),
  ]);

  @override
  DataAccessException translate(
    Object error, {
    String? sql,
    List<Object?>? parameters,
  }) {
    if (error is DataAccessException) return error;
    if (error is RuntimeException) {
      return DataAccessException(error.message, error);
    }

    if (error is ServerException) {
      final code = error.code;
      final message = _describe(error, sql);
      switch (code) {
        case '23505':
          return DuplicateKeyException(message, error);
        case '23502':
        case '23503':
        case '23514':
          return DataAccessException(message, error);
        case '42P01':
        case '42703':
        case '42601':
          return BadSqlGrammarException(message, error);
        case '40001':
        case '40P01':
          return PessimisticLockingFailureException(message, error);
        case '57P01':
        case '08000':
        case '08001':
        case '08006':
          return DataAccessResourceFailureException(message, error);
      }
      if (error.severity == Severity.fatal ||
          error.severity == Severity.panic) {
        return DataAccessResourceFailureException(message, error);
      }
    }

    if (error is PgException && (error.severity == Severity.fatal || error.severity == Severity.panic)) {
      return DataAccessResourceFailureException(_describe(error, sql), error);
    }

    return _fallback.translate(error, sql: sql, parameters: parameters);
  }

  /// Builds a diagnostic message that keeps the SQL and the driver text but
  /// never includes bound parameter values, which may contain secrets.
  String _describe(Object error, String? sql) {
    final statement = sql == null ? '' : ' while executing "$sql"';
    return 'Supabase Postgres failed$statement: $error';
  }
}
