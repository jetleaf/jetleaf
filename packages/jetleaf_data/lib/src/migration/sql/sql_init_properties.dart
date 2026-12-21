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

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_sql_init_mode}
/// Chooses when the SQL initialization scripts (`schema.sql`, `data.sql`) run
/// against a database.
///
/// SQL initialization is the bootstrap step that executes a schema script set
/// and then a data script set right after migrations. This enum is the second
/// gate in [SqlInitProperties.shouldRun]: initialization happens only when
/// [SqlInitProperties.enabled] is `true` *and* the mode admits the target
/// dialect. [SqlInitRunner] checks the gate once, before it touches any script,
/// so a disabled or non-matching mode is a silent no-op rather than an error.
///
/// A configured string becomes a value through [parse]; `off` is accepted
/// there as an alias for [never].
///
/// ### See Also
/// - [SqlInitProperties]
/// - [SqlInitRunner]
/// {@endtemplate}
enum SqlInitMode {
  /// {@template sql_init_mode_always}
  /// Runs the scripts for every dialect.
  ///
  /// This is the default: [SqlInitProperties.mode] starts at this value. Use
  /// it when the application database's schema is managed by the scripts
  /// themselves, for example a small service whose `schema.sql` is the source
  /// of truth.
  ///
  /// Only [SqlInitProperties.enabled] can veto this value; the dialect name is
  /// not inspected.
  /// {@endtemplate}
  always,

  /// {@template sql_init_mode_embedded}
  /// Runs the scripts only when the dialect is listed in
  /// [SqlInitProperties.embeddedDatabases].
  ///
  /// The dialect's canonical name is lowercased and looked up in that list
  /// with an exact match, so `SQLite` matches the default entry `sqlite`, but a
  /// name with surrounding whitespace would not. Use it for in-memory or
  /// file-backed development databases that should be seeded while a
  /// production database is left to the migration system.
  ///
  /// When the dialect is not listed, [SqlInitProperties.shouldRun] returns
  /// `false` and the runner does nothing.
  /// {@endtemplate}
  embedded,

  /// {@template sql_init_mode_never}
  /// Skips the scripts entirely.
  ///
  /// [SqlInitProperties.shouldRun] returns `false` in this mode regardless of
  /// [SqlInitProperties.enabled] or the dialect name. Use it to switch
  /// initialization off from configuration without removing the locations.
  ///
  /// [parse] also produces this value for the string `off`.
  /// {@endtemplate}
  never;

  /// {@template sql_init_mode_parse}
  /// Parses a configured mode name into a [SqlInitMode].
  ///
  /// Configuration binding stores the mode as a string, so this is the
  /// conversion applied before [SqlInitProperties.shouldRun] consults it. The
  /// value is trimmed and lowercased before matching, so `Always` and
  /// ` EMBEDDED ` are accepted, and `off` is an alias for [never].
  ///
  /// ### Parameters
  /// - [value]: the raw configuration string.
  ///
  /// ### Returns
  /// The matching mode: [always], [embedded] or [never].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [value] is not `always`, `embedded`, `never` or
  /// `off` after trimming and lowercasing.
  ///
  /// ### Example
  /// ```dart
  /// SqlInitMode.parse('off'); // SqlInitMode.never
  /// SqlInitMode.parse('Always'); // SqlInitMode.always
  /// ```
  /// {@endtemplate}
  static SqlInitMode parse(String value) => switch (value.trim().toLowerCase()) {
        'always' => SqlInitMode.always,
        'embedded' => SqlInitMode.embedded,
        'never' || 'off' => SqlInitMode.never,
        _ => throw IllegalArgumentException('Unsupported sql.init mode "$value"'),
      };
}

