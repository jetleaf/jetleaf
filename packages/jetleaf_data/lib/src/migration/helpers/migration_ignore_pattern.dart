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

import 'package:jetleaf_core/lang.dart';

import '../core/migration_models.dart';

/// {@template jetleaf_migration_ignore_pattern}
/// One `ignore-migration-patterns` entry, for example `*:future`,
/// `versioned:missing`, or `1.*:missing`.
///
/// The left side matches a migration type name or a version glob; the right
/// side matches a state name. Both support `*`.
/// {@endtemplate}
final class MigrationIgnorePattern with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationIgnorePattern].
  static final Class<MigrationIgnorePattern> CLASS =
      Class<MigrationIgnorePattern>(null, PackageNames.DATA);

  final String _typeOrVersion;
  final String _state;

  /// {@macro jetleaf_migration_ignore_pattern}
  const MigrationIgnorePattern(this._typeOrVersion, this._state);

  /// Parses one entry (`left:right`), defaulting the right side to `*`.
  factory MigrationIgnorePattern.parse(String raw) {
    final separator = raw.indexOf(':');
    final left = (separator >= 0 ? raw.substring(0, separator) : raw).trim().toLowerCase();
    final right = (separator >= 0 ? raw.substring(separator + 1) : '*').trim().toLowerCase();
    return MigrationIgnorePattern(left.isEmpty ? '*' : left, right.isEmpty ? '*' : right);
  }

  /// Parses a list of comma-separated entries.
  static List<MigrationIgnorePattern> parseAll(Iterable<String> raw) {
    final patterns = <MigrationIgnorePattern>[];
    for (final entry in raw) {
      for (final part in entry.split(',')) {
        if (part.trim().isEmpty) continue;
        patterns.add(MigrationIgnorePattern.parse(part));
      }
    }
    return patterns;
  }

  /// Returns `true` if this pattern matches [type], [version], and [state].
  bool matches(MigrationType type, String version, String state) {
    final typeMatches = _typeOrVersion == '*' ||
        _typeOrVersion == type.name ||
        _globMatches(version, _typeOrVersion);
    final stateMatches = _state == '*' || _state == state.toLowerCase();
    return typeMatches && stateMatches;
  }

  bool _globMatches(String value, String pattern) {
    if (!pattern.contains('*')) return value == pattern;
    final regex = '^${pattern.split('*').map(RegExp.escape).join('.*')}\$';
    return RegExp(regex).hasMatch(value);
  }

  @override
  List<Object?> equalizedProperties() => [_typeOrVersion, _state];
}
