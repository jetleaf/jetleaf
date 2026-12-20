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

import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';

import '../../exception/data_access_exception.dart';

/// {@template jetleaf_placeholder_replacer}
/// Substitutes `${...}` placeholders in migration scripts before they run.
///
/// A migration script may refer to configuration values such as
/// `${schema}` or `${app.locale}`. The replacer scans the script text for the
/// configured prefix and suffix, resolves each key against the explicit
/// placeholders map first, then the supplied [Environment], and finally the
/// inline `${key:default}` fallback. The first source that yields a value wins;
/// when none does, the script is rejected.
///
/// Replacement can be switched off entirely, in which case [replace] returns
/// the input unchanged. An engine builds one replacer per run from
/// `MigrationProperties` (`placeholderReplacement`, `placeholderPrefix`,
/// `placeholderSuffix` and `placeholders`) unless a replacer is supplied.
///
/// ### Example
/// ```dart
/// final replacer = PlaceholderReplacer(
///   placeholders: {'schema': 'public'},
///   prefix: r'${',
///   suffix: '}',
/// );
///
/// replacer.replace(r'CREATE TABLE ${schema}.users (id INT);');
/// // CREATE TABLE public.users (id INT);
///
/// replacer.replace(r'SET search_path TO ${schema:app};');
/// // SET search_path TO public;
///
/// replacer.replace(r'SET search_path TO ${missing:app};');
/// // SET search_path TO app;
/// ```
///
/// ### See Also
/// - `MigrationProperties` in `configuration/migration_properties.dart` for
///   the `jetleaf.data.migration.placeholder-*` keys that configure this
///   replacer.
/// - [Environment] for the property lookup used when a key is not explicit.
/// {@endtemplate}
final class PlaceholderReplacer {
  /// Reflective [Class] handle for [PlaceholderReplacer].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  static final Class<PlaceholderReplacer> CLASS = Class<PlaceholderReplacer>(null, PackageNames.DATA);
  /// Explicit placeholder values, keyed by the name between the prefix and the
  /// suffix (or before the `:` of an inline default).
  ///
  /// Consulted before the environment. Empty by default and never null; the
  /// map is kept by reference, so later mutations are visible to [replace].
  final Map<String, String> _placeholders;
  /// Environment consulted when a key is not in [_placeholders].
  ///
  /// Null when no environment was supplied, in which case only explicit values
  /// and inline defaults resolve. Values are read with `getProperty`.
  final Environment? _environment;
  /// Whether [replace] performs substitution at all.
  ///
  /// When false the input is returned unchanged even if it contains the
  /// prefix. Defaults to true.
  final bool _replacement;
  /// Text that opens a placeholder, `'${'` by default.
  ///
  /// Paired with [_suffix]. Both are escaped before the matching pattern is
  /// built, so they may contain regular-expression metacharacters.
  final String _prefix;
  /// Text that closes a placeholder, `'}'` by default.
  ///
  /// Paired with [_prefix].
  final String _suffix;

  /// Creates a replacer.
  ///
  /// ### Parameters
  /// - [placeholders]: explicit values, checked first. Defaults to empty.
  /// - [environment]: fallback property source. Defaults to null.
  /// - [replacement]: whether substitution is enabled. Defaults to true.
  /// - [prefix], [suffix]: the delimiters around a key. Default to `'${'` and
  ///   `'}'`.
  ///
  /// ### Example
  /// ```dart
  /// const replacer = PlaceholderReplacer(
  ///   placeholders: {'schema': 'public'},
  /// );
  /// ```
  ///
  /// {@macro jetleaf_placeholder_replacer}
  const PlaceholderReplacer({
    Map<String, String> placeholders = const {},
    Environment? environment,
    bool replacement = true,
    String prefix = r'${',
    String suffix = '}',
  })  : _placeholders = placeholders,
        _environment = environment,
        _replacement = replacement,
        _prefix = prefix,
        _suffix = suffix;

  /// Replaces every placeholder in [text].
  ///
  /// A placeholder is `prefix + key + suffix`, where `key` contains no `:` or
  /// suffix and may be followed by `:default`. For each match the value comes
  /// from the first source that has one:
  ///
  /// 1. the explicit [_placeholders] map;
  /// 2. [_environment] through `getProperty`;
  /// 3. the inline default after `:` (which may be empty).
  ///
  /// ### Parameters
  /// - [text]: the script text to expand.
  ///
  /// ### Returns
  /// [text] unchanged when replacement is disabled or it contains no prefix;
  /// otherwise a copy with every resolved placeholder substituted. Text that
  /// contains the prefix but does not match the placeholder pattern is left
  /// as-is.
  ///
  /// ### Throws
  /// [MigrationException] when a placeholder has no explicit value, no
  /// environment property and no default. The message names the unresolved
  /// placeholder and the property key that could define it.
  ///
  /// ### Behavior
  /// The key stops at the first `}` or `:`, so a suffix inside the key ends
  /// the placeholder. Defaults may contain `:` and the suffix's own text is
  /// excluded from them.
  String replace(String text) {
    if (!_replacement || !text.contains(_prefix)) {
      return text;
    }

    final pattern = RegExp(
      '${RegExp.escape(_prefix)}([^}:]+)(?::([^${RegExp.escape(_suffix)}]*))?${RegExp.escape(_suffix)}',
    );

    return text.replaceAllMapped(pattern, (match) {
      final key = match.group(1)!;
      final fallback = match.group(2);

      final explicit = _placeholders[key];
      if (explicit != null) return explicit;

      final fromEnvironment = _environment?.getProperty(key);
      if (fromEnvironment != null) return fromEnvironment;

      if (fallback != null) return fallback;

      throw MigrationException(
        'Unresolved placeholder "$_prefix$key$_suffix" in migration script — '
        'define jetleaf.data.migration.placeholders.$key or provide a default',
      );
    });
  }
}
