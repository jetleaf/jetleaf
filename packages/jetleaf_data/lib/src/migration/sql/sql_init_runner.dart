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

import '../../dialect/base/database_dialect.dart';
import '../../driver/client/database_client.dart';
import '../resource/migration_resource_loader.dart';
import './sql_statement_splitter.dart';
import './sql_init_properties.dart';

/// {@template jetleaf_sql_init_runner}
/// Executes the SQL initialization scripts against a [DatabaseClient].
///
/// A runner reads [SqlInitProperties.schemaLocations] first and
/// [SqlInitProperties.dataLocations] second, splits each script with
/// [SqlStatementSplitter], and executes the statements in order. It runs after
/// migrations, so data scripts can rely on the final schema.
///
/// The runner is a no-op when [SqlInitProperties.shouldRun] returns `false`
/// for the dialect, which is the normal case for an application that has not
/// enabled initialization. Otherwise a statement failure aborts the run unless
/// [SqlInitProperties.continueOnError] is set.
///
/// [DefaultSqlInitRunner] is the only implementation shipped with the package;
/// depend on this interface when you need to substitute a runner.
///
/// ### See Also
/// - [SqlInitProperties]
/// - [SqlStatementSplitter]
/// - [DefaultSqlInitRunner]
/// {@endtemplate}
abstract interface class SqlInitRunner {
  /// {@template sql_init_runner_class}
  /// Reflective [Class] handle for [SqlInitRunner].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the interface in the materialized runtime registry, so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// It holds no instance state; it is a `static final` constant for this
  /// type.
  /// {@endtemplate}
  static final Class<SqlInitRunner> CLASS = Class<SqlInitRunner>(null, PackageNames.DATA);

  /// {@template sql_init_runner_factory}
  /// Creates a runner for [client], [dialect], [loader] and [properties].
  ///
  /// This is a redirecting factory: it returns a [DefaultSqlInitRunner], the
  /// only implementation in the package, so callers get the standard
  /// schema-then-data behaviour without naming the concrete type. The
  /// migration initializer builds one after migrations finish, reusing the
  /// same client, dialect and loader as the migration run.
  ///
  /// ### Parameters
  /// - [client]: executes the split statements.
  /// - [dialect]: supplies the name checked by [SqlInitProperties.shouldRun].
  /// - [loader]: resolves, lists and reads the scripts.
  /// - [properties]: the configuration, including locations and error policy.
  /// - [splitter]: splits scripts into statements; it defaults to the target
  ///   constructor's default, `const SqlStatementSplitter()`.
  /// {@endtemplate}
  factory SqlInitRunner({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationResourceLoader loader,
    required SqlInitProperties properties,
    SqlStatementSplitter splitter,
  }) = DefaultSqlInitRunner;

  /// {@template sql_init_runner_run}
  /// Runs the configured scripts.
  ///
  /// Executes every schema location, then every data location, in list order.
  /// Returns a [Future] that completes after all of them have run, or after the
  /// first failure when [SqlInitProperties.continueOnError] is `false`. It
  /// completes immediately when [SqlInitProperties.shouldRun] rejects the
  /// dialect.
  ///
  /// ### Throws
  /// The first error raised by the database client when
  /// [SqlInitProperties.continueOnError] is `false`. A read or encoding error
  /// from the loader surfaces the same way.
  ///
  /// ### Example
  /// ```dart
  /// final runner = SqlInitRunner(
  ///   client: client,
  ///   dialect: dialect,
  ///   loader: loader,
  ///   properties: SqlInitProperties(),
  /// );
  /// await runner.run();
  /// ```
  /// {@endtemplate}
  Future<void> run();
}

/// {@template jetleaf_default_sql_init_runner}
/// The default [SqlInitRunner], reading scripts through a
/// [MigrationResourceLoader] and executing them on a [DatabaseClient].
///
/// For each configured path it splits the location and name, skips locations
/// the loader does not support, lists the available names, and tries the
/// platform variant before the plain name. Every matching script is read with
/// the configured encoding, split into statements, and executed in order.
///
/// The class holds only its collaborators, so it is cheap to build per run.
/// {@endtemplate}
final class DefaultSqlInitRunner implements SqlInitRunner {
  /// {@template default_sql_init_runner_class}
  /// Reflective [Class] handle for [DefaultSqlInitRunner].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry, so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// It holds no instance state; it is a `static final` constant for this
  /// type.
  /// {@endtemplate}
  static final Class<DefaultSqlInitRunner> CLASS = Class<DefaultSqlInitRunner>(null, PackageNames.DATA);

