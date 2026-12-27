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

/// {@template jetleaf_routing_decision}
/// Where a statement should run: on a read replica or on the primary.
///
/// ### Values
/// - [read]: safe to send to a read-only replica.
/// - [write]: must go to the primary (mutations, DDL, or anything unknown).
///
/// ### See Also
/// - [StatementClassifier]
/// {@endtemplate}
enum RoutingDecision {
  /// {@template jetleaf_routing_decision_read}
  /// Route to a read replica.
  ///
  /// Reported when the leading keyword is a statement known to be read-only,
  /// so running it on a replica cannot change data.
  /// {@endtemplate}
  read,

  /// {@template jetleaf_routing_decision_write}
  /// Route to the primary/write client.
  ///
  /// The safe default: mutations, DDL and any statement the classifier cannot
  /// prove read-only are routed here.
  /// {@endtemplate}
  write;

  /// {@template jetleaf_routing_decision_is_read}
  /// Returns `true` when this decision is [read].
  ///
  /// ### Returns
  /// `true` for [read], `false` for [write].
  ///
  /// ### See Also
  /// - [isWrite]
  /// {@endtemplate}
  bool isRead() => this == read;

  /// {@template jetleaf_routing_decision_is_write}
  /// Returns `true` when this decision is [write].
  ///
  /// ### Returns
  /// `true` for [write], `false` for [read]. It is the exact negation of
  /// [isRead].
  /// {@endtemplate}
  bool isWrite() => this == write;
}

/// {@template jetleaf_statement_classifier}
/// Decides whether a SQL statement is a read or a write.
///
/// The classifier is the safety boundary of read/write splitting: a mutation
/// misclassified as a read would run on a replica and fail (or worse, succeed
/// against stale data). Implementations should therefore default to
/// [RoutingDecision.write] when they cannot prove a statement is read-only.
///
/// ### Contract and invariants
/// - [classify] is pure and performs no I/O.
/// - Unknown or ambiguous statements classify as [RoutingDecision.write].
///
/// ### See Also
/// - [DefaultStatementClassifier]
/// - [RoutingDecision]
/// {@endtemplate}
abstract interface class StatementClassifier {
  /// {@template jetleaf_statement_classifier_class}
  /// Reflective [Class] handle for [StatementClassifier].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the contract to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<StatementClassifier> CLASS = Class<StatementClassifier>(null, PackageNames.DATA);

  /// {@template jetleaf_statement_classifier_classify}
  /// Classifies [sql].
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  ///
  /// ### Returns
  /// [RoutingDecision.read] for statements known to be read-only,
  /// [RoutingDecision.write] otherwise.
  /// {@endtemplate}
  RoutingDecision classify(String sql);
}

/// {@template jetleaf_default_statement_classifier}
/// Keyword-based [StatementClassifier].
///
/// It skips leading whitespace and comments, reads the first keyword and
/// compares it case-insensitively:
/// - **read**: `SELECT`, `SHOW`, `EXPLAIN`, `DESCRIBE`, `DESC`, `PRAGMA`,
///   `VALUES`.
/// - **write**: `INSERT`, `UPDATE`, `DELETE`, `MERGE`, `REPLACE`, `CREATE`,
///   `ALTER`, `DROP`, `TRUNCATE`, `GRANT`, `REVOKE`, `CALL`, `SET`, `BEGIN`,
///   `COMMIT`, `ROLLBACK`.
/// - everything else: **write**. A `WITH` statement is read only when its text
///   contains no data-modifying keyword.
///
/// ### Limitations
/// This is a lexical heuristic, not a parser: a `SELECT` containing a
/// data-modifying function, `SELECT ... FOR UPDATE`, or a `WITH` that wraps a
/// write is not detected. Treat it as a fast default and supply a stricter
/// classifier when that matters.
///
/// ### See Also
/// - [StatementClassifier]
/// {@endtemplate}
final class DefaultStatementClassifier implements StatementClassifier {
  /// {@template jetleaf_default_statement_classifier_class}
  /// Reflective [Class] handle for [DefaultStatementClassifier].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the implementation to the container
  /// and reflection utilities.
  /// {@endtemplate}
  static final Class<DefaultStatementClassifier> CLASS = Class<DefaultStatementClassifier>(null, PackageNames.DATA);

