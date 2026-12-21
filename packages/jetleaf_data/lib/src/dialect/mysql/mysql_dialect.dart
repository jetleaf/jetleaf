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

import 'package:jetleaf_core/lang.dart';

import '../../mapping/column_metadata.dart';
import '../../mapping/entity_metadata.dart';
import '../base/sql_dialect.dart';
import '../sql/abstract_sql_dialect.dart';
import './mysql_type_mapper.dart';

/// {@template jetleaf_mysql_dialect}
/// MySQL and MariaDB implementation of [SqlDialect].
///
/// It supplies the engine-specific switches and SQL fragments that the shared
/// [AbstractSqlDialect] implementation cannot infer: the placeholder style,
/// identifier quoting, `RETURNING` and index-idempotency support, the
/// unbounded `LIMIT` literal, the type mapper, and MySQL's own
/// metadata-introspection and `ALTER TABLE ... MODIFY COLUMN` statements. The
/// generic query rendering, DML and DDL logic lives in [AbstractSqlDialect];
/// this class only overrides the parts that differ for MySQL.
///
/// A dialect is a stateless descriptor: instances are immutable, cheap to
/// create and usually registered once as a pod so repositories and schema
/// tooling can share it.
///
/// ### Characteristics
/// - Parameter placeholders: `?` ([SqlParameterStyle.questionMark])
/// - Identifier quoting: `` `identifier` ``
/// - Auto-increment DDL: `BIGINT AUTO_INCREMENT`
/// - Upsert suffix helper: `ON DUPLICATE KEY UPDATE` ([buildUpsertSuffix])
/// - No `INSERT ... RETURNING` and no `CREATE INDEX IF NOT EXISTS`
///
/// ### Contract and invariants
/// - [getName] returns `'mysql'`, the canonical registry key for this engine.
/// - Identifiers are wrapped in backticks and embedded backticks are doubled,
///   so a column named ``a`b`` is emitted as `` `a``b` ``.
/// - [getUnboundedLimitLiteral] returns `18446744073709551615`, the maximum
///   unsigned `BIGINT`, used as the `LIMIT` when only an `OFFSET` is wanted.
///
/// ### Notes
/// MariaDB shares MySQL's placeholder, quoting and upsert syntax, so it is
/// served by this same dialect.
///
/// ### Example
/// ```dart
/// const dialect = MySqlDialect();
/// final ddl = dialect.buildCreateTableQuery(metadata);
/// ```
///
/// ### See Also
/// - [SqlDialect]
/// - [AbstractSqlDialect]
/// - [MySqlTypeMapper]
/// {@endtemplate}
final class MySqlDialect extends AbstractSqlDialect {
  /// {@template jetleaf_mysql_dialect_class}
  /// Reflective [Class] handle for [MySqlDialect].
  ///
  /// [Class] is JetLeaf's runtime type descriptor. The handle records the
  /// represented type together with the `PackageNames.DATA` package marker so
  /// the pod and class-scanning infrastructure can identify, register and
  /// instantiate this dialect reflectively. The dialect itself never reads the
  /// field; it exists for discovery by the container.
  ///
  /// ### Notes
  /// - The first constructor argument is `null`, which lets [Class] fall back
  ///   to the current protection domain.
  /// - It is a `static final` singleton shared by every [MySqlDialect]
  ///   instance.
  /// {@endtemplate}
  static final Class<MySqlDialect> CLASS = Class<MySqlDialect>(null, PackageNames.DATA);

  /// {@template jetleaf_mysql_dialect_constructor}
  /// Creates a MySQL dialect, optionally backed by a metadata registry.
  ///
  /// ### Parameters
  /// - `metadataRegistry`: an optional `EntityMetadataRegistry` used to
  ///   resolve related entity metadata while rendering statements. When
  ///   omitted, the dialect falls back to the shared runtime registry.
  ///
  /// ### Returns
  /// An immutable [MySqlDialect] instance.
  ///
  /// ### Example
  /// ```dart
  /// const dialect = MySqlDialect();
  /// ```
  /// {@endtemplate}
  const MySqlDialect([super.metadataRegistry]);

  @override
  String getName() => 'mysql';

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.questionMark;

