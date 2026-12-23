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

import '../../exception/migration_exception.dart';

/// {@template jetleaf_data_migration_core_migration_version_migration_version}
/// A comparable, segment-ordered version identifier for a schema migration.
///
/// A version is a non-empty list of integer segments plus an optional
/// description. Comparison is numeric segment by segment, and a shorter version
/// is padded with zeros, so `1.2` equals `1.2.0` and `1.10` sorts after `1.2`
/// (unlike a string comparison).
///
/// The class implements [Comparable], so a list of versions sorts with
/// `versions.sort()` and the resolver can order migrations by version.
///
/// ### Accepted forms
/// - Numeric dotted versions: `1`, `1.2`, `2.0.1`.
/// - Prefixed identifiers: `V3__add_unique_index`, `v2_1__add_column`. The
///   prefix is stripped and the description is taken from after `__`.
/// - Underscore-separated numbers: `2_1` is read as `2.1`.
///
/// ### See Also
/// - [parse] and [tryParse]
/// {@endtemplate}
final class MigrationVersion with EqualsAndHashCode implements Comparable<MigrationVersion> {
  /// {@template jetleaf_data_migration_core_migration_version_migration_version_class}
  /// Reflective [Class] handle for [MigrationVersion].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [MigrationVersion]
  /// {@endtemplate}
  static final Class<MigrationVersion> CLASS = Class<MigrationVersion>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_version_migration_version_segments}
  /// The ordered numeric segments.
  ///
  /// The most significant segment comes first, so `2.0.1` is `[2, 0, 1]`. The
  /// list is never empty.
  ///
  /// ### See Also
  /// - [getSegments]
  /// {@endtemplate}
  final List<int> _segments;

  /// {@template jetleaf_data_migration_core_migration_version_migration_version_description}
  /// The human-readable description, if the source provided one.
  ///
  /// It is set by [parse] from the text after `__` and is `null` for plain
  /// numeric versions.
  ///
  /// ### See Also
  /// - [getDescription]
  /// {@endtemplate}
  final String? _description;

  /// {@template jetleaf_data_migration_core_migration_version_migration_version_constructor}
  /// Creates a version from segments and an optional description.
  ///
  /// This is a const constructor; the normal entry point is [parse]. The
  /// segment list is stored as given: it is not copied or made unmodifiable.
  ///
  /// ### Parameters
  /// - [_segments]: one or more integer segments. Only the count is asserted,
  ///   so a directly constructed version may contain negative values.
  /// - [_description]: an optional description.
  ///
  /// ### Throws
  /// An [AssertionError] in checked mode when the segment list is empty.
  ///
  /// ### See Also
  /// - [MigrationVersion]
  /// {@endtemplate}
  const MigrationVersion(this._segments, [this._description])
      : assert(_segments.length > 0);

  /// {@template jetleaf_data_migration_core_migration_version_parse}
  /// Parses [source] into a [MigrationVersion].
  ///
  /// ### Parameters
  /// - [source]: a dotted version (`2.0.1`), an underscore version (`2_1`), or
  ///   a prefixed identifier (`V3__add_unique_index`).
  ///
  /// ### Returns
  /// A version with unmodifiable segments and, for the prefixed form, a
  /// description in which `_` became spaces.
  ///
  /// ### Throws
  /// [MigrationException] for an empty segment, a non-numeric segment, or an
  /// otherwise malformed value.
  ///
  /// ### Behavior
  /// The input is trimmed. A leading `V`/`v` is stripped even when no
  /// `__description` follows, while the description suffix is only recognised
  /// in the `V…__` form. Underscores are treated as dots.
  ///
  /// ### Example
  /// ```dart
  /// MigrationVersion.parse('V1__create_users');
  /// // segments [1], description "create users"
  /// MigrationVersion.parse('2.1');
  /// // segments [2, 1]
  /// ```
  /// {@endtemplate}
  static MigrationVersion parse(String source) {
    var value = source.trim();
    String? description;

    final flywayMatch = RegExp(r'^[Vv]([0-9]+(?:[._][0-9]+)*)__(.+)$').firstMatch(value);
    if (flywayMatch != null) {
      value = flywayMatch.group(1)!;
      description = flywayMatch.group(2)!.replaceAll('_', ' ');
    } else if (value.startsWith(RegExp(r'[Vv]'))) {
      value = value.substring(1);
    }

    value = value.replaceAll('_', '.');

    final pieces = value.split('.');
    final segments = <int>[];
    for (final piece in pieces) {
      if (piece.isEmpty) {
        throw MigrationException('Malformed migration version "$source" — empty segment');
      }
      final parsed = int.tryParse(piece);
      if (parsed == null) {
        throw MigrationException('Malformed migration version "$source" — segment "$piece" is not numeric');
      }
      segments.add(parsed);
    }

    if (segments.isEmpty) {
      throw MigrationException('Malformed migration version "$source"');
    }

    return MigrationVersion(List.unmodifiable(segments), description);
  }

  /// {@template jetleaf_data_migration_core_migration_version_try_parse}
  /// Parses [source] into a [MigrationVersion], returning `null` instead of
  /// throwing when [source] is not a valid version.
  ///
  /// ### Parameters
  /// - [source]: the text to parse.
  ///
  /// ### Returns
  /// The parsed version, or `null` for any error thrown by [parse] - not only
  /// malformed-version errors. Use it when a value is optional or came from
  /// untrusted input.
  ///
  /// ### Example
  /// ```dart
  /// final version = MigrationVersion.tryParse('not a version');
  /// print(version); // null
  /// ```
  /// {@endtemplate}
  static MigrationVersion? tryParse(String source) {
    try {
      return parse(source);
    } on Object {
      return null;
    }
  }

  /// {@template jetleaf_data_migration_core_migration_version_get_segments}
  /// Returns the ordered numeric version segments.
  ///
  /// ### Returns
  /// The segment list. Parsed versions return an unmodifiable list; versions
  /// built with the constructor return whatever list was supplied.
  /// {@endtemplate}
  List<int> getSegments() => _segments;

  /// {@template jetleaf_data_migration_core_migration_version_get_description}
  /// Returns the human-readable migration description, if any.
  ///
  /// ### Returns
  /// The description from a prefixed identifier (with `_` replaced by spaces),
  /// or `null`.
  /// {@endtemplate}
  String? getDescription() => _description;

  /// {@template jetleaf_data_migration_core_migration_version_get_value}
  /// Returns the canonical dotted version string.
  ///
  /// ### Returns
  /// The segments joined with `.`, for example `'2.0.1'`. For versioned
  /// migrations this is the history key; repeatable migrations are keyed by
  /// their description instead.
  /// {@endtemplate}
  String getValue() => _segments.join('.');

  @override
  int compareTo(MigrationVersion other) {
    final otherSegments = other.getSegments();
    final length = _segments.length > otherSegments.length
      ? _segments.length
      : otherSegments.length;
    for (var i = 0; i < length; i++) {
      final left = i < _segments.length ? _segments[i] : 0;
      final right = i < otherSegments.length ? otherSegments[i] : 0;
      if (left != right) {
        return left.compareTo(right);
      }
    }
    return 0;
  }

  @override
  List<Object?> equalizedProperties() => [_segments, _description];
}