/// {@template jetleaf_sql_init_properties}
/// Configuration for the SQL initialization phase, bound from the
/// `jetleaf.data.sql.init` prefix.
///
/// Initialization executes one schema script set and then one data script
/// set, so data scripts can rely on the schema created just before them. Each
/// location is a resource path resolved by a [MigrationResourceLoader]; a
/// location the loader does not support is skipped. [SqlInitRunner] consults
/// [shouldRun] first, so [enabled] and [mode] decide whether anything happens
/// at all.
///
/// The class carries `@ConfigurationProperty`, and each public field is bound
/// from the matching kebab-case key (`schema-locations`, `continue-on-error`,
/// ...). Every field has a default, so an application only declares the keys
/// it wants to change.
///
/// ### Usage Example
/// ```yaml
/// jetleaf:
///   data:
///     sql:
///       init:
///         mode: always
///         schema-locations: [db/init/schema.sql]
///         data-locations: [db/init/data.sql]
/// ```
///
/// ### See Also
/// - [SqlInitMode]
/// - [SqlInitRunner]
/// {@endtemplate}
@ConfigurationProperty(prefix: SqlInitProperties.PREFIX)
final class SqlInitProperties {
  /// {@template sql_init_properties_class}
  /// Reflective [Class] handle for [SqlInitProperties].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry, so `Class<T>()`
  /// comparisons and lookups work without mirrors. The migration initializer
  /// uses it to resolve the properties pod, falling back to a default instance
  /// when none is registered, before it runs [SqlInitRunner].
  ///
  /// It holds no instance state; it is a `static final` constant for this
  /// type.
  /// {@endtemplate}
  static final Class<SqlInitProperties> CLASS = Class<SqlInitProperties>(null, PackageNames.DATA);

  /// {@template sql_init_properties_prefix}
  /// The configuration prefix that binds the fields of this class.
  ///
  /// `@ConfigurationProperty` registers the prefix `jetleaf.data.sql.init`,
  /// and each public field is bound from the matching kebab-case key, for
  /// example [continueOnError] from `continue-on-error` and [schemaLocations]
  /// from `schema-locations`.
  ///
  /// It is a constant so the annotation and any programmatic binding use the
  /// same string.
  /// {@endtemplate}
  static const String PREFIX = 'jetleaf.data.sql.init';

  /// {@template sql_init_properties_enabled}
  /// Whether initialization is considered at all.
  ///
  /// Defaults to `true`. This is the master switch: when it is `false`,
  /// [shouldRun] returns `false` even for [SqlInitMode.always], while [mode]
  /// selects which dialects apply.
  ///
  /// Bound from `enabled`. The migration initializer also checks it before
  /// constructing a runner, so no script is even located when it is off.
  /// {@endtemplate}
  bool enabled = true;

  /// {@template sql_init_properties_mode}
  /// The dialect gate applied by [shouldRun].
  ///
  /// Defaults to [SqlInitMode.always]. It is consulted only after [enabled];
  /// see [SqlInitMode] for the meaning of each value and
  /// [SqlInitMode.parse] for how a configured string becomes one.
  ///
  /// Bound from `mode`.
  /// {@endtemplate}
  SqlInitMode mode = SqlInitMode.always;

  /// {@template sql_init_properties_schema_locations}
  /// Resource paths of the schema scripts, executed before [dataLocations].
  ///
  /// Defaults to `['schema.sql']`. Each entry is a loader location plus a file
  /// name (see [SqlInitRunner]); it may be a package-relative asset path or a
  /// scheme understood by the [MigrationResourceLoader], or be a plain
  /// relative or absolute path. Entries whose location the loader does not
  /// support are skipped silently, so one configuration can list paths that
  /// only exist in some deployments.
  ///
  /// Bound from `schema-locations`.
  /// {@endtemplate}
  List<String> schemaLocations = const ['schema.sql'];

  /// {@template sql_init_properties_data_locations}
  /// Resource paths of the data scripts, executed after [schemaLocations].
  ///
  /// Defaults to `['data.sql']`. Paths follow the same scheme and skipping
  /// rules as [schemaLocations]; because they run second, they can rely on the
  /// schema created by the schema scripts.
  ///
  /// Bound from `data-locations`.
  /// {@endtemplate}
  List<String> dataLocations = const ['data.sql'];

  /// {@template sql_init_properties_separator}
  /// The statement separator configured for scripts.
  ///
  /// Defaults to `';'`. [SqlStatementSplitter] always splits on `;` and does
  /// not read this value, so today it only affects a custom splitter or a
  /// runner that honors it. It is kept for configuration compatibility.
  ///
  /// Bound from `separator`.
  /// {@endtemplate}
  String separator = ';';

