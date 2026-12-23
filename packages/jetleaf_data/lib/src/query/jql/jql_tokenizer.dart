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

import '../../exception/mapping_exception.dart';

/// {@template jetleaf_jql_token_type}
/// The lexical category of a [JqlToken].
///
/// JQL has no reserved-word token kind: keywords such as `SELECT` or `WHERE`
/// are [identifier]s and the parser compares their text case-insensitively.
/// That keeps entity and property names, which share the same lexical shape,
/// on one path.
///
/// ### See Also
/// - [JqlToken]
/// {@endtemplate}
enum JqlTokenType {
  /// {@template jetleaf_jql_token_type_identifier}
  /// A word: keyword, entity name, alias or property segment.
  /// {@endtemplate}
  identifier,

  /// {@template jetleaf_jql_token_type_number}
  /// A numeric literal, integer or decimal.
  /// {@endtemplate}
  number,

  /// {@template jetleaf_jql_token_type_string}
  /// A quoted string literal.
  /// {@endtemplate}
  string,

  /// {@template jetleaf_jql_token_type_parameter}
  /// A named parameter (`:name`).
  /// {@endtemplate}
  parameter,

  /// {@template jetleaf_jql_token_type_symbol}
  /// Punctuation or an operator (`=`, `<>`, `>=`, `(`, `,`, `*`, `.`, ...).
  /// {@endtemplate}
  symbol,

  /// {@template jetleaf_jql_token_type_eof}
  /// The end of the input.
  /// {@endtemplate}
  eof,
}

/// {@template jetleaf_jql_token}
/// One lexeme of a JQL statement.
///
/// A token records its [type], its source [lexeme] and, for literals and
/// parameters, a decoded [literal] value. [offset] is the 0-based source index
/// where it started, used by diagnostics.
///
/// ### See Also
/// - [JqlTokenizer]
/// - [JqlTokenType]
/// {@endtemplate}
final class JqlToken with EqualsAndHashCode {
  /// {@template jetleaf_jql_token_type}
  /// The lexical category.
  /// {@endtemplate}
  final JqlTokenType type;

  /// {@template jetleaf_jql_token_lexeme}
  /// The exact source text of the token.
  /// {@endtemplate}
  final String lexeme;

  /// {@template jetleaf_jql_token_literal}
  /// The decoded value for a literal or the parameter name, otherwise `null`.
  ///
  /// A [JqlTokenType.string] token holds the unquoted text, a
  /// [JqlTokenType.number] token the parsed number, and a
  /// [JqlTokenType.parameter] token the name without `:`.
  /// {@endtemplate}
  final Object? literal;

  /// {@template jetleaf_jql_token_offset}
  /// The 0-based source index where the token starts.
  /// {@endtemplate}
  final int offset;

  /// {@template jetleaf_jql_token_constructor}
  /// Creates a token.
  ///
  /// ### Parameters
  /// - [type]: the lexical category.
  /// - [lexeme]: the source text.
  /// - [literal]: the decoded value, if any.
  /// - [offset]: the source index.
  /// {@endtemplate}
  const JqlToken({
    required this.type,
    required this.lexeme,
    this.literal,
    required this.offset,
  });

  /// {@template jetleaf_jql_token_is_keyword}
  /// Returns `true` when this is an identifier whose text equals [keyword],
  /// ignoring case.
  ///
  /// ### Parameters
  /// - [keyword]: the word to compare against, such as `WHERE`.
  ///
  /// ### Returns
  /// `true` for a matching identifier token.
  /// {@endtemplate}
  bool isKeyword(String keyword) =>
      type == JqlTokenType.identifier &&
      lexeme.toUpperCase() == keyword.toUpperCase();

  /// {@template jetleaf_jql_token_is_symbol}
  /// Returns `true` when this is a symbol token with text [symbol].
  ///
  /// ### Parameters
  /// - [symbol]: the punctuation or operator, such as `=`.
  ///
  /// ### Returns
  /// `true` for a matching symbol token.
  /// {@endtemplate}
  bool isSymbol(String symbol) =>
      type == JqlTokenType.symbol && lexeme == symbol;

  @override
  String toString() => '$type($lexeme)';

  @override
  List<Object?> equalizedProperties() => [type, lexeme, literal, offset];
}

