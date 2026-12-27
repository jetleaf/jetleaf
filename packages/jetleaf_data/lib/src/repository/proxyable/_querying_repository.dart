part of 'proxyable_repository.dart';

/// {@template jetleaf_data_querying_repository}
/// Adds query translation to the CRUD-dispatching repository.
///
/// It is the query half of the proxyable repository dispatch: it expands
/// `:name` placeholders into positional bindings on top of the operations
/// inherited from [_DispatchingCrudRepository]. JQL itself is parsed by
/// [JqlParser] and translated to criteria by [JqlTranslator].
///
/// ### Contract and invariants
/// - [expandNamedParameters] is a pure string function; it does not touch the
///   database.
/// - [dialect] supplies the placeholder style for named parameters.
/// {@endtemplate}
abstract final class _QueryingRepository extends _DispatchingCrudRepository {
  /// {@template jetleaf_data_querying_repository_metadata}
  /// The entity the queries target.
  ///
  /// It supplies the table name and the property-to-column mapping used when
  /// translating a declared query.
  /// {@endtemplate}
  final EntityMetadata<dynamic> metadata;

  /// {@template jetleaf_data_querying_repository_dialect}
  /// The dialect used to render statements.
  ///
  /// Named parameters use its [DatabaseDialect.getPlaceholder] style, and
  /// translated JQL criteria are rendered by it.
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
      buffer.write(dialect.getPlaceholder(parameters.length - 1));
      index = match.end;
    }

    return (sql: buffer.toString(), parameters: parameters);
  }
}