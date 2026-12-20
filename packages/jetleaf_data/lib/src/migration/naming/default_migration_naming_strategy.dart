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

import 'migration_naming_strategy.dart';
import '../core/migration_models.dart';
import '../core/migration_version.dart';

/// {@template jetleaf_default_migration_naming_strategy}
/// Flyway-compatible [MigrationNamingStrategy].
///
/// Recognizes `V<version>__<description>.<suffix>`, `R__<description>.<suffix>`,
/// `U<version>__<description>.<suffix>`, and `B<version>__<description>`.
/// {@endtemplate}
final class DefaultMigrationNamingStrategy implements MigrationNamingStrategy {
  /// Reflective [Class] handle for [DefaultMigrationNamingStrategy].
  static final Class<DefaultMigrationNamingStrategy> CLASS = Class<DefaultMigrationNamingStrategy>(null, PackageNames.DATA);
  final String _versionedPrefix;
  final String _repeatablePrefix;
  final String _undoPrefix;
  final String _baselinePrefix;
  final String _separator;
  final List<String> _suffixes;

  /// {@macro jetleaf_default_migration_naming_strategy}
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

  bool _hasSuffix(String name) => _suffixes.any((suffix) => name.toLowerCase().endsWith(suffix.toLowerCase()));

  String _baseName(String fileName) {
    final normalized = fileName.replaceAll('\\', '/');
    final separator = normalized.lastIndexOf('/');
    return separator >= 0 ? normalized.substring(separator + 1) : normalized;
  }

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
