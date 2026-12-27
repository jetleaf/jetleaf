import 'package:jetleaf_core/lang.dart';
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

import './migration_naming_strategy.dart';
import '../core/migration_models.dart';
import '../core/migration_version.dart';

/// {@template jetleaf_data_migration_naming_default_migration_naming_strategy}
/// The conventional [MigrationNamingStrategy] for SQL migration files.
///
/// A name is built from a prefix, an optional version, a separator and a
/// description, ending in a recognized suffix:
/// - `V<version>__<description>.sql` for versioned migrations.
/// - `R__<description>.sql` for repeatable migrations.
/// - `U<version>__<description>.sql` for undo migrations.
/// - `B<version>__<description>` for baseline markers.
///
/// Prefixes are matched case-insensitively and suffixes are compared without
/// regard to case. Only the last path segment is considered, so a full path
/// works as well as a bare file name. It is the default strategy when no
/// [MigrationNamingStrategy] pod is registered, and the migration configuration
/// builds it from the configured prefixes, separator and suffixes.
///
/// ### Contract and invariants
/// - [isMigration] requires both a recognized prefix and a recognized suffix.
/// - [parseType] checks repeatable, then undo, then baseline, and otherwise
///   reports versioned; a name with no known prefix is treated as versioned.
/// - [parseVersion] returns `null` for repeatable migrations only.
/// - [parseDescription] never returns `null`; it returns an empty string when
///   the separator is last.
///
/// ### Example
/// ```dart
/// const strategy = DefaultMigrationNamingStrategy();
/// strategy.isMigration('V1_2__create_users.sql'); // true
/// strategy.parseType('R__seed.sql'); // MigrationType.repeatable
/// strategy.parseVersion('V1_2__create_users.sql')?.getValue(); // '1.2'
/// strategy.parseDescription('V1_2__create_users.sql'); // 'create users'
/// ```
///
/// ### See Also
/// - [MigrationNamingStrategy]
/// - [MigrationVersion]
/// - [MigrationType]
/// {@endtemplate}
final class DefaultMigrationNamingStrategy implements MigrationNamingStrategy {
  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_class}
  /// Reflective [Class] handle for [DefaultMigrationNamingStrategy].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs the runtime
  /// type with the package name [PackageNames.DATA], so the pod registry can
  /// compare and look up types with `Class<T>()` instead of `dart:mirrors`.
  /// {@endtemplate}
  static final Class<DefaultMigrationNamingStrategy> CLASS = Class<DefaultMigrationNamingStrategy>(null, PackageNames.DATA);
  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_versioned_prefix}
  /// Prefix that marks a versioned migration.
  ///
  /// Matched case-insensitively; defaults to `'V'`. A versioned name is one
  /// whose prefix matches none of the other three, so an empty value would
  /// make every name look versioned.
  /// {@endtemplate}
  final String _versionedPrefix;
  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_repeatable_prefix}
  /// Prefix that marks a repeatable migration.
  ///
  /// Matched case-insensitively; defaults to `'R'`. It is checked first by
  /// [parseType], so when two prefixes overlap the repeatable one wins.
  /// {@endtemplate}
  final String _repeatablePrefix;
  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_undo_prefix}
  /// Prefix that marks an undo migration.
  ///
  /// Matched case-insensitively; defaults to `'U'`. It is checked after the
  /// repeatable prefix and before the baseline prefix.
  /// {@endtemplate}
  final String _undoPrefix;
  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_baseline_prefix}
  /// Prefix that marks a baseline marker.
  ///
  /// Matched case-insensitively; defaults to `'B'`. It is checked last, before
  /// falling back to versioned.
  /// {@endtemplate}
  final String _baselinePrefix;
  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_separator}
  /// Text between the version (or prefix) and the description.
  ///
  /// Defaults to `'__'`. It is also what [parseDescription] searches for: the
  /// first occurrence splits the name, and everything after it becomes the
  /// description.
  /// {@endtemplate}
  final String _separator;
  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_suffixes}
  /// Accepted file suffixes, matched case-insensitively.
  ///
  /// Defaults to `['.sql']`. A name must end with one of them for
  /// [isMigration] to accept it. The list is stored by reference, not copied,
  /// so mutating the list passed to the constructor changes this strategy.
  /// {@endtemplate}
  final List<String> _suffixes;

  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_constructor}
  /// Creates a naming strategy with the given conventions.
  ///
  /// Every argument is optional and changes which file names are recognized.
  /// The constructor is `const`, so one configuration can be shared as a
  /// compile-time constant. Arguments are stored as given; no validation is
  /// performed, and an empty prefix or suffix matches every name.
  ///
  /// ### Parameters
  /// - [versionedPrefix]: default `'V'`.
  /// - [repeatablePrefix]: default `'R'`.
  /// - [undoPrefix]: default `'U'`.
  /// - [baselinePrefix]: default `'B'`.
  /// - [separator]: default `'__'`.
  /// - [suffixes]: default `['.sql']`.
  ///
  /// ### Example
  /// ```dart
  /// const strategy = DefaultMigrationNamingStrategy(
  ///   separator: '--',
  ///   suffixes: ['.sql', '.ddl'],
  /// );
  /// ```
  /// {@endtemplate}
  const DefaultMigrationNamingStrategy({
    String versionedPrefix = 'V',
    String repeatablePrefix = 'R',
    String undoPrefix = 'U',
    String baselinePrefix = 'B',
    String separator = '__',
    List<String> suffixes = const ['.sql'],
  })  : _versionedPrefix = versionedPrefix,
        _repeatablePrefix = repeatablePrefix,
        _undoPrefix = undoPrefix,
        _baselinePrefix = baselinePrefix,
        _separator = separator,
        _suffixes = suffixes;

  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_has_suffix}
  /// Whether [name] ends with one of [_suffixes], ignoring case.
  ///
  /// ### Parameters
  /// - [name]: a base name, usually already reduced by [_baseName].
  ///
  /// ### Returns
  /// `true` when any configured suffix matches. An empty suffix matches every
  /// name, because every string ends with the empty string.
  /// {@endtemplate}
  bool _hasSuffix(String name) => _suffixes.any((suffix) => name.toLowerCase().endsWith(suffix.toLowerCase()));

  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_base_name}
  /// Returns the last path segment of [fileName].
  ///
  /// ### Parameters
  /// - [fileName]: a bare file name or a full path.
  ///
  /// ### Returns
  /// The text after the last `/`, with backslashes normalized to `/` first so
  /// Windows-style paths work too. A name without a separator is returned
  /// unchanged, and a trailing separator yields an empty string.
  /// {@endtemplate}
  String _baseName(String fileName) {
    final normalized = fileName.replaceAll('\\', '/');
    final separator = normalized.lastIndexOf('/');
    return separator >= 0 ? normalized.substring(separator + 1) : normalized;
  }

  /// {@template jetleaf_data_migration_naming_default_migration_naming_strategy_strip_suffix}
  /// Removes the first matching suffix from [name].
  ///
  /// ### Parameters
  /// - [name]: a file name whose suffix should be removed.
  ///
  /// ### Returns
  /// [name] without the suffix, or [name] unchanged when no suffix matches.
  /// Matching ignores case, and the first configured suffix that matches wins,
  /// so overlapping suffixes are removed by their configured order.
  /// {@endtemplate}
  String _stripSuffix(String name) {
    for (final suffix in _suffixes) {
      if (name.toLowerCase().endsWith(suffix.toLowerCase())) {
        return name.substring(0, name.length - suffix.length);
      }
    }
    return name;
  }

  @override
  bool isMigration(String fileName) {
    final name = _baseName(fileName);
    if (!_hasSuffix(name)) return false;
    final upper = name.toUpperCase();
    return upper.startsWith(_versionedPrefix.toUpperCase()) ||
        upper.startsWith(_repeatablePrefix.toUpperCase()) ||
        upper.startsWith(_undoPrefix.toUpperCase()) ||
        upper.startsWith(_baselinePrefix.toUpperCase());
  }

  @override
  MigrationType parseType(String fileName) {
    final upper = _baseName(fileName).toUpperCase();
    if (upper.startsWith(_repeatablePrefix.toUpperCase())) return MigrationType.repeatable;
    if (upper.startsWith(_undoPrefix.toUpperCase())) return MigrationType.undo;
    if (upper.startsWith(_baselinePrefix.toUpperCase())) return MigrationType.baseline;
    return MigrationType.versioned;
  }

  @override
  MigrationVersion? parseVersion(String fileName) {
    if (parseType(fileName) == MigrationType.repeatable) {
      return null;
    }

    final withoutSuffix = _stripSuffix(_baseName(fileName));
    final prefix = switch (parseType(fileName)) {
      MigrationType.undo => _undoPrefix,
      MigrationType.baseline => _baselinePrefix,
      _ => _versionedPrefix,
    };

    var body = withoutSuffix.substring(prefix.length);
    final separatorIndex = body.indexOf(_separator);
    if (separatorIndex >= 0) {
      body = body.substring(0, separatorIndex);
    }

    final version = body.replaceAll('_', '.').replaceAll('-', '.');
    return MigrationVersion.parse(version);
  }

  @override
  String parseDescription(String fileName) {
    final withoutSuffix = _stripSuffix(_baseName(fileName));
    final separatorIndex = withoutSuffix.indexOf(_separator);
    final raw = separatorIndex >= 0 ? withoutSuffix.substring(separatorIndex + _separator.length) : withoutSuffix;
    return raw.replaceAll('_', ' ').trim();
  }
}