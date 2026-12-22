import 'package:jetleaf_core/lang.dart';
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

/// {@template jetleaf_data_migration_sql_sql_statement_splitter}
/// Splits a SQL script into executable statements.
///
/// The splitter scans the script one character at a time, tracking whether it
/// is in normal code, a string literal, a quoted identifier, a comment, or a
/// dollar-quoted body (see [_State]). A semicolon terminates a statement only
/// in normal code, so semicolons inside those regions are preserved.
///
/// Statements are trimmed and empty fragments are dropped. The terminating
/// semicolon is not part of the returned text; comments before a statement are
/// kept as written and stay attached to it.
///
/// It is stateless, so one `const` instance can be shared. The file migration
/// source uses it to turn migration scripts into statements, and an
/// engine-provided SQL init runner uses it for `schema.sql` and `data.sql`.
/// See [FileMigrationSource] for the in-package caller.
///
/// ### Example
/// ```dart
/// const splitter = SqlStatementSplitter();
/// splitter.split("INSERT INTO t VALUES ('a;b'); SELECT 1;");
/// // ["INSERT INTO t VALUES ('a;b')", "SELECT 1"]
/// ```
///
/// ### See Also
/// - [FileMigrationSource]
/// {@endtemplate}
final class SqlStatementSplitter {
  /// {@template jetleaf_data_migration_sql_sql_statement_splitter_class_handle}
  /// Reflective [Class] handle for [SqlStatementSplitter].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry, so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// It holds no instance state; it is a `static final` constant for this
  /// type.
  /// {@endtemplate}
  static final Class<SqlStatementSplitter> CLASS = Class<SqlStatementSplitter>(null, PackageNames.DATA);
  /// {@macro jetleaf_data_migration_sql_sql_statement_splitter}
  const SqlStatementSplitter();

  /// {@template jetleaf_data_migration_sql_sql_statement_splitter_split}
  /// Splits [script] into statements.
  ///
  /// ### Parameters
  /// - [script]: the full script text.
  ///
  /// ### Returns
  /// The non-empty, trimmed statements in source order. The terminating
  /// semicolon and surrounding whitespace are removed; a final fragment
  /// without a semicolon is still returned. Consecutive semicolons produce no
  /// empty statements.
  ///
  /// ### Behavior
  /// - `--` starts a line comment that ends at the newline.
  /// - `/* ... */` is a block comment; its closing `*/` returns to normal code.
  ///   Nested block comments are not supported: the first `*/` ends it.
  /// - `'...'` is a string literal; `\'` escapes a quote and `''` is an escaped
  ///   quote.
  /// - `"..."` and `` `...` `` are quoted identifiers; a doubled delimiter is an
  ///   escaped delimiter.
  /// - `$tag$ ... $tag$` is a dollar-quoted body; `$$ ... $$` uses an empty tag.
  ///   A tag is `$`, letters, digits or underscores, then `$`, so a lone `$`
  ///   (an operator, or a positional parameter like `$1` with no closing `$`)
  ///   stays ordinary text.
  /// - Comments are copied into the statement text, and a `;` inside any of
  ///   these regions does not split.
  ///
  /// An unterminated literal, comment or dollar quote simply runs to the end
  /// of the script, and the accumulated text is flushed as the last statement.
  ///
  /// ### Example
  /// ```dart
  /// const splitter = SqlStatementSplitter();
  /// splitter.split('-- seed\nINSERT INTO t VALUES (1);');
  /// // ['-- seed\nINSERT INTO t VALUES (1)']
  /// ```
  /// {@endtemplate}
  List<String> split(String script) {
    final statements = <String>[];
    final buffer = StringBuffer();

    var index = 0;
    String? dollarTag;
    _State state = _State.normal;

    void flush() {
      final statement = buffer.toString().trim();
      if (statement.isNotEmpty) {
        statements.add(statement);
      }
      buffer.clear();
    }

    while (index < script.length) {
      final char = script[index];
      final next = index + 1 < script.length ? script[index + 1] : '';

      switch (state) {
        case _State.normal:
          if (char == '-' && next == '-') {
            state = _State.lineComment;
            buffer.write(char);
            index++;
            buffer.write(next);
          } else if (char == '/' && next == '*') {
            state = _State.blockComment;
            buffer.write(char);
            index++;
            buffer.write(next);
          } else if (char == "'") {
            state = _State.singleQuote;
            buffer.write(char);
          } else if (char == '"') {
            state = _State.doubleQuote;
            buffer.write(char);
          } else if (char == '`') {
            state = _State.backtick;
            buffer.write(char);
          } else if (char == r'$') {
            final tag = _readDollarTag(script, index);
            if (tag != null) {
              dollarTag = tag;
              state = _State.dollarQuote;
              buffer.write(tag);
              index += tag.length - 1;
            } else {
              buffer.write(char);
            }
          } else if (char == ';') {
            flush();
          } else {
            buffer.write(char);
          }

        case _State.singleQuote:
          buffer.write(char);
          if (char == r'\' && next.isNotEmpty) {
            index++;
            buffer.write(next);
          } else if (char == "'") {
            if (next == "'") {
              index++;
              buffer.write(next);
            } else {
              state = _State.normal;
            }
          }

        case _State.doubleQuote:
          buffer.write(char);
          if (char == '"') {
            if (next == '"') {
              index++;
              buffer.write(next);
            } else {
              state = _State.normal;
            }
          }

        case _State.backtick:
          buffer.write(char);
          if (char == '`') {
            if (next == '`') {
              index++;
              buffer.write(next);
            } else {
              state = _State.normal;
            }
          }

        case _State.lineComment:
          buffer.write(char);
          if (char == '\n') {
            state = _State.normal;
          }

        case _State.blockComment:
          buffer.write(char);
          if (char == '*' && next == '/') {
            index++;
            buffer.write(next);
            state = _State.normal;
          }

        case _State.dollarQuote:
          if (dollarTag != null && script.startsWith(dollarTag, index)) {
            buffer.write(dollarTag);
            index += dollarTag.length - 1;
            dollarTag = null;
            state = _State.normal;
          } else {
            buffer.write(char);
          }
      }

      index++;
    }

    flush();
    return statements;
  }