  /// {@template default_sql_init_runner_client}
  /// The client that executes the split statements.
  ///
  /// Each statement is passed to [DatabaseClient.execute] with no bind
  /// parameters, so the scripts must be self-contained SQL.
  /// {@endtemplate}
  final DatabaseClient _client;
  /// {@template default_sql_init_runner_dialect}
  /// The dialect whose name gates the run through
  /// [SqlInitProperties.shouldRun].
  ///
  /// Only [DatabaseDialect.getName] is read; the runner does not render SQL
  /// with the dialect.
  /// {@endtemplate}
  final DatabaseDialect _dialect;
  /// {@template default_sql_init_runner_loader}
  /// The loader that resolves, lists and reads scripts.
  ///
  /// [MigrationResourceLoader.supports] filters locations,
  /// [MigrationResourceLoader.list] provides the names that actually exist,
  /// and [MigrationResourceLoader.read] or [MigrationResourceLoader.readBytes]
  /// fetches the content.
  /// {@endtemplate}
  final MigrationResourceLoader _loader;
  /// {@template default_sql_init_runner_properties}
  /// The configuration: locations, encoding, platform and error policy.
  ///
  /// It is read on every step rather than copied, so changing the properties
  /// before [SqlInitRunner.run] changes the behaviour.
  /// {@endtemplate}
  final SqlInitProperties _properties;
  /// {@template default_sql_init_runner_splitter}
  /// The splitter that turns each script into individual statements.
  ///
  /// Defaults to `const SqlStatementSplitter()`, which is stateless and
  /// therefore safe to share.
  /// {@endtemplate}
  final SqlStatementSplitter _splitter;

  /// {@template default_sql_init_runner_constructor}
  /// Creates a runner.
  ///
  /// All collaborators are stored as-is; nothing is validated or copied.
  ///
  /// ### Parameters
  /// - [client]: executes the statements.
  /// - [dialect]: supplies the dialect name checked before any script runs.
  /// - [loader]: resolves and reads scripts.
  /// - [properties]: the configuration.
  /// - [splitter]: statement splitter; defaults to
  ///   `const SqlStatementSplitter()`.
  /// {@endtemplate}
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

  /// {@template default_sql_init_runner_run_path}
  /// Runs the script named by [path] in every candidate form.
  ///
  /// The path is split into a loader location and a file name by [_splitPath].
  /// Unsupported locations are skipped silently, which lets one configuration
  /// list paths for several loaders. For a supported location the available
  /// names are listed, and the platform variant (when
  /// [SqlInitProperties.platform] is set) is tried before the plain name;
  /// names absent from the listing are skipped.
  ///
  /// Each matching script is read by [_read], split, and its statements
  /// executed in order. A statement error is rethrown unless
  /// [SqlInitProperties.continueOnError] is set. Because the candidates are
  /// independent, both the platform variant and the plain file run when both
  /// exist.
  ///
  /// ### Parameters
  /// - [path]: a configured location and name, such as `db/init/schema.sql`.
  /// {@endtemplate}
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

  /// {@template default_sql_init_runner_platform_variant}
  /// Builds the platform-specific file name for [name].
  ///
  /// The platform suffix is inserted before the last dot, so `schema.sql`
  /// becomes `schema-postgresql.sql`. A name without an extension becomes
  /// `<name>-<platform>`. Only the last dot counts: `a.b.sql` becomes
  /// `a.b-postgresql.sql`.
  ///
  /// ### Parameters
  /// - [name]: the plain script name.
  /// - [platform]: the configured platform, for example `postgresql`.
  ///
  /// ### Returns
  /// The variant name; it is not checked for existence here, the listing in
  /// [_runPath] does that.
  /// {@endtemplate}
  String _platformVariant(String name, String platform) {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '$name-$platform' : '${name.substring(0, dot)}-$platform${name.substring(dot)}';
  }

  /// {@template default_sql_init_runner_split_path}
  /// Splits [path] into a loader location and a file name.
  ///
  /// When the path contains no `/`, the location is `.` and the whole path is
  /// the name. Otherwise the location is everything up to the last `/` and the
  /// name is the segment after it.
  ///
  /// ### Parameters
  /// - [path]: the configured path.
  ///
  /// ### Returns
  /// A record with the resolved location and the bare file name.
  ///
  /// ### Example
  /// ```text
  /// db/schema.sql -> (location: db, name: schema.sql)
  /// schema.sql    -> (location: ., name: schema.sql)
  /// ```
  /// {@endtemplate}
  ({String location, String name}) _splitPath(String path) {
    final slash = path.lastIndexOf('/');
    if (slash < 0) {
      return (location: '.', name: path);
    }
    return (location: path.substring(0, slash), name: path.substring(slash + 1));
  }

  /// {@template default_sql_init_runner_read}
  /// Reads [name] under [location] with the configured encoding.
  ///
  /// `utf-8` and `utf8` use [MigrationResourceLoader.read] directly. Every
  /// other encoding reads the raw bytes with [MigrationResourceLoader.readBytes]
  /// and decodes them: `latin1`/`iso-8859-1` with [latin1] and `ascii` with
  /// [ascii].
  ///
  /// ### Parameters
  /// - [location]: the resource location.
  /// - [name]: the script file name under [location].
  ///
  /// ### Returns
  /// The decoded script text.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the configured encoding is not supported,
  /// or whatever the loader throws when the resource cannot be read.
  /// {@endtemplate}
  Future<String> _read(String location, String name) async {
    final encoding = _properties.encoding.trim().toLowerCase().replaceAll('_', '-');
    if (encoding == 'utf-8' || encoding == 'utf8') {
      return _loader.read(location, name);
    }

    final bytes = await _loader.readBytes(location, name);
    return switch (encoding) {
      'latin1' || 'iso-8859-1' => latin1.decode(bytes),
      'ascii' => ascii.decode(bytes),
      _ => throw IllegalArgumentException('Unsupported sql.init encoding "${_properties.encoding}"'),
    };
  }
}