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

import '../../dialect/database_dialect.dart';
import '../../driver/database_client.dart';
import '../resource/migration_resource_loader.dart';
import 'sql_statement_splitter.dart';
import 'sql_init_properties.dart';

/// {@template jetleaf_sql_init_runner}
/// Executes `schema.sql`/`data.sql` scripts against a [DatabaseClient].
///
/// Runs after migrations, so data scripts can rely on the final schema.
/// Statements are split with [SqlStatementSplitter]; failures stop the run
/// unless `continue-on-error` is enabled.
/// {@endtemplate}
abstract interface class SqlInitRunner {
  /// Reflective [Class] handle for [SqlInitRunner].
  static final Class<SqlInitRunner> CLASS = Class<SqlInitRunner>(null, PackageNames.DATA);

  /// Creates the default runner.
  factory SqlInitRunner({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationResourceLoader loader,
    required SqlInitProperties properties,
    SqlStatementSplitter splitter,
  }) = DefaultSqlInitRunner;

  /// Runs the configured scripts.
  Future<void> run();
}

/// {@template jetleaf_default_sql_init_runner}
/// Default [SqlInitRunner].
/// {@endtemplate}
final class DefaultSqlInitRunner implements SqlInitRunner {
  /// Reflective [Class] handle for [DefaultSqlInitRunner].
  static final Class<DefaultSqlInitRunner> CLASS = Class<DefaultSqlInitRunner>(null, PackageNames.DATA);

  final DatabaseClient _client;
  final DatabaseDialect _dialect;
  final MigrationResourceLoader _loader;
  final SqlInitProperties _properties;
  final SqlStatementSplitter _splitter;

  /// {@macro jetleaf_default_sql_init_runner}
  const DefaultSqlInitRunner({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationResourceLoader loader,
    required SqlInitProperties properties,
    SqlStatementSplitter splitter = const SqlStatementSplitter(),
  })  : _client = client,
        _dialect = dialect,
        _loader = loader,
        _properties = properties,
        _splitter = splitter;

  @override
  Future<void> run() async {
    if (!_properties.shouldRun(_dialect.getName())) return;

    for (final path in _properties.schemaLocations) {
      await _runPath(path);
    }
    for (final path in _properties.dataLocations) {
      await _runPath(path);
    }
  }

  Future<void> _runPath(String path) async {
    final (:location, :name) = _splitPath(path);

    if (!_loader.supports(location)) return;

    final names = await _loader.list(location);
    final candidates = <String>[
      if (_properties.platform != null) _platformVariant(name, _properties.platform!),
      name,
    ];

    for (final candidate in candidates) {
      if (!names.contains(candidate)) continue;

      final content = await _read(location, candidate);
      for (final statement in _splitter.split(content)) {
        try {
          await _client.execute(statement);
        } on Object {
          if (!_properties.continueOnError) rethrow;
        }
      }
    }
  }

  String _platformVariant(String name, String platform) {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '$name-$platform' : '${name.substring(0, dot)}-$platform${name.substring(dot)}';
  }

  ({String location, String name}) _splitPath(String path) {
    final match = RegExp(r'^(classpath:|asset:)?(.*)$').firstMatch(path)!;
    final scheme = match.group(1) ?? '';
    final rest = match.group(2)!;
    final slash = rest.lastIndexOf('/');

    if (slash < 0) {
      return (location: scheme.isEmpty ? '.' : scheme, name: rest);
    }

    return (location: '$scheme${rest.substring(0, slash)}', name: rest.substring(slash + 1));
  }

  Future<String> _read(String location, String name) async {
    final encoding = _properties.encoding.trim().toLowerCase().replaceAll('_', '-');
    if (encoding == 'utf-8' || encoding == 'utf8') {
      return _loader.read(location, name);
    }

    final bytes = await _loader.readBytes(location, name);
    return switch (encoding) {
      'latin1' || 'iso-8859-1' => latin1.decode(bytes),
      'ascii' => ascii.decode(bytes),
      _ => throw ArgumentError('Unsupported sql.init encoding "${_properties.encoding}"'),
    };
  }
}
