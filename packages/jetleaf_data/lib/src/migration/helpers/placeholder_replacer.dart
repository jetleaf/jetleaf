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
/// Resolves placeholders in migration scripts.
///
/// Supports a configurable prefix/suffix (default `${...}`), `${key:default}`
/// fallbacks, and can be disabled entirely. Explicit placeholders win over
/// environment properties, matching Flyway's behavior.
/// {@endtemplate}
final class PlaceholderReplacer {
  /// Reflective [Class] handle for [PlaceholderReplacer].
  static final Class<PlaceholderReplacer> CLASS = Class<PlaceholderReplacer>(null, PackageNames.DATA);
  final Map<String, String> _placeholders;
  final Environment? _environment;
  final bool _replacement;
  final String _prefix;
  final String _suffix;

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
  /// Throws [MigrationException] when a placeholder has no value and no
  /// default.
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
