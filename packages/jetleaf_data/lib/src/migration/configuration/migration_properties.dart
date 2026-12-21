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

import '../core/migration_models.dart';

/// {@template jetleaf_migration_properties}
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
final class MigrationProperties {
  /// Reflective [Class] handle for [MigrationProperties].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationProperties> CLASS = Class<MigrationProperties>(null, PackageNames.DATA);

  /// Configuration prefix.
  ///
  /// Every property in this class is `jetleaf.data.migration.<kebab-case
  /// field name>`. It is also the value of the [ConfigurationProperty]
  /// annotation, so binding and documentation share one source.
  static const String PREFIX = 'jetleaf.data.migration';

  /// Legacy `ddl-auto` property honored alongside [PREFIX].
  ///
  /// When the mode is `migrate` and this key is `generate`, the initializer
  /// switches the mode to [MigrationMode.generate] before running.
  static const String DDL_AUTO_PROPERTY = 'jetleaf.data.ddl-auto';

  /// Default history table/collection name.
  ///
  /// Used when [table] is not overridden. The history rows live here (and, for
  /// SQL, the lock table alongside it).
  static const String DEFAULT_TABLE = 'jetleaf_schema_migrations';

  /// Whether the migration subsystem is active.
  ///
  /// It is the master switch: when false, the initializer skips the run and
  /// marks it complete. [isEnabled] also requires a mode other than `none`.
  bool enabled = true;

  /// Operation performed at startup.
  ///
  /// Selects what the strategy does: `migrate`, `validate`, `info`,
  /// `baseline`, `repair`, `clean`, `undo`, `generate` or `none`. `none` skips
  /// the run entirely, like [enabled] being false.
  MigrationMode mode = MigrationMode.migrate;

  /// Locations scanned for SQL migrations (plain filesystem or package-relative
  /// asset paths, depending on the registered loaders).
  ///
  /// Searched in order by the loaders that support them. The filesystem loader
  /// accepts paths and `file:` URIs; package assets need an
  /// asset-aware loader. A missing location only fails when
  /// [failOnMissingLocations] is set.
  List<String> locations = const ['db/migration'];

  /// History table/collection name.
  ///
  /// Used for the history rows and, for SQL, the lock table. Document stores use
  /// it as the collection name.
  String table = DEFAULT_TABLE;

  /// Schema that holds the history and lock tables (relational only).
  ///
  /// Qualifies the history and lock tables as `<schema>.<table>`. Document
  /// stores ignore it.
  String? schema;

  /// Whether `${...}` placeholders are resolved in migration scripts.
  ///
  /// When false, `${...}` text is left untouched. The replacer also sees
  /// environment properties and the [placeholders] map.
  bool placeholderReplacement = true;

  /// Placeholder prefix.
  ///
  /// Change it together with [placeholderSuffix].
  String placeholderPrefix = r'${';

  /// Placeholder suffix.
  ///
  /// Change it together with [placeholderPrefix].
  String placeholderSuffix = '}';

  /// Patterns of known migration states to suppress during validation, for
  /// example `*:future`, `*:missing`, `versioned:*` or `1.*:missing`.
  List<String> ignoreMigrationPatterns = const [];

  /// Resolves and validates migrations without applying them; useful for a
  /// dry check.
  bool skipExecutingMigrations = false;

  /// When true, a migration-like file with an unparsable name is rejected
  /// instead of ignored.
  bool validateMigrationNaming = false;

  /// Statements executed once before migrations run, typically for session
  /// settings. They are not recorded in the history.
  List<String> initSqls = const [];

  /// Script encoding (`utf-8`, `latin1`, or `ascii`).
  ///
  /// Case-insensitive, with `_` normalized to `-`: `utf-8`/`utf8`,
  /// `latin1`/`iso-8859-1`, `ascii`. Anything else throws `MigrationException`
  /// when a script is read.
  String encoding = 'utf-8';

  /// When validation fails, cleans the schema history and continues instead
  /// of aborting.
  bool cleanOnValidationError = false;

  /// Removes callbacks whose `isDefault()` is true from the callback list.
  bool skipDefaultCallbacks = false;

  /// When true, a migration runs in a transaction even if `isTransactional()`
  /// is false - given a transaction-managing run, a SQL client and a SQL
  /// dialect.
  bool mixed = false;

  /// When set, the statements a dry run would execute are written to this
  /// file; when null they are only logged.
  String? dryRunOutput;

  /// On an empty history with existing migrations, records a baseline row
  /// instead of applying them.
  bool baselineOnMigrate = false;

