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
import 'package:supabase/supabase.dart' show PostgrestException;

/// {@template jetleaf_supabase_postgrest_exception_translator}
/// [DatabaseExceptionTranslator] for errors returned by PostgREST.
///
/// PostgREST reports both HTTP failures and Postgres errors as
/// [PostgrestException] with a `code`. Postgres SQLSTATE codes keep their
/// meaning (`23505` is still a unique violation); PostgREST-specific codes are
/// prefixed with `PGRST`. This translator maps the codes Jetleaf can name and
/// delegates the rest to [DefaultDatabaseExceptionTranslator].
///
/// ### Code mapping
/// | Code | Result |
/// | --- | --- |
/// | `23505` | [DuplicateKeyException] |
/// | `23502`, `23503`, `23514` | [DataAccessException] |
/// | `42P01`, `42703`, `42601` | [BadSqlGrammarException] |
/// | `PGRST116` | [EmptyResultDataAccessException] |
/// | `PGRST301`, `PGRST302` | [DataAccessResourceFailureException] |
///
/// ### Contract and invariants
/// - A [DataAccessException] is returned unchanged.
/// - A Jetleaf [RuntimeException] is wrapped as a [DataAccessException]
///   preserving its message and cause.
/// - The original error is preserved as the cause.
///
/// ### See Also
/// - [DatabaseExceptionTranslator]
/// - [DefaultDatabaseExceptionTranslator]
/// {@endtemplate}
final class SupabasePostgrestExceptionTranslator implements DatabaseExceptionTranslator {
  /// {@template jetleaf_supabase_postgrest_exception_translator_class}
  /// Reflective [Class] handle for [SupabasePostgrestExceptionTranslator].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the translator to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgrestExceptionTranslator]
  /// {@endtemplate}
  static final Class<SupabasePostgrestExceptionTranslator> CLASS = Class<SupabasePostgrestExceptionTranslator>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgrest_exception_translator_fallback}
  /// Translator used for codes this class does not recognize.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _fallback;

  /// {@template jetleaf_supabase_postgrest_exception_translator_constructor}
  /// Creates the translator.
  ///
  /// ### Parameters
  /// - [fallback]: translator for unrecognized errors. Defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  const SupabasePostgrestExceptionTranslator([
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

    if (error is PostgrestException) {
      final message = _describe(error, sql);
      switch (error.code) {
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
        case 'PGRST116':
          return EmptyResultDataAccessException(message);
        case 'PGRST301':
        case 'PGRST302':
          return DataAccessResourceFailureException(message, error);
      }
    }

    return _fallback.translate(error, sql: sql, parameters: parameters);
  }

  /// Builds a message that keeps the PostgREST text and code but never the
  /// request headers, which carry the API key.
  String _describe(PostgrestException error, String? sql) {
    final statement = sql == null ? '' : ' while executing "$sql"';
    final code = error.code == null ? '' : ' [${error.code}]';
    return 'Supabase PostgREST failed$statement$code: ${error.message}';
  }
}
