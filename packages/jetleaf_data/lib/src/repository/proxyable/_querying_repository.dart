part of 'proxyable_repository.dart';

/// {@template jetleaf_data_querying_repository}
/// Adds query translation to the CRUD-dispatching repository.
///
/// It is the query half of the proxyable repository dispatch: it rewrites a
/// small JQL subset into SQL and expands `:name` placeholders into positional
/// bindings on top of the operations inherited from [_DispatchingCrudRepository].
///
/// ### Contract and invariants
/// - [translateJql] and [expandNamedParameters] are pure string functions; they
///   do not touch the database.
/// - [dialect] must be a [SqlDialect] for [translateJql]; the cast happens
///   inside that method, not at construction.
/// {@endtemplate}
abstract final class _QueryingRepository extends _DispatchingCrudRepository {
  /// {@template jetleaf_data_querying_repository_metadata}
  /// The entity the queries target.
  ///
  /// It supplies the table name, the property-to-column mapping and the select
  /// projection used by [translateJql].
  /// {@endtemplate}
  final EntityMetadata<dynamic> metadata;

  /// {@template jetleaf_data_querying_repository_dialect}
  /// The dialect used to render table and column names.
  ///
  /// [translateJql] requires it to be a [SqlDialect]; named parameters are
  /// rendered with `$n` only when it declares
  /// [SqlParameterStyle.dollarNumbered].
  /// {@endtemplate}
  final DatabaseDialect dialect;

  /// {@template jetleaf_data_querying_repository_constructor}
  /// Creates a querying repository.
  ///
  /// ### Parameters
  /// - [simple]: the backing entity repository, forwarded to the dispatcher.
  /// - [metadata]: the entity metadata.
  /// - [dialect]: the rendering dialect.
  /// {@endtemplate}
  const _QueryingRepository({
    required super.simple,
    required this.metadata,
    required this.dialect,
  });

  /// {@template jetleaf_data_querying_repository_translate_jql}
  /// Translates a JQL statement into SQL (JQL-lite).
  ///
  /// This is a sequence of regular-expression rewrites, not a parser:
  ///
  /// 1. The first `FROM`/`UPDATE`/`DELETE` entity reference (with an optional
  ///    alias) is replaced by the dialect-qualified table name. `DELETE` is
  ///    normalized to `DELETE FROM`.
  /// 2. An alias that is really a following keyword (`WHERE`, `ORDER`, `JOIN`,
  ///    `SET`, ...) is not treated as an alias; the keyword is preserved.
  /// 3. `alias.property` references become `alias."column"`.
  /// 4. Bare property names become `"column"`, using lookarounds so they are
  ///    not rewritten inside words, dotted names, casts or quoted identifiers
  ///    (double quotes and MySQL backticks).
  /// 5. The entity's simple name becomes the qualified table name.
  /// 6. For a `SELECT` with an alias, a bare alias in the projection expands
  ///    to the entity's full select-column list.
  ///
  /// ### Parameters
  /// - [jql]: the statement to rewrite.
  ///
  /// ### Returns
  /// The SQL text. It is best-effort: joins, functions and aggregates are not
  /// modeled, and only the first entity reference is rewritten.
  ///
  /// ### Throws
  /// A cast error when [dialect] is not a [SqlDialect].
  ///
  /// ### Notes
  /// Because the rewrites are applied in order, a property whose name is also
  /// a SQL keyword or an alias can be rewritten in an unexpected place; the
  /// lookarounds only prevent matches inside identifiers, dotted names, casts
  /// and quotes.
  /// {@endtemplate}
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

      var suffix = '';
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
        // The optional alias group swallowed the next keyword (`UPDATE User SET`).
        // Keep that text in the statement and treat the entity as unaliased.
        suffix = entityMatch.group(3)!;
        alias = null;
      } else if (alias != null) {
        suffix = ' AS $alias';
      }

      final table = sqlDialect.qualifiedTable(metadata);
      sql = sql.replaceRange(entityMatch.start, entityMatch.end, '$keyword $table$suffix');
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
        r'(?<![\w.:"`])' +
            RegExp.escape(column.getProperty()) +
            r'(?![\w.:"`])',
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

  /// {@template jetleaf_data_querying_repository_expand_named_parameters}
  /// Expands `:name` placeholders into positional bindings in order of
  /// appearance.
  ///
  /// Each `:name` is replaced by `?`, or by `$n` when the dialect uses
  /// dollar-numbered parameters, and its value is appended to the returned
  /// list. A repeated name appends its value again, matching the number of
  /// placeholders.
  ///
  /// ### Parameters
  /// - [sql]: the statement containing `:name` placeholders.
  /// - [named]: the available values, keyed without `:`.
  ///
  /// ### Returns
  /// A record with the rewritten `sql` and the ordered `parameters`.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a placeholder has no matching entry in
  /// [named].
  ///
  /// ### Notes
  /// The scan is quote-aware: `:name` inside single- or double-quoted text is
  /// left alone, and `::type` casts are preserved. Escaped quotes (`''` inside
  /// a single-quoted string, or a backslash escape) do not end the literal.
  /// {@endtemplate}
  ({String sql, List<Object?> parameters}) expandNamedParameters(
    String sql,
    Map<String, Object?> named,
  ) {
    final parameters = <Object?>[];
    final dollarStyle = dialect is SqlDialect &&
        (dialect as SqlDialect).getParameterStyle() == SqlParameterStyle.dollarNumbered;
    final buffer = StringBuffer();

    String? quote;
    var index = 0;
    while (index < sql.length) {
      final char = sql[index];

      if (quote != null) {
        buffer.write(char);
        if (char == '\\' && index + 1 < sql.length) {
          buffer.write(sql[index + 1]);
          index += 2;
          continue;
        }
        if (char == quote) {
          // A doubled quote is an escaped quote, not the end of the literal.
          if (index + 1 < sql.length && sql[index + 1] == quote) {
            buffer.write(quote);
            index += 2;
            continue;
          }
          quote = null;
        }
        index++;
        continue;
      }

      if (char == "'" || char == '"') {
        quote = char;
        buffer.write(char);
        index++;
        continue;
      }

      if (char != ':') {
        buffer.write(char);
        index++;
        continue;
      }

      if (index + 1 < sql.length && sql[index + 1] == ':') {
        buffer.write('::');
        index += 2;
        continue;
      }

      final match = RegExp(r'[A-Za-z_][A-Za-z0-9_]*').matchAsPrefix(sql, index + 1);
      if (match == null) {
        buffer.write(char);
        index++;
        continue;
      }

      final name = match.group(0)!;
      if (!named.containsKey(name)) {
        throw QueryDerivationException(
          'No argument bound for parameter ":$name"',
          methodName: name,
        );
      }

      parameters.add(named[name]);
      buffer.write(dollarStyle ? '\$${parameters.length}' : '?');
      index = match.end;
    }

    return (sql: buffer.toString(), parameters: parameters);
  }
}