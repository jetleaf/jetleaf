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

import './naming_strategy.dart';

/// {@template jetleaf_camel_case_naming_strategy}
/// [NamingStrategy] that preserves `camelCase` field names and lowercases only
/// the leading character of class names (`UserProfile` → `userProfile`,
/// `createdAt` → `createdAt`).
/// {@endtemplate}
final class CamelCaseNamingStrategy extends NamingStrategy {
  /// {@template jetleaf_camel_case_naming_strategy_class_handle}
  /// Reflective [Class] handle for [CamelCaseNamingStrategy].
  ///
  /// A [Class] is Jetleaf's unified reflection descriptor for a Dart type,
  /// exposing its declaration, annotations and members at runtime. This
  /// handle names the strategy with `null` as the protection domain, meaning
  /// the current domain, and [PackageNames.DATA] as its package.
  ///
  /// ### See Also
  /// - [CamelCaseNamingStrategy]
  /// {@endtemplate}
  static final Class<CamelCaseNamingStrategy> CLASS = Class<CamelCaseNamingStrategy>(null, PackageNames.DATA);

  /// {@template jetleaf_camel_case_naming_strategy_constructor}
  /// Creates a stateless `camelCase` strategy.
  ///
  /// The strategy has no configuration, so the instance can be `const` and
  /// shared. [NamingStrategy.camelCase] exposes a ready-made instance.
  /// {@endtemplate}
  const CamelCaseNamingStrategy();

  @override
  String classToTableName(String simpleName) {
    if (simpleName.isEmpty) {
      return simpleName;
    }
    return simpleName[0].toLowerCase() + simpleName.substring(1);
  }

  @override
  String fieldToColumnName(String fieldName) => fieldName;
}

/// {@template jetleaf_kebab_case_naming_strategy}
/// [NamingStrategy] converting identifiers into `kebab-case`
/// (`UserProfile` → `user-profile`, `createdAt` → `created-at`).
/// {@endtemplate}
final class KebabCaseNamingStrategy extends NamingStrategy {
  /// {@template jetleaf_kebab_case_naming_strategy_class_handle}
  /// Reflective [Class] handle for [KebabCaseNamingStrategy].
  ///
  /// A [Class] is Jetleaf's unified reflection descriptor for a Dart type,
  /// exposing its declaration, annotations and members at runtime. This
  /// handle names the strategy with `null` as the protection domain, meaning
  /// the current domain, and [PackageNames.DATA] as its package.
  ///
  /// ### See Also
  /// - [KebabCaseNamingStrategy]
  /// {@endtemplate}
  static final Class<KebabCaseNamingStrategy> CLASS = Class<KebabCaseNamingStrategy>(null, PackageNames.DATA);

  /// {@template jetleaf_kebab_case_naming_strategy_constructor}
  /// Creates a stateless `kebab-case` strategy.
  ///
  /// The strategy has no configuration, so the instance can be `const` and
  /// shared. [NamingStrategy.kebabCase] exposes a ready-made instance.
  /// {@endtemplate}
  const KebabCaseNamingStrategy();

  @override
  String classToTableName(String simpleName) => SnakeCaseNamingStrategy.toSnakeCase(simpleName).replaceAll('_', '-');

  @override
  String fieldToColumnName(String fieldName) => SnakeCaseNamingStrategy.toSnakeCase(fieldName).replaceAll('_', '-');
}

/// {@template jetleaf_snake_case_naming_strategy}
/// Default [NamingStrategy] converting `PascalCase` and `camelCase` identifiers
/// into lowercase `snake_case` (`UserProfile` → `user_profile`,
/// `createdAt` → `created_at`).
/// {@endtemplate}
final class SnakeCaseNamingStrategy extends NamingStrategy {
  /// {@template jetleaf_snake_case_naming_strategy_class_handle}
  /// Reflective [Class] handle for [SnakeCaseNamingStrategy].
  ///
  /// A [Class] is Jetleaf's unified reflection descriptor for a Dart type,
  /// exposing its declaration, annotations and members at runtime. This
  /// handle names the strategy with `null` as the protection domain, meaning
  /// the current domain, and [PackageNames.DATA] as its package.
  ///
  /// ### See Also
  /// - [SnakeCaseNamingStrategy]
  /// {@endtemplate}
  static final Class<SnakeCaseNamingStrategy> CLASS = Class<SnakeCaseNamingStrategy>(null, PackageNames.DATA);

