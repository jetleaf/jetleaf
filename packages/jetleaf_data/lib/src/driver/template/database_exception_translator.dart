// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../../exception/constraint_exception.dart';
import '../../exception/data_access_exception.dart';
import '../../exception/resource_exception.dart';

/// {@template jetleaf_database_exception_translator}
/// Translates driver errors into the Jetleaf Data exception model.
///
/// Driver adapters register a translator that understands their error codes;
/// the default uses conservative message heuristics.
/// {@endtemplate}
abstract interface class DatabaseExceptionTranslator {
  /// Reflective [Class] handle for [DatabaseExceptionTranslator].
  static final Class<DatabaseExceptionTranslator> CLASS = Class<DatabaseExceptionTranslator>(null, PackageNames.DATA);

  /// Translates [error] raised while running [sql].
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
  /// Reflective [Class] handle for [DefaultDatabaseExceptionTranslator].
  static final Class<DefaultDatabaseExceptionTranslator> CLASS = Class<DefaultDatabaseExceptionTranslator>(null, PackageNames.DATA);

  /// {@macro jetleaf_default_database_exception_translator}
  const DefaultDatabaseExceptionTranslator();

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

    if (message.contains('connection') || message.contains('socket') || message.contains('broken pipe') || message.contains('connection reset')) {
      return DataAccessResourceFailureException(_describe(error, sql), error);
    }

    return DataAccessException(_describe(error, sql), error);
  }
}
