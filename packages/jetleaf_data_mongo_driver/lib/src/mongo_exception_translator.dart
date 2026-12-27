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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:meta/meta.dart';
import 'package:mongo_dart/mongo_dart.dart';

/// {@template jetleaf_mongo_driver_exception_translator}
/// Translates `mongo_dart` failures into the Jetleaf Data exception model.
///
/// `mongo_dart` reports server and network problems with `MongoDartError`,
/// which carries a human message and, when the server supplied one, a numeric
/// `mongoCode`. This translator inspects those fields and returns the closest
/// [DataAccessException] subtype:
/// - duplicate-key codes (`11000`, `11001`, `12582`) or their message text map
///   to [DuplicateKeyException];
/// - timeout codes and messages map to [QueryTimeoutException];
/// - connection, socket and network messages map to
///   [DataAccessResourceFailureException];
/// - anything else becomes a plain [DataAccessException].
///
/// Errors that are not `MongoDartError` are delegated to
/// [DefaultDatabaseExceptionTranslator], and an incoming
/// [DataAccessException] is returned unchanged so it is never wrapped twice.
///
/// It is internal to the driver: applications receive the translated
/// exceptions from `MongoDatabaseClient`, they do not construct the
/// translator.
///
/// ### See Also
/// - [DatabaseExceptionTranslator]
/// - [DefaultDatabaseExceptionTranslator]
/// {@endtemplate}
@internal
final class MongoExceptionTranslator implements DriverExceptionTranslator {
  /// {@template jetleaf_mongo_driver_exception_translator_constructor}
  /// Creates the stateless translator.
  ///
  /// It keeps no state, so a single `const` instance can be shared by every
  /// client and connection factory in the isolate.
  /// {@endtemplate}
  const MongoExceptionTranslator();

  @override
  bool supports(Object error) => error is MongoDartError;

  @override
  DataAccessException translate(
    Object error, {
    String? sql,
    List<Object?>? parameters,
  }) {
    if (error is DataAccessException) return error;
    if (error is MongoDartError) return _translateMongo(error, sql);

    return const DefaultDatabaseExceptionTranslator().translate(
      error,
      sql: sql,
      parameters: parameters,
    );
  }

  /// {@template jetleaf_mongo_driver_exception_translator_translate_mongo}
  /// Classifies a `MongoDartError` by its code and message.
  ///
  /// Codes are checked before message text because they are stable, while
  /// messages change between server versions. The original error is always
  /// preserved as the [DataAccessException] cause.
  /// {@endtemplate}
  DataAccessException _translateMongo(MongoDartError error, String? sql) {
    final code = error.mongoCode;
    final message = error.message.toLowerCase();
    final description = 'MongoDB operation failed${sql == null ? '' : ' while executing "$sql"'}: ${error.message}';

    if (code == 11000 ||
        code == 11001 ||
        code == 12582 ||
        message.contains('duplicate key') ||
        message.contains('e11000')) {
      return DuplicateKeyException(description, error);
    }

    if (code == 50 ||
        code == 89 ||
        message.contains('timeout') ||
        message.contains('timed out')) {
      return QueryTimeoutException(description, error);
    }

    if (message.contains('connection') ||
        message.contains('socket') ||
        message.contains('network') ||
        message.contains('broken pipe') ||
        message.contains('connection reset') ||
        message.contains('eof')) {
      return DataAccessResourceFailureException(description, error);
    }

    return DataAccessException(description, error);
  }
}
