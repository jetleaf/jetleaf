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

/// {@template jetleaf_data_migration_helpers_migration_ignore_pattern}
/// One `ignore-migration-patterns` entry, for example `*:future`,
/// `versioned:missing`, or `1.*:missing`.
///
/// A pattern is the filter that hides selected validation findings. Validation
/// classifies every history row into a state (`missing`, `future`, `changed`,
/// `failed`, `applied`, ...) and would otherwise report the ones that need
/// attention; a pattern suppresses the reports it matches.
///
/// An entry is written `left:right`:
///
/// - the left side is compared with the migration type name
///   ([MigrationType]) and with the migration version, so it can be either a
///   type (`versioned`) or a version glob (`1.*`);
/// - the right side is compared with the state name.
///
/// Both sides accept `*` as a wildcard, and an omitted side defaults to `*`.
///
/// ### Contract and invariants
/// - The two sides are combined with AND: the type/version side and the state
///   side must both match.
/// - `*` on a side matches anything.
/// - Text is lowercased by [MigrationIgnorePattern.parse], so type names and
///   states compare case-insensitively; version globs are matched against the
///   version as recorded.
/// - The left side matches when it equals the type name OR when it matches the
///   version, so `versioned:missing` and `1.*:missing` both work.
///
/// ### Example
/// ```dart
/// const pattern = MigrationIgnorePattern('*', 'future');
/// pattern.matches(MigrationType.versioned, '3', 'future'); // true
/// pattern.matches(MigrationType.versioned, '3', 'missing'); // false
/// ```
///
/// ### See Also
/// - [MigrationType] for the type names matched on the left side.
/// - [MigrationState] for the states matched on the right side.
/// - [MigrationIgnorePattern.parseAll] for parsing configuration entries.
/// {@endtemplate}
final class MigrationIgnorePattern with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_helpers_migration_ignore_pattern_class}
  /// Reflective [Class] handle for [MigrationIgnorePattern].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors. It is registered under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<MigrationIgnorePattern> CLASS = Class<MigrationIgnorePattern>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_helpers_migration_ignore_pattern_type_or_version}
  /// The left side of the pattern: a migration type name or a version glob.
  ///
  /// It is lowercased by [MigrationIgnorePattern.parse], so it compares directly
  /// with [MigrationType.name]; a `*` makes it match any type or version.
  /// {@endtemplate}
  final String _typeOrVersion;
  /// {@template jetleaf_data_migration_helpers_migration_ignore_pattern_state}
  /// The right side of the pattern: a state name such as `missing` or `future`.
  ///
  /// It is lowercased by [MigrationIgnorePattern.parse], so it compares directly
  /// with the lowercased state reported by validation; a `*` matches any state.
  /// {@endtemplate}
  final String _state;

  /// {@template jetleaf_data_migration_helpers_migration_ignore_pattern_constructor}
  /// Creates a pattern from its two sides.
  ///
  /// ### Parameters
  /// - [_typeOrVersion]: the type name or version glob; `*` matches any.
  /// - [_state]: the state name; `*` matches any.
  ///
  /// The values are stored as given, without trimming or lowercasing. Prefer
  /// [MigrationIgnorePattern.parse] for text read from configuration, since it
  /// trims, lowercases and defaults an omitted side.
  ///
  /// ### Example
  /// ```dart
  /// const pattern = MigrationIgnorePattern('*', 'future');
  /// ```
  /// {@endtemplate}
  const MigrationIgnorePattern(this._typeOrVersion, this._state);

  /// {@template jetleaf_data_migration_helpers_migration_ignore_pattern_parse}
  /// Parses one configuration entry of the form `left:right`.
  ///
  /// Everything before the first `:` is the left side and everything after it
  /// is the right side. Both are trimmed and lowercased. When there is no `:`
  /// the whole text is the left side and the right side is `*`; an empty side
  /// also becomes `*`, so stray input never produces a pattern that matches
  /// nothing.
  ///
  /// The factory is the text entry point, while the const constructor keeps
  /// its arguments verbatim. [MigrationIgnorePattern.parseAll] calls it for
  /// every comma-separated part.
  ///
  /// ### Parameters
  /// - [raw]: the entry text, for example `'*:future'`.
  ///
  /// ### Returns
  /// A normalized [MigrationIgnorePattern], fully lowercased with two non-empty
  /// sides.
  ///
  /// ### Contract and invariants
  /// - The first `:` is the separator; later ones stay in the right side.
  /// - An empty left or right side becomes `*`.
  /// - The result is fully lowercased, so [matches] compares case-insensitively.
  ///
  /// ### Example
  /// ```dart
  /// MigrationIgnorePattern.parse('*:Future'); // state 'future'
  /// MigrationIgnorePattern.parse('1.*');       // left '1.*', state '*'
  /// MigrationIgnorePattern.parse(':missing');  // left '*', state 'missing'
  /// ```
  ///
  /// ### See Also
  /// - [MigrationIgnorePattern.parseAll] for lists of entries.
  /// - [matches] for how the parsed sides are used.
  /// {@endtemplate}
  factory MigrationIgnorePattern.parse(String raw) {
    final separator = raw.indexOf(':');
    final left = (separator >= 0 ? raw.substring(0, separator) : raw).trim().toLowerCase();
    final right = (separator >= 0 ? raw.substring(separator + 1) : '*').trim().toLowerCase();
    return MigrationIgnorePattern(left.isEmpty ? '*' : left, right.isEmpty ? '*' : right);
  }

  /// {@template jetleaf_data_migration_helpers_migration_ignore_pattern_parse_all}
  /// Parses raw configuration entries, flattening comma-separated ones.
  ///
  /// Each element of [raw] may hold several entries separated by commas, so
  /// `['*:future, *:missing']` yields two patterns. Blank parts are skipped,
  /// and every remaining part goes through [MigrationIgnorePattern.parse].
  /// Input order is preserved.
  ///
  /// ### Parameters
  /// - [raw]: the entries, typically the `ignore-migration-patterns` list of
  ///   the migration properties.
  ///
  /// ### Returns
  /// The parsed patterns; empty when nothing usable is supplied.
  ///
  /// ### Example
  /// ```dart
  /// final patterns = MigrationIgnorePattern.parseAll(['*:future, *:missing']);
  /// print(patterns.length); // 2
  /// ```
  /// {@endtemplate}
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

  /// {@template jetleaf_data_migration_helpers_migration_ignore_pattern_matches}
  /// Returns `true` when this pattern suppresses a finding for [type],
  /// [version] and [state].
  ///
  /// Both sides must match:
  ///
  /// - the left side matches when it is `*`, equals the name of [type], or
  ///   matches [version] as a glob (see [_globMatches]);
  /// - the right side matches when it is `*` or equals [state] lowercased.
  ///
  /// ### Parameters
  /// - [type]: the migration type of the history row.
  /// - [version]: the row's version, or the description for a repeatable.
  /// - [state]: the computed state name, for example `missing`, `future`,
  ///   `changed`, `failed` or `applied`.
  ///
  /// ### Returns
  /// `true` when the finding should be skipped.
  ///
  /// ### Example
  /// ```dart
  /// const pattern = MigrationIgnorePattern('*', 'future');
  /// pattern.matches(MigrationType.versioned, '3', 'future'); // true
  /// ```
  /// {@endtemplate}
  bool matches(MigrationType type, String version, String state) {
    final typeMatches = _typeOrVersion == '*' || _typeOrVersion == type.name || _globMatches(version, _typeOrVersion);
    final stateMatches = _state == '*' || _state == state.toLowerCase();
    return typeMatches && stateMatches;
  }

  /// {@template jetleaf_data_migration_helpers_migration_ignore_pattern_glob_matches}
  /// Matches [value] against [pattern], treating `*` as a wildcard.
  ///
  /// A pattern without `*` is compared literally. Otherwise every `*` becomes
  /// `.*`, the remaining text is regular-expression escaped, and the result is
  /// anchored, so `1.*` matches `1.2` but not `11.2`. Matching is
  /// case-sensitive; the pattern text has already been lowercased by
  /// [MigrationIgnorePattern.parse], and the version is matched as recorded.
  ///
  /// ### Parameters
  /// - [value]: the version text to test.
  /// - [pattern]: the glob, possibly containing `*`.
  ///
  /// ### Returns
  /// `true` when the whole value matches the glob.
  /// {@endtemplate}
  bool _globMatches(String value, String pattern) {
    if (!pattern.contains('*')) return value == pattern;
    final regex = '^${pattern.split('*').map(RegExp.escape).join('.*')}\$';
    return RegExp(regex).hasMatch(value);
  }

  @override
  List<Object?> equalizedProperties() => [_typeOrVersion, _state];
}