  /// {@template sql_init_properties_encoding}
  /// The character encoding used to read scripts.
  ///
  /// Defaults to `'utf-8'`. The runner normalizes the value by trimming,
  /// lowercasing and turning `_` into `-`, then recognizes:
  ///
  /// | Value | Decoder |
  /// | --- | --- |
  /// | `utf-8`, `utf8` | read as text by the loader |
  /// | `latin1`, `iso-8859-1` | `latin1` over the raw bytes |
  /// | `ascii` | `ascii` over the raw bytes |
  ///
  /// Any other value makes the runner throw [IllegalArgumentException] when it reads a
  /// script, after the schema and data locations have been resolved.
  ///
  /// Bound from `encoding`.
  /// {@endtemplate}
  String encoding = 'utf-8';

  /// {@template sql_init_properties_continue_on_error}
  /// Whether a failing statement is ignored instead of aborting the run.
  ///
  /// Defaults to `false`, which rethrows the first error from
  /// [DatabaseClient.execute] and stops the remaining statements and scripts.
  /// When `true`, each failure is swallowed and execution continues with the
  /// next statement.
  ///
  /// The runner catches every `Object`, so this also suppresses `Error`s, not
  /// only `Exception`s.
  ///
  /// Bound from `continue-on-error`.
  /// {@endtemplate}
  bool continueOnError = false;

  /// {@template sql_init_properties_platform}
  /// Optional platform name used to prefer a platform-specific script.
  ///
  /// When set, the runner tries `<name>-<platform>.sql` before the plain
  /// `<name>.sql` for each location, for example `schema-postgresql.sql`
  /// before `schema.sql`. If both exist, both are executed. Defaults to
  /// `null`, which disables the variant lookup.
  ///
  /// Bound from `platform`.
  /// {@endtemplate}
  String? platform;

  /// {@template sql_init_properties_embedded_databases}
  /// Dialect names that count as embedded for [SqlInitMode.embedded].
  ///
  /// Defaults to `['sqlite', 'h2', 'hsqldb', 'derby']`. [shouldRun] compares
  /// the lowercased dialect name against these entries with an exact match, so
  /// entries should be written in lowercase and without whitespace.
  ///
  /// Bound from `embedded-databases`.
  /// {@endtemplate}
  List<String> embeddedDatabases = const ['sqlite', 'h2', 'hsqldb', 'derby'];

  /// {@template sql_init_properties_constructor}
  /// Creates properties with the defaults documented on each field.
  ///
  /// The result enables initialization in [SqlInitMode.always] mode for the
  /// conventional `schema.sql` and `data.sql` resources, read as UTF-8. In
  /// practice the framework creates one through dependency injection, then the
  /// configuration system overwrites the fields from the bound keys.
  /// {@endtemplate}
  SqlInitProperties();

  /// {@template sql_init_properties_should_run}
  /// Decides whether the initialization scripts should run for [dialectName].
  ///
  /// The checks are applied in order: [enabled] first, then [mode]. For
  /// [SqlInitMode.embedded] the lowercased [dialectName] is looked up in
  /// [embeddedDatabases].
  ///
  /// ### Parameters
  /// - [dialectName]: the target dialect's canonical name, as returned by
  ///   `DatabaseDialect.getName()`; it is matched case-insensitively against
  ///   [embeddedDatabases] (the name is lowercased, the entries are not).
  ///
  /// ### Returns
  /// `false` when [enabled] is `false` or [mode] is [SqlInitMode.never].
  /// Otherwise `true` for [SqlInitMode.always], or whether
  /// [embeddedDatabases] contains the lowercased [dialectName] for
  /// [SqlInitMode.embedded].
  ///
  /// ### Example
  /// ```dart
  /// final properties = SqlInitProperties()..mode = SqlInitMode.embedded;
  /// properties.shouldRun('SQLite'); // true
  /// properties.shouldRun('postgresql'); // false
  /// ```
  /// {@endtemplate}
  bool shouldRun(String dialectName) {
    if (!enabled || mode == SqlInitMode.never) return false;
    if (mode == SqlInitMode.embedded) {
      return embeddedDatabases.contains(dialectName.toLowerCase());
    }
    return true;
  }
}