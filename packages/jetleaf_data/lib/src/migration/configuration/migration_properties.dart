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

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart';

import '../core/migration_models.dart';

/// {@template jetleaf_data_migration_configuration_migration_properties_migration_properties}
/// Configuration for the migration subsystem.
///
/// It is a [ConfigurationProperty] class bound from
/// `jetleaf.data.migration.*`. Field names map to kebab-case keys, so
/// `baselineOnMigrate` is `jetleaf.data.migration.baseline-on-migrate` and
/// `ignoreMigrationPatterns` is `jetleaf.data.migration.ignore-migration-patterns`.
/// The field initializers are the defaults.
///
/// The initializer and every migration component read this object, so a
/// property set here affects discovery, naming, history, locking, validation,
/// generation and SQL initialization alike.
///
/// ### Example
/// ```yaml
/// jetleaf:
///   data:
///     migration:
///       enabled: true
///       mode: migrate
///       locations: [db/migration]
///       baseline-on-migrate: true
/// ```
///
/// ### See Also
/// - [MigrationMode] for the operation values.
/// - [DDL_AUTO_PROPERTY] for the legacy `ddl-auto` key.
/// {@endtemplate}
@ConfigurationProperty(prefix: MigrationProperties.PREFIX)
final class MigrationProperties with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_configuration_migration_properties_class}
  /// Reflective [Class] handle for [MigrationProperties].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// The initializer uses it to resolve the properties pod.
  ///
  /// ### See Also
  /// - [MigrationProperties]
  /// {@endtemplate}
  static final Class<MigrationProperties> CLASS = Class<MigrationProperties>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_configuration_migration_properties_prefix}
  /// Configuration prefix.
  ///
  /// Every property in this class is `jetleaf.data.migration.<kebab-case
  /// field name>`. It is also the value of the [ConfigurationProperty]
  /// annotation, so binding and documentation share one source.
  /// {@endtemplate}
  static const String PREFIX = 'jetleaf.data.migration';

  /// {@template jetleaf_data_migration_configuration_migration_properties_ddl_auto_property}
  /// Legacy `ddl-auto` property honored alongside [PREFIX].
  ///
  /// When the mode is `migrate` and this key is `generate`, the initializer
  /// switches the mode to [MigrationMode.generate] before running.
  /// {@endtemplate}
  static const String DDL_AUTO_PROPERTY = 'jetleaf.data.ddl-auto';

  /// {@template jetleaf_data_migration_configuration_migration_properties_default_table}
  /// Default history table/collection name.
  ///
  /// Used when [table] is not overridden. The history rows live here (and, for
  /// SQL, the lock table alongside it).
  /// {@endtemplate}
  static const String DEFAULT_TABLE = 'jetleaf_schema_migrations';

  /// {@template jetleaf_data_migration_configuration_migration_properties_enabled}
  /// Whether the migration subsystem is active.
  ///
  /// It is the master switch: when false, the initializer skips the run and
  /// marks it complete. [isEnabled] also requires a mode other than `none`.
  /// {@endtemplate}
  bool enabled = true;

  /// {@template jetleaf_data_migration_configuration_migration_properties_mode}
  /// Operation performed at startup.
  ///
  /// Selects what the strategy does: `migrate`, `validate`, `info`,
  /// `baseline`, `repair`, `clean`, `undo`, `generate` or `none`. `none` skips
  /// the run entirely, like [enabled] being false.
  ///
  /// ### See Also
  /// - [MigrationMode]
  /// {@endtemplate}
  MigrationMode mode = MigrationMode.migrate;

  /// {@template jetleaf_data_migration_configuration_migration_properties_locations}
  /// Locations scanned for SQL migrations (plain filesystem or package-relative
  /// asset paths, depending on the registered loaders).
  ///
  /// Searched in order by the loaders that support them. The filesystem loader
  /// accepts paths and `file:` URIs; package assets need an
  /// asset-aware loader. A missing location only fails when
  /// [failOnMissingLocations] is set.
  /// {@endtemplate}
  List<String> locations = const ['db/migration'];

  /// {@template jetleaf_data_migration_configuration_migration_properties_table}
  /// History table/collection name.
  ///
  /// Used for the history rows and, for SQL, the lock table. Document stores use
  /// it as the collection name. Defaults to [DEFAULT_TABLE].
  /// {@endtemplate}
  String table = DEFAULT_TABLE;

  /// {@template jetleaf_data_migration_configuration_migration_properties_schema}
  /// Schema that holds the history and lock tables (relational only).
  ///
  /// Qualifies the history and lock tables as `<schema>.<table>`. Document
  /// stores ignore it. Null means the connection's default schema.
  /// {@endtemplate}
  String? schema;

  /// {@template jetleaf_data_migration_configuration_migration_properties_placeholder_replacement}
  /// Whether `${...}` placeholders are resolved in migration scripts.
  ///
  /// When false, `${...}` text is left untouched. The replacer also sees
  /// environment properties and the [placeholders] map.
  /// {@endtemplate}
  bool placeholderReplacement = true;

  /// {@template jetleaf_data_migration_configuration_migration_properties_placeholder_prefix}
  /// Placeholder prefix.
  ///
  /// Change it together with [placeholderSuffix].
  /// {@endtemplate}
  String placeholderPrefix = r'${';

  /// {@template jetleaf_data_migration_configuration_migration_properties_placeholder_suffix}
  /// Placeholder suffix.
  ///
  /// Change it together with [placeholderPrefix].
  /// {@endtemplate}
  String placeholderSuffix = '}';

  /// {@template jetleaf_data_migration_configuration_migration_properties_ignore_migration_patterns}
  /// Patterns of known migration states to suppress during validation, for
  /// example `*:future`, `*:missing`, `versioned:*` or `1.*:missing`.
  ///
  /// Each pattern is a version glob and a state, separated by `:`.
  /// {@endtemplate}
  List<String> ignoreMigrationPatterns = const [];

  /// {@template jetleaf_data_migration_configuration_migration_properties_skip_executing_migrations}
  /// Resolves and validates migrations without applying them; useful for a
  /// dry check.
  /// {@endtemplate}
  bool skipExecutingMigrations = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_validate_migration_naming}
  /// When true, a migration-like file with an unparsable name is rejected
  /// instead of ignored.
  /// {@endtemplate}
  bool validateMigrationNaming = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_init_sqls}
  /// Statements executed once before migrations run, typically for session
  /// settings. They are not recorded in the history.
  /// {@endtemplate}
  List<String> initSqls = const [];

  /// {@template jetleaf_data_migration_configuration_migration_properties_encoding}
  /// Script encoding (`utf-8`, `latin1`, or `ascii`).
  ///
  /// Case-insensitive, with `_` normalized to `-`: `utf-8`/`utf8`,
  /// `latin1`/`iso-8859-1`, `ascii`. Anything else throws `MigrationException`
  /// when a script is read.
  /// {@endtemplate}
  String encoding = 'utf-8';

  /// {@template jetleaf_data_migration_configuration_migration_properties_clean_on_validation_error}
  /// When validation fails, cleans the schema history and continues instead
  /// of aborting.
  ///
  /// It is destructive, so keep it false outside development.
  /// {@endtemplate}
  bool cleanOnValidationError = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_skip_default_callbacks}
  /// Removes callbacks whose `isDefault()` is true from the callback list.
  /// {@endtemplate}
  bool skipDefaultCallbacks = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_mixed}
  /// When true, a migration runs in a transaction even if `isTransactional()`
  /// is false - given a transaction-managing run, a SQL client and a SQL
  /// dialect.
  /// {@endtemplate}
  bool mixed = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_dry_run_output}
  /// When set, the statements a dry run would execute are written to this
  /// file; when null they are only logged.
  /// {@endtemplate}
  String? dryRunOutput;

  /// {@template jetleaf_data_migration_configuration_migration_properties_baseline_on_migrate}
  /// On an empty history with existing migrations, records a baseline row
  /// instead of applying them.
  ///
  /// The row uses [baselineVersion] and [baselineDescription].
  /// {@endtemplate}
  bool baselineOnMigrate = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_baseline_version}
  /// Version recorded by a baseline.
  ///
  /// The version written by the baseline row.
  /// {@endtemplate}
  String baselineVersion = '1';

  /// {@template jetleaf_data_migration_configuration_migration_properties_baseline_description}
  /// Description recorded by a baseline.
  ///
  /// The description written by the baseline row.
  /// {@endtemplate}
  String baselineDescription = '<< Jetleaf Baseline >>';

  /// {@template jetleaf_data_migration_configuration_migration_properties_validate_on_migrate}
  /// Validate checksums, missing, and future migrations before migrating.
  ///
  /// Before applying, validates checksums and missing or future migrations,
  /// subject to [ignoreMissingMigrations] and [ignoreFutureMigrations].
  /// {@endtemplate}
  bool validateOnMigrate = true;

  /// {@template jetleaf_data_migration_configuration_migration_properties_out_of_order}
  /// Apply migrations whose version is lower than the newest applied one.
  ///
  /// Normally a migration with a lower version than the newest applied one is
  /// not applied; this allows it.
  /// {@endtemplate}
  bool outOfOrder = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_clean_disabled}
  /// Forbid `clean()` (recommended outside development).
  ///
  /// Guards `clean()`. Keep it true outside development: clean drops the objects
  /// the migration engine manages.
  /// {@endtemplate}
  bool cleanDisabled = true;

  /// {@template jetleaf_data_migration_configuration_migration_properties_ignore_missing_migrations}
  /// Ignore applied migrations that are no longer supplied.
  ///
  /// An applied migration that is no longer supplied is not reported as
  /// missing.
  /// {@endtemplate}
  bool ignoreMissingMigrations = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_ignore_future_migrations}
  /// Ignore applied migrations newer than any supplied migration.
  ///
  /// An applied migration newer than any supplied one is not reported as
  /// future. It defaults to true.
  /// {@endtemplate}
  bool ignoreFutureMigrations = true;

  /// {@template jetleaf_data_migration_configuration_migration_properties_target}
  /// Migrate only up to this version.
  ///
  /// Migrations whose version is greater than this are excluded; repeatable
  /// migrations are not filtered. Null means no upper bound.
  /// {@endtemplate}
  String? target;

  /// {@template jetleaf_data_migration_configuration_migration_properties_cherry_pick}
  /// Restrict a run to these versions (empty means all).
  ///
  /// When non-empty, only migrations whose `getId()` is listed are considered.
  /// Repeatable migrations bypass the filter.
  /// {@endtemplate}
  List<String> cherryPick = const [];

  /// {@template jetleaf_data_migration_configuration_migration_properties_placeholders}
  /// `${key}` placeholders available to migration scripts.
  ///
  /// Merged with the environment for the placeholder replacer and substituted
  /// into scripts as `${key}`.
  /// {@endtemplate}
  Map<String, String> placeholders = {};

  /// {@template jetleaf_data_migration_configuration_migration_properties_sql_migration_prefix}
  /// Prefix of versioned scripts.
  ///
  /// The `V` in `V1__init.sql`.
  /// {@endtemplate}
  String sqlMigrationPrefix = 'V';

  /// {@template jetleaf_data_migration_configuration_migration_properties_repeatable_sql_migration_prefix}
  /// Prefix of repeatable scripts.
  ///
  /// The `R` in `R__seed.sql`.
  /// {@endtemplate}
  String repeatableSqlMigrationPrefix = 'R';

  /// {@template jetleaf_data_migration_configuration_migration_properties_undo_migration_prefix}
  /// Prefix of undo scripts.
  ///
  /// The `U` in `U1__undo.sql`.
  /// {@endtemplate}
  String undoMigrationPrefix = 'U';

  /// {@template jetleaf_data_migration_configuration_migration_properties_separator}
  /// Separator between version and description.
  ///
  /// The `__` between version and description.
  /// {@endtemplate}
  String separator = '__';

  /// {@template jetleaf_data_migration_configuration_migration_properties_suffixes}
  /// Recognized script suffixes.
  ///
  /// Files with other extensions are ignored.
  /// {@endtemplate}
  List<String> suffixes = const ['.sql'];

  /// {@template jetleaf_data_migration_configuration_migration_properties_group}
  /// When true, and the client supports SQL and the dialect is a SQL dialect,
  /// all migrations run in one transaction.
  /// {@endtemplate}
  bool group = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_lock_retry_count}
  /// The lock manager retries this many times before failing.
  /// {@endtemplate}
  int lockRetryCount = 50;

  /// {@template jetleaf_data_migration_configuration_migration_properties_installed_by}
  /// Principal recorded in the history table. Defaults to the OS user
  /// (`USER`/`USERNAME`) at startup when unset.
  /// {@endtemplate}
  String? installedBy;

  /// {@template jetleaf_data_migration_configuration_migration_properties_connect_retries}
  /// Number of times to retry the initial database connection.
  ///
  /// Used when leasing from a pool; each retry waits 200 ms before
  /// re-attempting. A negative value is treated as zero.
  /// {@endtemplate}
  int connectRetries = 0;

  /// {@template jetleaf_data_migration_configuration_migration_properties_fail_on_missing_locations}
  /// Fail when a configured location does not exist.
  ///
  /// Checked before sources are resolved.
  /// {@endtemplate}
  bool failOnMissingLocations = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_generate_location}
  /// Where generated migration scripts and the schema snapshot are written.
  /// Defaults to `db/migration`.
  /// {@endtemplate}
  String generateLocation = 'db/migration';

  /// {@template jetleaf_data_migration_configuration_migration_properties_allow_destructive_changes}
  /// Allow generation to emit destructive DDL (drop table/column, alter).
  ///
  /// Generation refuses drops and destructive alters unless this is true.
  /// {@endtemplate}
  bool allowDestructiveChanges = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_dry_run}
  /// Renders statements without executing them.
  ///
  /// The rendered statements go to [dryRunOutput] when it is set, and are
  /// logged otherwise.
  /// {@endtemplate}
  bool dryRun = false;

  /// {@template jetleaf_data_migration_configuration_migration_properties_constructor}
  /// Creates a properties object with the field defaults.
  ///
  /// Every option starts at the value documented on its field, so a fresh
  /// instance is ready to be bound from configuration and handed to the
  /// initializer without further setup.
  ///
  /// ### See Also
  /// - [MigrationProperties]
  /// {@endtemplate}
  MigrationProperties();

  /// {@template jetleaf_data_migration_configuration_migration_properties_is_enabled}
  /// Returns `true` if migrations should be executed at startup.
  ///
  /// ### Returns
  /// `enabled && mode != MigrationMode.none`. The initializer skips the run
  /// when this is false.
  /// {@endtemplate}
  bool isEnabled() => enabled && mode != MigrationMode.none;

  /// {@template jetleaf_data_migration_configuration_migration_properties_is_generate_mode}
  /// Returns `true` if the legacy ddl-auto mode requests generation.
  ///
  /// ### Parameters
  /// - [ddlAuto]: the raw property value, or `null`.
  ///
  /// ### Returns
  /// `true` only when the trimmed, lowercased value is exactly `generate`.
  /// {@endtemplate}
  bool isGenerateMode(String? ddlAuto) => ddlAuto?.trim().toLowerCase() == 'generate';

  @override
  List<Object?> equalizedProperties() => [
    enabled,
    mode,
    locations,
    table,
    schema,
    placeholderReplacement,
    placeholderPrefix,
    placeholderSuffix,
    ignoreMigrationPatterns,
    skipExecutingMigrations,
    validateMigrationNaming,
    initSqls,
    encoding,
    cleanOnValidationError,
    skipDefaultCallbacks,
    mixed,
    dryRunOutput,
    baselineOnMigrate,
    baselineVersion,
    baselineDescription,
    validateOnMigrate,
    outOfOrder,
    cleanDisabled,
    ignoreMissingMigrations,
    ignoreFutureMigrations,
    target,
    cherryPick,
    placeholders,
    sqlMigrationPrefix,
    repeatableSqlMigrationPrefix,
    undoMigrationPrefix,
    separator,
    suffixes,
    group,
    lockRetryCount,
    installedBy,
    connectRetries,
    failOnMissingLocations,
    generateLocation,
    allowDestructiveChanges,
    dryRun,
  ];
}