  /// {@template jetleaf_default_statement_classifier_read_keywords}
  /// Upper-case keywords classified as reads.
  ///
  /// [classify] looks up the first keyword of a statement in this set: a hit
  /// yields [RoutingDecision.read] and a miss [RoutingDecision.write]. Keeping
  /// the set conservative is intentional, since a wrong "read" would send a
  /// mutation to a replica.
  /// {@endtemplate}
  static const Set<String> _readKeywords = <String>{
    'SELECT',
    'SHOW',
    'EXPLAIN',
    'DESCRIBE',
    'DESC',
    'PRAGMA',
    'VALUES',
  };

  /// {@template jetleaf_default_statement_classifier_constructor}
  /// Creates the classifier.
  ///
  /// The classifier is stateless, so the constructor is `const` and instances
  /// can be shared. It relies only on the static [_readKeywords] set.
  ///
  /// ### Example
  /// ```dart
  /// const classifier = DefaultStatementClassifier();
  /// classifier.classify('SELECT 1'); // RoutingDecision.read
  /// ```
  /// {@endtemplate}
  const DefaultStatementClassifier();

  @override
  RoutingDecision classify(String sql) {
    final keyword = _firstKeyword(sql);
    if (keyword == null) {
      return RoutingDecision.write;
    }

    // A CTE is read-only when its body contains no data-modifying keyword.
    // Anything ambiguous stays on the primary.
    if (keyword == 'WITH') {
      final lower = sql.toLowerCase();
      final modifies = RegExp(r'\b(insert|update|delete|merge|create|alter|drop|truncate)\b')
          .hasMatch(lower);
      return modifies ? RoutingDecision.write : RoutingDecision.read;
    }

    return _readKeywords.contains(keyword) ? RoutingDecision.read : RoutingDecision.write;
  }

  /// {@template jetleaf_default_statement_classifier_first_keyword}
  /// Returns the first SQL keyword in upper case, skipping whitespace,
  /// leading `(` delimiters, `--` line comments and `/* ... */` block comments.
  ///
  /// ### Parameters
  /// - [sql]: the statement text, possibly with leading comments.
  ///
  /// ### Returns
  /// The upper-cased leading word (letters and underscores), or `null` when
  /// the text contains no keyword, for example because it is only comments or
  /// whitespace.
  ///
  /// ### Behavior
  /// Unterminated block comments consume the rest of the text. The scan is
  /// purely lexical and does not parse the statement.
  /// {@endtemplate}
  String? _firstKeyword(String sql) {
    var index = 0;
    final length = sql.length;

    while (index < length) {
      final char = sql[index];

      if (char.trim().isEmpty) {
        index++;
        continue;
      }

      // A statement may be wrapped in parentheses, e.g. `(SELECT ...) UNION ...`.
      // Skip the opening delimiter so the first real keyword is still found.
      if (char == '(') {
        index++;
        continue;
      }

      if (char == '-' && index + 1 < length && sql[index + 1] == '-') {
        final newline = sql.indexOf('\n', index + 2);
        index = newline == -1 ? length : newline + 1;
        continue;
      }

      if (char == '/' && index + 1 < length && sql[index + 1] == '*') {
        final end = sql.indexOf('*/', index + 2);
        index = end == -1 ? length : end + 2;
        continue;
      }

      final match = RegExp(r'[A-Za-z_]+').matchAsPrefix(sql, index);
      return match?.group(0)?.toUpperCase();
    }

    return null;
  }
}