  /// Version recorded by a baseline.
  ///
  /// The version written by the baseline row.
  String baselineVersion = '1';

  /// Description recorded by a baseline.
  ///
  /// The description written by the baseline row.
  String baselineDescription = '<< JetLeaf Baseline >>';

  /// Validate checksums, missing, and future migrations before migrating.
  ///
  /// Before applying, validates checksums and missing or future migrations,
  /// subject to [ignoreMissingMigrations] and [ignoreFutureMigrations].
  bool validateOnMigrate = true;

  /// Apply migrations whose version is lower than the newest applied one.
  ///
  /// Normally a migration with a lower version than the newest applied one is
  /// not applied; this allows it.
  bool outOfOrder = false;

  /// Forbid `clean()` (recommended outside development).
  ///
  /// Guards `clean()`. Keep it true outside development: clean drops the objects
  /// the migration engine manages.
  bool cleanDisabled = true;

  /// Ignore applied migrations that are no longer supplied.
  ///
  /// An applied migration that is no longer supplied is not reported as
  /// missing.
  bool ignoreMissingMigrations = false;

  /// Ignore applied migrations newer than any supplied migration.
  ///
  /// An applied migration newer than any supplied one is not reported as
  /// future.
  bool ignoreFutureMigrations = true;

  /// Migrate only up to this version.
  ///
  /// Migrations whose version is greater than this are excluded; repeatable
  /// migrations are not filtered.
  String? target;

  /// Restrict a run to these versions (empty means all).
  ///
  /// When non-empty, only migrations whose `getId()` is listed are considered.
  /// Repeatable migrations bypass the filter.
  List<String> cherryPick = const [];

  /// `${key}` placeholders available to migration scripts.
  ///
  /// Merged with the environment for the placeholder replacer and substituted
  /// into scripts as `${key}`.
  Map<String, String> placeholders = {};

  /// Prefix of versioned scripts.
  ///
  /// The `V` in `V1__init.sql`.
  String sqlMigrationPrefix = 'V';

  /// Prefix of repeatable scripts.
  ///
  /// The `R` in `R__seed.sql`.
  String repeatableSqlMigrationPrefix = 'R';

  /// Prefix of undo scripts.
  ///
  /// The `U` in `U1__undo.sql`.
  String undoMigrationPrefix = 'U';

  /// Separator between version and description.
  ///
  /// The `__` between version and description.
  String separator = '__';

  /// Recognized script suffixes.
  ///
  /// Files with other extensions are ignored.
  List<String> suffixes = const ['.sql'];

  /// When true, and the client supports SQL and the dialect is a SQL dialect,
  /// all migrations run in one transaction.
  bool group = false;

  /// The lock manager retries this many times before failing.
  int lockRetryCount = 50;

  /// Principal recorded in the history table. Defaults to the OS user
  /// (`USER`/`USERNAME`) at startup when unset.
  String? installedBy;

  /// Number of times to retry the initial database connection.
  ///
  /// Used when leasing from a pool; each retry waits 200 ms before
  /// re-attempting.
  int connectRetries = 0;

  /// Fail when a configured location does not exist.
  ///
  /// Checked before sources are resolved.
  bool failOnMissingLocations = false;

  /// Where generated migration scripts and the schema snapshot are written.
  /// Defaults to `db/migration`.
  String generateLocation = 'db/migration';

  /// Allow generation to emit destructive DDL (drop table/column, alter).
  ///
  /// Generation refuses drops and destructive alters unless this is true.
  bool allowDestructiveChanges = false;

  /// Renders statements without executing them.
  bool dryRun = false;

  /// Creates a properties object with the field defaults.
  ///
  /// Every option starts at the value documented on its field, so a fresh
  /// instance is ready to be bound from configuration and handed to the
  /// initializer without further setup.
  ///
  /// {@macro jetleaf_migration_properties}
  MigrationProperties();

  /// Returns `true` if migrations should be executed at startup.
  ///
  /// ### Returns
  /// `enabled && mode != MigrationMode.none`. The initializer skips the run
  /// when this is false.
  bool isEnabled() => enabled && mode != MigrationMode.none;

  /// Returns `true` if the legacy ddl-auto mode requests generation.
  ///
  /// ### Parameters
  /// - [ddlAuto]: the raw property value, or `null`.
  ///
  /// ### Returns
  /// `true` only when the trimmed, lowercased value is exactly `generate`.
  bool isGenerateMode(String? ddlAuto) => ddlAuto?.trim().toLowerCase() == 'generate';
}