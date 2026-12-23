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
import 'package:sqlite3/sqlite3.dart';

/// {@template jetleaf_sqlite_exception_translator}
/// [DriverExceptionTranslator] that maps raw `sqlite3` failures onto the
/// Jetleaf Data exception hierarchy.
///
/// The `sqlite3` package reports every failure as a [SqliteException] with a
/// numeric result code. Letting that escape would force callers to depend on
/// the driver, so this translator inspects the code and produces the closest
/// Jetleaf exception instead:
///
/// | SQLite result code | Jetleaf exception |
/// | --- | --- |
/// | `SQLITE_CONSTRAINT` (`19`), unique or primary key | [DuplicateKeyException] |
/// | `SQLITE_CONSTRAINT` (`19`), any other | [DataAccessException] |
/// | `SQLITE_ERROR` (`1`), grammar-like message | [BadSqlGrammarException] |
/// | `SQLITE_BUSY` (`5`) / `SQLITE_LOCKED` (`6`) | [PessimisticLockingFailureException] |
/// | `SQLITE_CANTOPEN` (`14`) | [CannotGetDatabaseConnectionException] |
/// | `SQLITE_IOERR` (`10`) / `SQLITE_NOTADB` (`26`) | [DataAccessResourceFailureException] |
/// | anything else | [DataAccessException] |
///
/// The original error is always preserved as the cause of the translated
/// exception, and an input that is already a [DataAccessException] is returned
/// unchanged.
///
/// ### Usage Example
/// ```dart
/// const translator = SqliteExceptionTranslator();
/// try {
///   database.execute('SELECT * FROM missing_table');
/// } on SqliteException catch (error) {
///   final translated = translator.translate(error, sql: 'SELECT * FROM missing_table');
///   print(translated.runtimeType); // BadSqlGrammarException
/// }
/// ```
///
/// ### See Also
/// - [DriverExceptionTranslator]
/// - [DatabaseExceptionTranslator]
/// {@endtemplate}
final class SqliteExceptionTranslator implements DriverExceptionTranslator {
  /// {@template jetleaf_sqlite_exception_translator_class}
  /// Reflective [Class] handle for [SqliteExceptionTranslator].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped to
  /// [PackageNames.DATA]; the container uses it to identify this translator
  /// without mirrors.
  /// {@endtemplate}
  static final Class<SqliteExceptionTranslator> CLASS = Class<SqliteExceptionTranslator>(null, PackageNames.DATA);

  /// {@template jetleaf_sqlite_exception_translator_constructor}
  /// Creates the stateless translator.
  ///
  /// It keeps no state, so a single `const` instance can be shared by every
  /// client in the isolate.
  /// {@endtemplate}
  const SqliteExceptionTranslator();

  @override
  bool supports(Object error) => error is SqliteException;

  @override
  DataAccessException translate(
    Object error, {
    String? sql,
    List<Object?>? parameters,
  }) {
    if (error is DataAccessException) return error;

    if (error is! SqliteException) {
      return DataAccessException(_describe(error, sql), error);
    }

    final message = error.message.toLowerCase();

    switch (error.resultCode) {
      case 19: // SQLITE_CONSTRAINT
        if (_isConstraintKeyViolation(error.extendedResultCode, message)) {
          return DuplicateKeyException(_describe(error, sql), error);
        }
        return DataAccessException(_describe(error, sql), error);
      case 1: // SQLITE_ERROR
        if (_looksLikeGrammarError(message)) {
          return BadSqlGrammarException(_describe(error, sql), error);
        }
        return DataAccessException(_describe(error, sql), error);
      case 5: // SQLITE_BUSY
      case 6: // SQLITE_LOCKED
        return PessimisticLockingFailureException(_describe(error, sql), error);
      case 14: // SQLITE_CANTOPEN
        return CannotGetDatabaseConnectionException(_describe(error, sql), error);
      case 10: // SQLITE_IOERR
      case 26: // SQLITE_NOTADB
        return DataAccessResourceFailureException(_describe(error, sql), error);
      default:
        return DataAccessException(_describe(error, sql), error);
    }
  }

  /// {@template jetleaf_sqlite_exception_translator_is_constraint_key_violation}
  /// Reports whether a `SQLITE_CONSTRAINT` is a key or uniqueness conflict.
  ///
  /// It recognizes the extended codes for primary-key (`1555`) and unique
  /// (`2067`) violations and, as a fallback, the usual message wording.
  ///
  /// ### Parameters
  /// - [extendedResultCode]: the full SQLite extended code.
  /// - [message]: the lower-cased driver message.
  ///
  /// ### Returns
  /// `true` when the error should become a [DuplicateKeyException].
  /// {@endtemplate}
  bool _isConstraintKeyViolation(int extendedResultCode, String message) {
    if (extendedResultCode == 1555 || extendedResultCode == 2067) return true;
    return message.contains('unique') || message.contains('primary key');
  }

  /// {@template jetleaf_sqlite_exception_translator_looks_like_grammar_error}
  /// Reports whether a `SQLITE_ERROR` message indicates invalid SQL.
  ///
  /// SQLite does not distinguish a syntax error from a missing object at the
  /// code level, so the message is inspected for `syntax error`, `near`,
  /// `no such table` and `no such column`.
  ///
  /// ### Parameters
  /// - [message]: the lower-cased driver message.
  ///
  /// ### Returns
  /// `true` when the statement itself is likely at fault.
  /// {@endtemplate}
  bool _looksLikeGrammarError(String message) =>
      message.contains('syntax error') ||
      message.contains('near') ||
      message.contains('no such table') ||
      message.contains('no such column') ||
      message.contains('no such function');

  /// {@template jetleaf_sqlite_exception_translator_describe}
  /// Builds a developer-facing message from [error] and the optional [sql].
  ///
  /// Messages are for diagnosis only and are not a stable API; branch on the
  /// exception type instead of parsing them.
  ///
  /// ### Parameters
  /// - [error]: the original driver error.
  /// - [sql]: the failing statement, when known.
  ///
  /// ### Returns
  /// `SQLite access failed while executing "<sql>": <error>` or
  /// `SQLite access failed: <error>` when [sql] is `null`.
  /// {@endtemplate}
  String _describe(Object error, String? sql) {
    final statement = sql == null ? '' : ' while executing "$sql"';
    return 'SQLite access failed$statement: $error';
  }
}
