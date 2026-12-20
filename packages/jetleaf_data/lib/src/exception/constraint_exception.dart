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

import './data_access_exception.dart';

/// {@template jetleaf_bad_sql_grammar_exception}
/// The statement was rejected for invalid syntax or unknown tables/columns.
///
/// It distinguishes a query the engine could not even parse from one that
/// failed at runtime. It usually points at generated SQL or a schema that is
/// out of date.
///
/// ### Notes
/// No code in `jetleaf_data` currently throws it: driver adapters or
/// application code translate engine errors into it.
///
/// ### Handling
/// Log the statement and parameters, then fix the query, the dialect or the
/// schema. Retrying an unchanged statement will fail the same way.
/// {@endtemplate}
class BadSqlGrammarException extends DataAccessException {
  /// {@template jetleaf_bad_sql_grammar_exception_constructor}
  /// Creates a bad-grammar exception.
  ///
  /// ### Parameters
  /// - [message]: the engine's description, ideally with the offending SQL.
  /// - [cause]: the underlying error.
  /// {@endtemplate}
  BadSqlGrammarException(super.message, [super.cause]);
}

/// {@template jetleaf_duplicate_key_exception}
/// A write violated a primary-key or unique-index constraint.
///
/// It means the row already exists for that key - often because of a race
/// between two inserts, or because an id was assigned manually.
///
/// ### Notes
/// No code in `jetleaf_data` currently throws it: driver adapters or
/// application code translate engine errors into it.
///
/// ### Handling
/// Treat it as a conflict: retry with a fresh id, or return a `409` to the
/// caller. Do not retry blindly with the same key.
/// {@endtemplate}
class DuplicateKeyException extends DataAccessException {
  /// {@template jetleaf_duplicate_key_exception_constructor}
  /// Creates a duplicate-key exception.
  ///
  /// ### Parameters
  /// - [message]: the engine's description, ideally naming the key.
  /// - [cause]: the underlying error.
  /// {@endtemplate}
  DuplicateKeyException(super.message, [super.cause]);
}
