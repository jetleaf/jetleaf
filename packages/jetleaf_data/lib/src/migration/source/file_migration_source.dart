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

import '../../exception/migration_exception.dart';
import '../naming/migration_naming_strategy.dart';
import '../resource/migration_resource_loader.dart';
import './migration_source.dart';
import '../core/migration.dart';
import '../core/migration_models.dart';
import '../core/migration_version.dart';
import '../sql/sql_statement_splitter.dart';

/// {@template jetleaf_data_migration_source_file_migration_source}
/// A [MigrationSource] that discovers SQL migration scripts in configured
/// resource locations.
///
/// It is the file-backed source the migration initializer always registers,
/// built from `jetleaf.data.migration.locations`, the active
/// [MigrationResourceLoader] and [MigrationNamingStrategy]. For each supported
/// location it lists the resources, keeps the names the naming strategy
/// recognises, reads and decodes their content, splits it into statements and
/// wraps the result in a [SqlMigration].
///
/// Locations the loader does not [MigrationResourceLoader.supports] are
/// skipped silently, so one configuration can list paths that only exist in
/// some deployments.
///
/// ### Behavior
/// - Files are visited in location order, then in the order the loader lists
///   them.
/// - Only names the naming strategy recognises as migrations are loaded.
/// - With `validateNaming` enabled, a file with a known suffix that looks like
///   a migration but is not recognised throws a [MigrationException] instead
///   of being skipped.
/// - A recognised file whose version cannot be parsed is skipped, or throws
///   when `validateNaming` is enabled.
/// - Repeatable migrations get version `0` plus their parsed description,
///   because they have no numeric version.
///
/// ### Example
/// ```dart
/// Future<List<Migration>> load(
///   MigrationResourceLoader loader,
///   MigrationNamingStrategy namingStrategy,
/// ) {
///   return FileMigrationSource(
///     locations: ['migrations'],
///     loader: loader,
///     namingStrategy: namingStrategy,
///   ).resolve();
/// }
/// ```
///
/// ### See Also
/// - [MigrationSource]
/// - [SqlMigration]
/// - [MigrationResourceLoader]
/// - [MigrationNamingStrategy]
/// - [SqlStatementSplitter]
/// {@endtemplate}
final class FileMigrationSource implements MigrationSource {
  /// {@template jetleaf_data_migration_source_file_migration_source_class}
  /// Reflective [Class] handle for [FileMigrationSource].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the owning package instead of relying on `dart:mirrors`. The pod
  /// registry uses the handle to look the source up and compare it by type, so
  /// an application can register or inject it as a `MigrationSource` without
  /// reflection.
  /// {@endtemplate}
  static final Class<FileMigrationSource> CLASS = Class<FileMigrationSource>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_source_file_migration_source_locations}
  /// The resource locations scanned by [resolve], in order.
  ///
  /// Each entry is passed to [MigrationResourceLoader.supports] and, when
  /// supported, to [MigrationResourceLoader.list]. The list is kept as given;
  /// configure it through `jetleaf.data.migration.locations`.
  /// {@endtemplate}
  final List<String> _locations;

  /// {@template jetleaf_data_migration_source_file_migration_source_loader}
  /// The loader that lists and reads the resources under each location.
  ///
  /// It decides which locations this source can handle
  /// ([MigrationResourceLoader.supports]), enumerates their names
  /// ([MigrationResourceLoader.list]) and produces the text or bytes of each
  /// file ([MigrationResourceLoader.read] and
  /// [MigrationResourceLoader.readBytes]). A filesystem loader is the default;
  /// asset or classpath loaders can be registered as pods.
  /// {@endtemplate}
  final MigrationResourceLoader _loader;

  /// {@template jetleaf_data_migration_source_file_migration_source_naming_strategy}
  /// Interprets file names as migration type, version and description.
  ///
  /// [resolve] asks it first whether a name is a migration
  /// ([MigrationNamingStrategy.isMigration]) and then parses the type, version
  /// and description from accepted names. Prefixes, separator and suffixes come
  /// from `jetleaf.data.migration.*`.
  /// {@endtemplate}
  final MigrationNamingStrategy _namingStrategy;

  /// {@template jetleaf_data_migration_source_file_migration_source_splitter}
  /// Splits the content of each file into executable statements.
  ///
  /// The splitter is fed the decoded script and its output becomes the
  /// statements of the [SqlMigration]. Defaults to a stateless
  /// [SqlStatementSplitter], which understands comments, quoted identifiers and
  /// dollar-quoted bodies.
  /// {@endtemplate}
  final SqlStatementSplitter _splitter;

  /// {@template jetleaf_data_migration_source_file_migration_source_encoding}
  /// The text encoding of the scripts, as configured.
  ///
  /// It is normalized when a file is read (trimmed, lowercased, `_` turned into
  /// `-`). UTF-8 is read as text through [MigrationResourceLoader.read];
  /// Latin-1 and ASCII are decoded from bytes. Any other value fails with a
  /// [MigrationException] when a file is actually read.
  /// {@endtemplate}
  final String _encoding;

  /// {@template jetleaf_data_migration_source_file_migration_source_validate_naming}
  /// Whether naming violations are reported as errors.
  ///
  /// When `true`, [resolve] throws a [MigrationException] for a migration-like
  /// file whose name the strategy does not recognise, or for a recognised file
  /// whose version cannot be parsed. When `false`, such files are skipped.
  /// Defaults to `false`.
  /// {@endtemplate}
  final bool _validateNaming;

  /// {@template jetleaf_data_migration_source_file_migration_source_suffixes}
  /// The file suffixes treated as migration candidates during validation.
  ///
  /// The match is case-insensitive and defaults to `['.sql']`. The suffixes
  /// only matter when [_validateNaming] is `true`: they keep unrelated files
  /// from being reported as mistyped migrations.
  /// {@endtemplate}
  final List<String> _suffixes;

  /// {@template jetleaf_data_migration_source_file_migration_source_constructor}
  /// Creates a file source.
  ///
  /// ### Parameters
  /// - [locations]: resource locations to scan, in order. Locations the
  ///   loader does not support are ignored.
  /// - [loader]: reads and lists the resources; see
  ///   [MigrationResourceLoader].
  /// - [namingStrategy]: interprets file names; see
  ///   [MigrationNamingStrategy].
  /// - [splitter]: splits scripts into statements; defaults to
  ///   [SqlStatementSplitter].
  /// - [encoding]: text encoding of the scripts, default `utf-8`. UTF-8 is
  ///   read as text; `latin1`/`iso-8859-1` and `ascii` are decoded from bytes;
  ///   any other value fails when a file is read.
  /// - [validateNaming]: when `true`, a file with a known suffix that looks
  ///   like a migration but is not recognised throws a [MigrationException]
  ///   instead of being skipped. Defaults to `false`.
  /// - [suffixes]: file suffixes considered migration candidates during
  ///   validation, default `['.sql']`.
  ///
  /// The constructor is `const`, so a source with const arguments can be a
  /// compile-time constant. See [FileMigrationSource] for how the arguments
  /// drive discovery.
  /// {@endtemplate}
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

  /// {@template jetleaf_data_migration_source_file_migration_source_has_suffix}
  /// Returns `true` if [name] ends with one of [_suffixes].
  ///
  /// Both the name and each configured suffix are lowercased before the test,
  /// so `.SQL` matches a configured `.sql`. It is a guard used by [resolve]
  /// during validation: a name without a known suffix is never treated as a
  /// mistyped migration.
  ///
  /// ### Parameters
  /// - [name]: the resource name, possibly including a path.
  ///
  /// ### Returns
  /// `true` when any configured suffix matches, otherwise `false`. An empty
  /// suffix list always returns `false`.
  /// {@endtemplate}
  bool _hasSuffix(String name) =>
      _suffixes.any((suffix) => name.toLowerCase().endsWith(suffix.toLowerCase()));

  /// {@template jetleaf_data_migration_source_file_migration_source_looks_like_migration}
  /// Heuristically decides whether [name] looks like a migration file.
  ///
  /// Only the base name is considered: the path is stripped (treating `\` as a
  /// separator) and the remainder must have at least two characters, start
  /// with one of `V`, `R`, `U` or `B` (case-insensitive), and continue with a
  /// digit or `_`.
  ///
  /// It is a validation hint, consulted only when [_validateNaming] is `true`
  /// and the name has a configured suffix. It tells a mistyped migration apart
  /// from an unrelated file, so only the former is reported as an error.
  ///
  /// ### Parameters
  /// - [name]: the resource name, possibly including a path.
  ///
  /// ### Returns
  /// `true` for a name shaped like a migration prefix followed by a version or
  /// separator, otherwise `false`.
  /// {@endtemplate}
  bool _looksLikeMigration(String name) {
    final base = name.replaceAll('\\', '/').split('/').last;
    if (base.length < 2) return false;
    if (!'VRUB'.contains(base[0].toUpperCase())) return false;
    return RegExp(r'[0-9_]').hasMatch(base[1]);
  }

  /// {@template jetleaf_data_migration_source_file_migration_source_read}
  /// Reads [name] from [location] and decodes it with [_encoding].
  ///
  /// The encoding is normalized first: trimmed, lowercased, and `_` replaced by
  /// `-`. `utf-8` and `utf8` are read directly as text through
  /// [MigrationResourceLoader.read]; every other encoding is decoded from the
  /// bytes returned by [MigrationResourceLoader.readBytes]. Latin-1
  /// (`latin1`/`iso-8859-1`) and ASCII are the only byte encodings supported.
  ///
  /// ### Parameters
  /// - [location]: a location accepted by the loader.
  /// - [name]: a resource name returned by [MigrationResourceLoader.list] for
  ///   that location.
  ///
  /// ### Returns
  /// The decoded script text, ready to be split into statements.
  ///
  /// ### Throws
  /// [MigrationException] for an encoding other than UTF-8, Latin-1
  /// (`iso-8859-1`) or ASCII; the message quotes the original configured value.
  /// Errors from the loader propagate unchanged.
  /// {@endtemplate}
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
          throw MigrationException('Migration-like file "$name" in "$location" does not follow the naming convention');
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