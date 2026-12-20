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

import 'dart:convert';

import '../../exception/data_access_exception.dart';
import '../naming/migration_naming_strategy.dart';
import '../resource/migration_resource_loader.dart';
import 'migration_source.dart';
import '../core/migration.dart';
import '../core/migration_models.dart';
import '../core/migration_version.dart';
import '../sql/sql_statement_splitter.dart';

/// {@template jetleaf_file_migration_source}
/// [MigrationSource] that reads SQL migration scripts from configured
/// resource locations.
///
/// File names are interpreted by the [MigrationNamingStrategy], scripts are
/// decoded according to [encoding], and statements are split by
/// [SqlStatementSplitter].
/// {@endtemplate}
final class FileMigrationSource implements MigrationSource {
  /// Reflective [Class] handle for [FileMigrationSource].
  static final Class<FileMigrationSource> CLASS = Class<FileMigrationSource>(null, PackageNames.DATA);
  final List<String> _locations;
  final MigrationResourceLoader _loader;
  final MigrationNamingStrategy _namingStrategy;
  final SqlStatementSplitter _splitter;
  final String _encoding;
  final bool _validateNaming;
  final List<String> _suffixes;

  /// {@macro jetleaf_file_migration_source}
  const FileMigrationSource({
    required List<String> locations,
    required MigrationResourceLoader loader,
    required MigrationNamingStrategy namingStrategy,
    SqlStatementSplitter splitter = const SqlStatementSplitter(),
    String encoding = 'utf-8',
    bool validateNaming = false,
    List<String> suffixes = const ['.sql'],
  })  : _locations = locations,
        _loader = loader,
        _namingStrategy = namingStrategy,
        _splitter = splitter,
        _encoding = encoding,
        _validateNaming = validateNaming,
        _suffixes = suffixes;

  @override
  String getName() => 'file';

  bool _hasSuffix(String name) =>
      _suffixes.any((suffix) => name.toLowerCase().endsWith(suffix.toLowerCase()));

  bool _looksLikeMigration(String name) {
    final base = name.replaceAll('\\', '/').split('/').last;
    if (base.length < 2) return false;
    if (!'VRUB'.contains(base[0].toUpperCase())) return false;
    return RegExp(r'[0-9_]').hasMatch(base[1]);
  }

  Future<String> _read(String location, String name) async {
    final encoding = _encoding.trim().toLowerCase().replaceAll('_', '-');
    if (encoding == 'utf-8' || encoding == 'utf8') {
      return _loader.read(location, name);
    }

    final bytes = await _loader.readBytes(location, name);
    return switch (encoding) {
      'latin1' || 'iso-8859-1' => latin1.decode(bytes),
      'ascii' => ascii.decode(bytes),
      _ => throw MigrationException('Unsupported migration encoding "$_encoding"'),
    };
  }

  @override
  Future<List<Migration>> resolve() async {
    final migrations = <Migration>[];

    for (final location in _locations) {
      if (!_loader.supports(location)) continue;

      final names = await _loader.list(location);
      for (final name in names) {
        final isMigration = _namingStrategy.isMigration(name);

        if (_validateNaming && _hasSuffix(name) && _looksLikeMigration(name) && !isMigration) {
          throw MigrationException(
            'Migration-like file "$name" in "$location" does not follow the naming convention',
          );
        }

        if (!isMigration) continue;

        final type = _namingStrategy.parseType(name);
        final description = _namingStrategy.parseDescription(name);
        final version = type == MigrationType.repeatable
            ? MigrationVersion(const [0], description)
            : _namingStrategy.parseVersion(name);

        if (version == null) {
          if (_validateNaming) {
            throw MigrationException('Cannot parse a version from migration "$name"');
          }
          continue;
        }

        final content = await _read(location, name);
        migrations.add(
          SqlMigration(
            version,
            _splitter.split(content),
            type: type,
          ),
        );
      }
    }

    return migrations;
  }
}
