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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../../exception/constraint_exception.dart';
import '../../exception/concurrency_exception.dart';
import '../../exception/data_access_exception.dart';
import '../../exception/resource_exception.dart';

/// {@template jetleaf_database_exception_translator}
/// Translates driver errors into the Jetleaf Data exception model.
///
/// Driver adapters register a translator that understands their error codes;
/// the default uses conservative message heuristics.
/// {@endtemplate}
abstract interface class DatabaseExceptionTranslator {
  /// {@template jetleaf_database_exception_translator_class}
  /// Reflective [Class] handle for [DatabaseExceptionTranslator].
  ///
  /// It identifies the translator contract to the Jetleaf runtime for type
  /// lookup and registration. It is bound to the [PackageNames.DATA] package
  /// name and carries no behavior of its own.
  ///
  /// ### See Also
  /// - [DatabaseExceptionTranslator]
  /// - [DefaultDatabaseExceptionTranslator]
  /// {@endtemplate}
  static final Class<DatabaseExceptionTranslator> CLASS = Class<DatabaseExceptionTranslator>(null, PackageNames.DATA);

  /// {@template jetleaf_database_exception_translator_translate}
  /// Translates a driver error raised while running a statement into the
  /// Jetleaf Data exception model.
  ///
  /// Driver adapters implement this so the rest of the framework can catch a
  /// single [DataAccessException] hierarchy instead of vendor-specific errors.
  /// The statement and its bound values are passed when known so the
  /// implementation can include them in the message and choose a more precise
  /// subtype.
  ///
  /// ### Parameters
  /// - [error]: the raw driver error or exception.
  /// - [sql]: the statement that failed, when available.
  /// - [parameters]: the bound parameter values, when available.
  ///
  /// ### Returns
  /// A [DataAccessException] describing the failure; never null.
  ///
  /// ### Contract and invariants
  /// - An input that is already a [DataAccessException] should be returned
  ///   unchanged rather than wrapped again.
  /// - The original [error] should be preserved as the cause.
  /// {@endtemplate}
  DataAccessException translate(
    Object error, {
    String? sql,
    List<Object?>? parameters,
  });
}

/// {@template jetleaf_default_database_exception_translator}
/// Default [DatabaseExceptionTranslator].
///
/// It passes [DataAccessException]s through, maps timeouts to
/// [QueryTimeoutException], and recognizes common constraint, grammar, and
/// connection failure messages. Drivers with structured error codes should
/// replace it.
/// {@endtemplate}
final class DefaultDatabaseExceptionTranslator implements DatabaseExceptionTranslator {
  /// {@template jetleaf_default_database_exception_translator_class}
  /// Reflective [Class] handle for [DefaultDatabaseExceptionTranslator].
  ///
  /// It identifies the default translator to the Jetleaf runtime for type
  /// lookup and registration. It is bound to the [PackageNames.DATA] package
  /// name and carries no behavior of its own.
  ///
  /// ### See Also
  /// - [DefaultDatabaseExceptionTranslator]
  /// {@endtemplate}
  static final Class<DefaultDatabaseExceptionTranslator> CLASS = Class<DefaultDatabaseExceptionTranslator>(null, PackageNames.DATA);

  /// {@template jetleaf_default_database_exception_translator_constructor}
  /// Creates the stateless default translator.
  ///
  /// The constructor is `const` because the translator keeps no state: every
  /// call to [translate] derives its result from the arguments alone, so one
  /// instance can be shared across templates and isolates. It is the default
  /// used by [DatabaseTemplate] when no translator is supplied.
  ///
  /// ### See Also
  /// - [translate]
  /// {@endtemplate}
  const DefaultDatabaseExceptionTranslator();

  /// {@template jetleaf_default_database_exception_translator_describe}
  /// Builds a developer-facing message from [error] and the optional [sql].
  ///
  /// The statement, when present, is embedded in quotes so the failing query is
  /// visible in logs, and the original error text is appended. Messages are
  /// for diagnosis only and are not a stable API; callers should branch on the
  /// exception type, not parse this string.
  ///
  /// ### Parameters
  /// - [error]: the original driver error.
  /// - [sql]: the failing statement, or `null` when unknown.
  ///
  /// ### Returns
  /// A message of the form `Data access failed while executing "<sql>": <error>`
  /// or `Data access failed: <error>` when [sql] is null.
  /// {@endtemplate}
  String _describe(Object error, String? sql) {
    final statement = sql == null ? '' : ' while executing "$sql"';
    return 'Data access failed$statement: $error';
  }

  @override
  DataAccessException translate(Object error, {String? sql, List<Object?>? parameters}) {
    if (error is DataAccessException) return error;

    if (error is TimeoutException) {
      return QueryTimeoutException(_describe(error, sql), error);
    }

    final message = error.toString().toLowerCase();

    if (message.contains('unique constraint') || message.contains('duplicate key') || message.contains('duplicate entry')) {
      return DuplicateKeyException(_describe(error, sql), error);
    }

    if (message.contains('syntax error') || message.contains('no such table') || message.contains('no such column') || message.contains('unknown column')) {
      return BadSqlGrammarException(_describe(error, sql), error);
    }

    if (message.contains('database is locked') ||
        message.contains('deadlock') ||
        message.contains('lock wait timeout') ||
        message.contains('could not obtain lock')) {
      return PessimisticLockingFailureException(_describe(error, sql), error);
    }

    if (message.contains('connection') || message.contains('socket') || message.contains('broken pipe') || message.contains('connection reset')) {
      return DataAccessResourceFailureException(_describe(error, sql), error);
    }

    return DataAccessException(_describe(error, sql), error);
  }
}