  /// {@template jetleaf_data_migration_sql_sql_statement_splitter_read_dollar_tag}
  /// Reads the dollar-quote tag starting at [index] in [script].
  ///
  /// A tag is `$`, an optional identifier of letters, digits and underscores,
  /// and another `$`, such as `$$` or `$body$`. It is matched only at [index];
  /// text later in the script is not considered.
  ///
  /// ### Parameters
  /// - [script]: the text being scanned.
  /// - [index]: the position of the first `$`.
  ///
  /// ### Returns
  /// The full tag including both `$` delimiters, or `null` when [index] does
  /// not start a valid tag (for example a lone `$` used as an operator or a
  /// positional parameter).
  /// {@endtemplate}
  String? _readDollarTag(String script, int index) {
    final match = RegExp(r'^\$[A-Za-z0-9_]*\$').firstMatch(script.substring(index));
    return match?.group(0);
  }
}

/// {@template jetleaf_data_migration_sql_sql_statement_splitter_state}
/// Scanner states used while splitting a script.
///
/// Each value names the region the scanner is currently inside, and transitions
/// back to [normal] happen on the matching closing delimiter:
/// - [normal]: ordinary SQL code, where delimiters start regions and `;` ends a
///   statement.
/// - [singleQuote]: a single-quoted string literal.
/// - [doubleQuote]: a double-quoted identifier.
/// - [backtick]: a backtick-quoted identifier.
/// - [lineComment]: a `--` line comment.
/// - [blockComment]: a `/* ... */` block comment.
/// - [dollarQuote]: a `$tag$ ... $tag$` dollar-quoted body.
///
/// It is private to the splitter and exists only to make the scanner loop in
/// [SqlStatementSplitter.split] readable.
/// {@endtemplate}
enum _State { normal, singleQuote, doubleQuote, backtick, lineComment, blockComment, dollarQuote }