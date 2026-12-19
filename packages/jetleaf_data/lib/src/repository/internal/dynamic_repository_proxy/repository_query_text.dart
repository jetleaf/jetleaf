
import '../../../dialect/database_dialect.dart';
import '../../../dialect/sql_dialect.dart';
import '../../../exception/data_access_exception.dart';
import '../../../mapping/entity_metadata.dart';
import 'repository_crud_dispatcher.dart';

/// Renders JQL and named parameters for one entity and dialect.
class RepositoryQueryText extends RepositoryCrudDispatcher {
  final EntityMetadata<dynamic> metadata;
  final DatabaseDialect dialect;

  const RepositoryQueryText({
    required super.simple,
    required this.metadata,
    required this.dialect,
  });

  /// Translates a JQL statement into SQL (JQL-lite).
  String translateJql(String jql) {
    final sqlDialect = dialect as SqlDialect;
    var sql = jql;

    final entityMatch = RegExp(
      r'\b(FROM|UPDATE|DELETE)(?:\s+FROM)?\s+([A-Za-z_][A-Za-z0-9_]*)(\s+(?:AS\s+)?([A-Za-z_][A-Za-z0-9_]*))?',
      caseSensitive: false,
    ).firstMatch(sql);

    String? alias;
    if (entityMatch != null) {
      final verb = entityMatch.group(1)!.toUpperCase();
      final keyword = verb == 'DELETE' ? 'DELETE FROM' : verb;
      alias = entityMatch.group(4);

      if (alias != null &&
          const {
            'WHERE',
            'ORDER',
            'GROUP',
            'SET',
            'LEFT',
            'INNER',
            'JOIN',
            'ON',
            'UNION',
          }.contains(alias.toUpperCase())) {
        alias = null;
      }

      final table = sqlDialect.qualifiedTable(metadata);
      final replacement =
          alias != null ? '$keyword $table AS $alias' : '$keyword $table';
      sql = sql.replaceRange(entityMatch.start, entityMatch.end, replacement);
    }

    if (alias != null) {
      for (final column in metadata.getColumns()) {
        final pattern = RegExp(
          '\\b${RegExp.escape(alias)}\\.${RegExp.escape(column.getProperty())}\\b',
          caseSensitive: false,
        );
        sql = sql.replaceAll(
          pattern,
          '$alias.${dialect.escapeIdentifier(column.getName())}',
        );
      }
    }

    for (final column in metadata.getColumns()) {
      final pattern = RegExp(
        r'(?<![\w.:"])' +
            RegExp.escape(column.getProperty()) +
            r'(?![\w.:"])',
        caseSensitive: false,
      );
      sql = sql.replaceAll(
        pattern,
        dialect.escapeIdentifier(column.getName()),
      );
    }

    final entityPattern =
        RegExp(r'\b' + RegExp.escape(metadata.getSimpleName()) + r'\b');
    if (entityPattern.hasMatch(sql)) {
      sql = sql.replaceAll(entityPattern, sqlDialect.qualifiedTable(metadata));
    }

    if (alias != null) {
      final selectMatch =
          RegExp(r'\bSELECT\s+(DISTINCT\s+)?', caseSensitive: false)
              .firstMatch(sql);
      final fromIndex = sql.toLowerCase().indexOf(' from ');
      if (selectMatch != null && fromIndex > selectMatch.end) {
        final projection = metadata
            .getSelectColumns()
            .map((column) => dialect.escapeIdentifier(column.getName()))
            .join(', ');
        final before = sql.substring(0, fromIndex);
        final after = sql.substring(fromIndex);
        final selectList = before.substring(selectMatch.end).replaceAllMapped(
              RegExp(r'(?<![\w.])' + RegExp.escape(alias) + r'(?![\w.])'),
              (_) => projection,
            );
        sql = '${before.substring(0, selectMatch.end)}$selectList$after';
      }
    }

    return sql;
  }

  /// Expands `:name` placeholders into positional bindings in order of appearance.
  ({String sql, List<Object?> parameters}) expandNamedParameters(
    String sql,
    Map<String, Object?> named,
  ) {
    final parameters = <Object?>[];
    final dollarStyle = dialect is SqlDialect &&
        (dialect as SqlDialect).getParameterStyle() == SqlParameterStyle.dollarNumbered;
    final buffer = StringBuffer();

    var last = 0;
    for (final match in RegExp(r':([A-Za-z_][A-Za-z0-9_]*)').allMatches(sql)) {
      buffer.write(sql.substring(last, match.start));
      final name = match.group(1)!;
      if (!named.containsKey(name)) {
        throw QueryDerivationException(
          'No argument bound for parameter ":$name"',
          methodName: name,
        );
      }

      parameters.add(named[name]);
      buffer.write(dollarStyle ? '\$${parameters.length}' : '?');
      last = match.end;
    }

    buffer.write(sql.substring(last));
    return (sql: buffer.toString(), parameters: parameters);
  }
}