/// {@template jetleaf_jql_tokenizer}
/// Splits a JQL statement into [JqlToken]s.
///
/// The tokenizer is a single left-to-right scan. It recognizes identifiers
/// (letters, digits, `_` and `$`, not starting with a digit), numeric
/// literals, single- or double-quoted strings with doubled-quote escapes,
/// named parameters (`:name`) and the operator/punctuation symbols JQL uses.
///
/// ### Contract and invariants
/// - The returned list always ends with a [JqlTokenType.eof] token.
/// - Whitespace is skipped; there are no comments.
/// - Any character outside the grammar is rejected, not passed through.
///
/// ### See Also
/// - [JqlParser]
/// {@endtemplate}
final class JqlTokenizer {
  /// {@template jetleaf_jql_tokenizer_tokenize}
  /// Tokenizes [source].
  ///
  /// ### Parameters
  /// - [source]: the JQL statement text.
  ///
  /// ### Returns
  /// The tokens in source order, terminated by an EOF token.
  ///
  /// ### Throws
  /// [QueryDerivationException] for an unterminated string or an unexpected
  /// character.
  /// {@endtemplate}
  static List<JqlToken> tokenize(String source) {
    final tokens = <JqlToken>[];
    var index = 0;

    while (index < source.length) {
      final char = source[index];

      if (char.trim().isEmpty) {
        index++;
        continue;
      }

      final start = index;

      if (_isIdentifierStart(char)) {
        index++;
        while (index < source.length && _isIdentifierPart(source[index])) {
          index++;
        }
        final lexeme = source.substring(start, index);
        tokens.add(JqlToken(
          type: JqlTokenType.identifier,
          lexeme: lexeme,
          offset: start,
        ));
        continue;
      }

      if (_isDigit(char)) {
        index++;
        while (index < source.length && _isDigit(source[index])) {
          index++;
        }
        if (index < source.length &&
            source[index] == '.' &&
            index + 1 < source.length &&
            _isDigit(source[index + 1])) {
          index++;
          while (index < source.length && _isDigit(source[index])) {
            index++;
          }
        }
        final lexeme = source.substring(start, index);
        tokens.add(JqlToken(
          type: JqlTokenType.number,
          lexeme: lexeme,
          literal: num.parse(lexeme),
          offset: start,
        ));
        continue;
      }

      if (char == ':' && index + 1 < source.length && _isIdentifierStart(source[index + 1])) {
        index += 2;
        while (index < source.length && _isIdentifierPart(source[index])) {
          index++;
        }
        final name = source.substring(start + 1, index);
        tokens.add(JqlToken(
          type: JqlTokenType.parameter,
          lexeme: source.substring(start, index),
          literal: name,
          offset: start,
        ));
        continue;
      }

      if (char == "'" || char == '"') {
        final quote = char;
        index++;
        final buffer = StringBuffer();
        var terminated = false;
        while (index < source.length) {
          final current = source[index];
          if (current == quote) {
            if (index + 1 < source.length && source[index + 1] == quote) {
              buffer.write(quote);
              index += 2;
              continue;
            }
            index++;
            terminated = true;
            break;
          }
          buffer.write(current);
          index++;
        }
        if (!terminated) {
          throw QueryDerivationException(
            'Unterminated string literal starting at offset $start',
          );
        }
        tokens.add(JqlToken(
          type: JqlTokenType.string,
          lexeme: source.substring(start, index),
          literal: buffer.toString(),
          offset: start,
        ));
        continue;
      }

      final two = index + 1 < source.length ? source.substring(index, index + 2) : '';
      if (two == '<>' || two == '!=' || two == '>=' || two == '<=') {
        tokens.add(JqlToken(
          type: JqlTokenType.symbol,
          lexeme: two,
          offset: start,
        ));
        index += 2;
        continue;
      }

      if ('=<>(),*.'.contains(char)) {
        tokens.add(JqlToken(
          type: JqlTokenType.symbol,
          lexeme: char,
          offset: start,
        ));
        index++;
        continue;
      }

      throw QueryDerivationException(
        'Unexpected character "$char" at offset $start in JQL statement',
      );
    }

    tokens.add(JqlToken(
      type: JqlTokenType.eof,
      lexeme: '',
      offset: source.length,
    ));
    return tokens;
  }

  /// {@template jetleaf_jql_tokenizer_is_identifier_start}
  /// Whether [char] can start an identifier.
  /// {@endtemplate}
  static bool _isIdentifierStart(String char) {
    final unit = char.codeUnitAt(0);
    return (unit >= 65 && unit <= 90) ||
        (unit >= 97 && unit <= 122) ||
        unit == 95 ||
        unit == 36;
  }

  /// {@template jetleaf_jql_tokenizer_is_identifier_part}
  /// Whether [char] can continue an identifier.
  /// {@endtemplate}
  static bool _isIdentifierPart(String char) =>
      _isIdentifierStart(char) || _isDigit(char);

  /// {@template jetleaf_jql_tokenizer_is_digit}
  /// Whether [char] is an ASCII digit.
  /// {@endtemplate}
  static bool _isDigit(String char) {
    final unit = char.codeUnitAt(0);
    return unit >= 48 && unit <= 57;
  }
}
