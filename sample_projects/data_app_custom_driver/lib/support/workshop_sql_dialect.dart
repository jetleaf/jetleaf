// sample_projects/data_app_custom_driver/lib/support/workshop_sql_dialect.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sql.dart';

/// An application-defined [DatabaseDialect].
///
/// It extends [AbstractSqlDialect] (the SQL dialect base) instead of reusing the
/// framework's `SqliteDialect`, which is `final`. The rendering, DML and DDL
/// algorithms come from the shared mixins; this class supplies the
/// engine-specific switches:
///
/// - `getName()` is `workshop`, so the dialect registry can tell it apart.
/// - Identifiers are quoted with backticks (SQLite accepts them for
///   compatibility), proving the dialect really controls quoting.
/// - `REGEXP` is assumed to exist because [WorkshopDatabaseClient] registers a
///   `REGEXP` function, so the `Matches` derived operator is usable.
/// - Type names come from [WorkshopTypeMapper], an app-defined [SqlTypeMapper].
final class WorkshopSqlDialect extends AbstractSqlDialect {
  static const String dialectName = 'workshop';

  const WorkshopSqlDialect([super.metadataRegistry]);

  @override
  String getName() => dialectName;

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.questionMark;

  @override
  bool supportsReturning() => true;

  @override
  bool supportsCreateIndexIfNotExists() => true;

  @override
  bool supportsAlterColumn() => false;

  @override
  bool hasInlineAutoIncrementPrimaryKey() => true;

  @override
  String getUnboundedLimitLiteral() => '-1';

  @override
  String escapeIdentifier(String identifier) => '`${identifier.replaceAll('`', '``')}`';

  @override
  String escapeStringLiteral(String value) => value.replaceAll("'", "''");

  @override
  String buildInspectColumnsQuery(EntityMetadata<dynamic> metadata) =>
      'PRAGMA table_info(${escapeIdentifier(metadata.getTableName())})';

  @override
  String buildInspectIndexesQuery(EntityMetadata<dynamic> metadata) =>
      'PRAGMA index_list(${escapeIdentifier(metadata.getTableName())})';

  @override
  SqlTypeMapper getTypeMapper() => WorkshopTypeMapper();
}

/// An application-defined [SqlTypeMapper] for the workshop driver.
///
/// SQLite has type *affinity* rather than strict types, so the mapper collapses
/// Dart types onto a few storage classes and lets the converter registry
/// restore the richer type when rows are read back.
final class WorkshopTypeMapper extends SqlTypeMapper {
  WorkshopTypeMapper([super.converters]);

  @override
  String getStringType(int? length) => length == null ? getLargeTextType() : 'VARCHAR($length)';

  @override
  String getLargeTextType() => 'TEXT';

  @override
  String getIntegerType() => 'INTEGER';

  @override
  String getBooleanType() => 'INTEGER';

  @override
  String getJsonType() => 'TEXT';

  @override
  String getDefaultType() => 'TEXT';

  @override
  String getAutoIncrementColumnType() => 'INTEGER PRIMARY KEY AUTOINCREMENT';

  @override
  String getFloatingPointType() => 'REAL';

  @override
  String getDateTimeType() => 'TEXT';

  @override
  String getVersionColumnType() => 'INTEGER';
}