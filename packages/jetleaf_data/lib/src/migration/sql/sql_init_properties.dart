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
/// Controls when `schema.sql`/`data.sql` initialization runs.
/// {@endtemplate}
enum SqlInitMode {
  /// Always initialize.
  always,

  /// Initialize only for embedded dialects listed in
  /// `SqlInitProperties.embeddedDatabases`.
  embedded,

  /// Never initialize.
  never;

  /// Parses [value] (case-insensitive).
  static SqlInitMode parse(String value) => switch (value.trim().toLowerCase()) {
        'always' => SqlInitMode.always,
        'embedded' => SqlInitMode.embedded,
        'never' || 'off' => SqlInitMode.never,
        _ => throw ArgumentError('Unsupported sql.init mode "$value"'),
      };
}

/// {@template jetleaf_sql_init_properties}
/// `spring.sql.init` equivalent for Jetleaf, bound from
/// `jetleaf.data.sql.init.*`.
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
/// {@endtemplate}
@ConfigurationProperty(prefix: SqlInitProperties.PREFIX)
final class SqlInitProperties {
  /// Reflective [Class] handle for [SqlInitProperties].
  static final Class<SqlInitProperties> CLASS = Class<SqlInitProperties>(null, PackageNames.DATA);

  /// Configuration prefix.
  static const String PREFIX = 'jetleaf.data.sql.init';

  /// Whether initialization is enabled.
  bool enabled = true;

  /// When initialization runs.
  SqlInitMode mode = SqlInitMode.always;

  /// Schema scripts, as resource paths (`db/init/schema.sql`).
  List<String> schemaLocations = const ['schema.sql'];

  /// Data scripts, as resource paths (`db/init/data.sql`).
  List<String> dataLocations = const ['data.sql'];

  /// Statement separator.
  String separator = ';';

  /// Script encoding (`utf-8`, `latin1`, or `ascii`).
  String encoding = 'utf-8';

  /// Keep running after a statement fails.
  bool continueOnError = false;

  /// Optional platform name; when set, `<name>-<platform>.sql` is preferred.
  String? platform;

  /// Dialect names considered embedded by [SqlInitMode.embedded].
  List<String> embeddedDatabases = const ['sqlite', 'h2', 'hsqldb', 'derby'];

  /// {@macro jetleaf_sql_init_properties}
  SqlInitProperties();

  /// Returns `true` if initialization should run for [dialectName].
  bool shouldRun(String dialectName) {
    if (!enabled || mode == SqlInitMode.never) return false;
    if (mode == SqlInitMode.embedded) {
      return embeddedDatabases.contains(dialectName.toLowerCase());
    }
    return true;
  }
}