  @override
  bool supportsReturning() => false;

  @override
  bool supportsCreateIndexIfNotExists() => false;

  @override
  String getUnboundedLimitLiteral() => '18446744073709551615';

  @override
  MySqlTypeMapper getTypeMapper() => MySqlTypeMapper();

  @override
  String escapeIdentifier(String identifier) => '`${identifier.replaceAll('`', '``')}`';

  /// {@template jetleaf_mysql_dialect_build_upsert_suffix}
  /// Builds the `ON DUPLICATE KEY UPDATE` clause for [updateColumns].
  ///
  /// MySQL has no standard `MERGE` or `ON CONFLICT` clause; instead an
  /// `INSERT` may carry this suffix so that, when the row collides with an
  /// existing primary or unique key, the listed columns are overwritten with
  /// the values proposed by the insert. The caller appends the returned text
  /// to its `INSERT` statement.
  ///
  /// ### Parameters
  /// - [updateColumns]: the column names to overwrite on collision.
  ///
  /// ### Returns
  /// A string beginning with a leading space and `ON DUPLICATE KEY UPDATE`,
  /// followed by one `column = VALUES(column)` assignment per entry, joined by
  /// `, `. An empty [updateColumns] yields a suffix with no assignments.
  ///
  /// ### Behavior
  /// Each column is escaped with [escapeIdentifier], so reserved words and
  /// backticks are safe. The right-hand side uses MySQL's `VALUES(column)`
  /// function, which reads the value that the insert would have written.
  ///
  /// ### Notes
  /// A column that is not part of the insert is still legal here, but
  /// `VALUES(column)` for it evaluates to `NULL` on newer MySQL versions.
  ///
  /// ### See Also
  /// - [upsertSuffix]
  /// {@endtemplate}
  String buildUpsertSuffix(List<String> updateColumns) {
    final assignments = updateColumns
      .map((column) => '${escapeIdentifier(column)} = VALUES(${escapeIdentifier(column)})')
      .join(', ');
    return ' ON DUPLICATE KEY UPDATE $assignments';
  }

  /// {@template jetleaf_mysql_dialect_upsert_suffix}
  /// Alias for [buildUpsertSuffix].
  ///
  /// Kept for callers that prefer the shorter name; it forwards
  /// [updateColumns] unchanged and returns exactly the same clause. Use
  /// [buildUpsertSuffix] when you want the `build`-prefixed naming shared by the
  /// other DDL helpers.
  ///
  /// ### Parameters
  /// - [updateColumns]: the column names to overwrite on collision.
  ///
  /// ### Returns
  /// The `ON DUPLICATE KEY UPDATE` clause produced by [buildUpsertSuffix].
  ///
  /// ### See Also
  /// - [buildUpsertSuffix]
  /// {@endtemplate}
  String upsertSuffix(List<String> updateColumns) => buildUpsertSuffix(updateColumns);

  @override
  String buildInspectColumnsQuery(EntityMetadata<dynamic> metadata) {
    final table = escapeStringLiteral(metadata.getTableName());
    return "SELECT column_name FROM information_schema.columns WHERE table_name = '$table' AND table_schema = DATABASE()";
  }

  @override
  String buildInspectIndexesQuery(EntityMetadata<dynamic> metadata) {
    final table = escapeStringLiteral(metadata.getTableName());
    return "SELECT DISTINCT index_name FROM information_schema.statistics WHERE table_name = '$table' AND table_schema = DATABASE()";
  }

  @override
  String buildAlterColumnTypeQuery(EntityMetadata<dynamic> metadata, ColumnMetadata column, String newType)
    => 'ALTER TABLE ${getQualifiedTable(metadata)} MODIFY COLUMN ${escapeIdentifier(column.getName())} $newType';

  @override
  String buildAlterColumnNullabilityQuery(EntityMetadata<dynamic> metadata, ColumnMetadata column, bool nullable) {
    final type = buildColumnType(metadata, column);
    final nullability = nullable ? 'NULL' : 'NOT NULL';
    return 'ALTER TABLE ${getQualifiedTable(metadata)} MODIFY COLUMN ${escapeIdentifier(column.getName())} $type $nullability';
  }
}