  /// {@template jetleaf_snake_case_naming_strategy_constructor}
  /// Creates a stateless `snake_case` strategy.
  ///
  /// The strategy has no configuration, so the instance can be `const` and
  /// shared. [NamingStrategy.snakeCase] exposes a ready-made instance, and it
  /// is the default used by `EntityMetadataBuilder`.
  /// {@endtemplate}
  const SnakeCaseNamingStrategy();

  @override
  String classToTableName(String simpleName) => toSnakeCase(simpleName);

  @override
  String fieldToColumnName(String fieldName) => toSnakeCase(fieldName);

  /// {@template jetleaf_snake_case_naming_strategy_to_snake_case}
  /// Converts [value] to `snake_case`.
  ///
  /// The conversion walks the string character by character:
  /// - `_` and `-` are normalized to `_`;
  /// - an uppercase letter is preceded by `_` when the previous character is
  ///   lowercase or a digit, or when the previous character is uppercase and
  ///   the next one is lowercase (so `HTTPServer` becomes `http_server`, not
  ///   `h_t_t_p_server`);
  /// - every character is lowercased;
  /// - runs of consecutive underscores are collapsed into one.
  ///
  /// ### Parameters
  /// - [value]: the Dart identifier or arbitrary string to convert; an empty
  ///   string returns an empty string.
  ///
  /// ### Returns
  /// The lowercase, underscore-separated form of [value].
  ///
  /// ### Example
  /// ```dart
  /// SnakeCaseNamingStrategy.toSnakeCase('UserProfile'); // user_profile
  /// SnakeCaseNamingStrategy.toSnakeCase('HTTPServer');  // http_server
  /// SnakeCaseNamingStrategy.toSnakeCase('foo-bar');     // foo_bar
  /// ```
  ///
  /// ### Notes
  /// Casing is decided with Dart's [String.toUpperCase] and
  /// [String.toLowerCase], so the rule applies to any cased character the
  /// runtime recognizes. Digit detection in [_isDigit] is limited to ASCII.
  /// {@endtemplate}
  static String toSnakeCase(String value) {
    final buffer = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      final char = value[i];
      if (char == '_' || char == '-') {
        buffer.write('_');
        continue;
      }

      if (i > 0 &&
          _isUpper(char) &&
          (_isLower(value[i - 1]) ||
              _isDigit(value[i - 1]) ||
              (_isUpper(value[i - 1]) &&
                  i + 1 < value.length &&
                  _isLower(value[i + 1])))) {
        buffer.write('_');
      }

      buffer.write(char.toLowerCase());
    }

    return buffer.toString().replaceAll(RegExp(r'__+'), '_');
  }

  /// {@template jetleaf_snake_case_naming_strategy_is_upper}
  /// Returns `true` when [c] is an uppercase character.
  ///
  /// It compares the character with its upper- and lowercased forms: a
  /// character is uppercase when lowercasing changes it. Characters without
  /// case, such as digits and `_`, return `false`.
  ///
  /// ### Parameters
  /// - [c]: the string to test; it is compared as a whole, so callers pass a
  ///   single character.
  /// {@endtemplate}
  static bool _isUpper(String c) => c == c.toUpperCase() && c != c.toLowerCase();

  /// {@template jetleaf_snake_case_naming_strategy_is_lower}
  /// Returns `true` when [c] is a lowercase character.
  ///
  /// It compares the character with its upper- and lowercased forms: a
  /// character is lowercase when uppercasing changes it. Characters without
  /// case, such as digits and `_`, return `false`.
  ///
  /// ### Parameters
  /// - [c]: the string to test; callers pass a single character.
  /// {@endtemplate}
  static bool _isLower(String c) => c == c.toLowerCase() && c != c.toUpperCase();

  /// {@template jetleaf_snake_case_naming_strategy_is_digit}
  /// Returns `true` when [c] starts with an ASCII digit (`0`-`9`).
  ///
  /// It checks the first code unit against the ranges 48-57, so non-ASCII
  /// digit characters return `false`. [toSnakeCase] uses it to insert a
  /// separator between a digit and a following uppercase letter
  /// (`field2Name` → `field2_name`).
  ///
  /// ### Parameters
  /// - [c]: the string to test; only its first code unit is examined, so it
  ///   must not be empty.
  /// {@endtemplate}
  static bool _isDigit(String c) {
    final code = c.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }
}