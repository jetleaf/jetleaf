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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sql.dart';

import '../domain/user.dart';
import '../support/demo.dart';
import '../support/dialects.dart';

/// {@template example_query_demo}
/// Renders the same criteria with PostgreSQL, MySQL and SQLite so the dialect
/// differences are visible side by side.
///
/// The criteria are dialect-agnostic: a [QueryCriteria] carries the entity
/// metadata, a predicate tree built from [PartCriterion] and
/// [CompositeCriterion], the ordered bind values and optional sorting and
/// paging. [SqlDialect.renderQuery] turns them into a [RenderedQuery] with SQL
/// text and parameters.
///
/// It also prints the `INSERT`, `UPDATE` and `DELETE` statements produced by
/// the DML builders, which emit placeholders only and leave binding to the
/// caller.
///
/// ### See Also
/// - [QueryCriteria]
/// - [SqlDialect]
/// {@endtemplate}
void runQueryDemo() {
  final metadata = UserMapping.metadata();

  final select = QueryCriteria.select(
    metadata: metadata,
    predicate: CompositeCriterion.or([
      CompositeCriterion.and([
        PartCriterion(
          const Part(property: 'email', operator: PartOperator.endingWith),
        ),
        PartCriterion(
          const Part(property: 'age', operator: PartOperator.greaterThanEqual),
        ),
        PartCriterion(
          const Part(property: 'active', operator: PartOperator.isTrue),
        ),
      ]),
      PartCriterion(
        const Part(property: 'email', operator: PartOperator.containing),
      ),
    ]),
    values: ['%@example.com', 18, 'ada'],
    sort: Sort.by([SortOrder.desc('age'), SortOrder.asc('displayName')]),
    limit: 10,
    offset: 20,
  );

  final delete = QueryCriteria.delete(
    metadata: metadata,
    predicate: CompositeCriterion.and([
      PartCriterion(
        const Part(property: 'active', operator: PartOperator.equals),
      ),
      PartCriterion(
        const Part(property: 'createdAt', operator: PartOperator.lessThan),
      ),
    ]),
    values: [false, DateTime.utc(2024, 1, 1)],
  );

  for (final entry in exampleDialects) {
    final dialect = entry.dialect;
    final style = dialect.getParameterStyle();

    print('');
    printLabel('${entry.label} (${dialect.getName()})');
    printLabel(
      'placeholders: ${style.name} -> '
      '${dialect.placeholderAt(0)}, ${dialect.placeholderAt(1)}',
    );

    _renderCriteria(dialect, 'SELECT criteria', select);
    _renderCriteria(dialect, 'DELETE criteria', delete);

    printLabel('INSERT (DML builder)');
    printBlock(dialect.buildInsertQuery(metadata));
    printLabel('UPDATE (DML builder, id + version predicate)');
    printBlock(dialect.buildUpdateQuery(metadata));
    printLabel('DELETE by id (DML builder)');
    printBlock(dialect.buildDeleteQuery(metadata));
  }

  printNote(
    'endingWith/containing do not add % wildcards while rendering: the '
    'repository parameter binder normally does that before the dialect sees '
    'the value, so the example passes the wildcard explicitly.',
  );
}

void _renderCriteria(
  SqlDialect dialect,
  String caption,
  QueryCriteria criteria,
) {
  final rendered = dialect.renderQuery(criteria);
  printLabel(caption);
  printBlock(rendered.getSql());
  printLabel('parameters: ${rendered.getParameters()}');
}
