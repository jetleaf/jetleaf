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

/// {@template jetleaf_sql_statement_splitter}
/// Splits a SQL script into executable statements.
///
/// The splitter is quote- and comment-aware: semicolons inside string
/// literals, quoted identifiers, line/block comments, and PostgreSQL
/// dollar-quoted bodies (`$$ ... $$`, `$tag$ ... $tag$`) do not terminate a
/// statement.
/// {@endtemplate}
final class SqlStatementSplitter {
  /// Reflective [Class] handle for [SqlStatementSplitter].
  static final Class<SqlStatementSplitter> CLASS = Class<SqlStatementSplitter>(null, PackageNames.DATA);
  /// {@macro jetleaf_sql_statement_splitter}
  const SqlStatementSplitter();

  /// Splits [script] into statements, dropping empty trailing fragments.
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

  String? _readDollarTag(String script, int index) {
    final match = RegExp(r'^\$[A-Za-z0-9_]*\$').firstMatch(script.substring(index));
    return match?.group(0);
  }
}

enum _State { normal, singleQuote, doubleQuote, backtick, lineComment, blockComment, dollarQuote }
