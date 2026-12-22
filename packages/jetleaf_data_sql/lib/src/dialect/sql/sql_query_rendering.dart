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

import 'dart:convert';

import 'package:jetleaf_core/lang.dart';

import 'package:jetleaf_data/jetleaf_data.dart';
import '../base/sql_dialect.dart';
import './join_plan.dart';
import './sql_render_context.dart';

/// {@template jetleaf_sql_query_rendering}
/// Mixin that turns a [QueryCriteria] into a runnable SQL statement.
///
/// It is the rendering half of a [SqlDialect]: [renderQuery] assembles
/// `SELECT` (with optional `DISTINCT`), `COUNT(*)`, `EXISTS`-style `1` and
/// `DELETE` statements, adding joins, a `WHERE` predicate, `ORDER BY` and
/// pagination as the criteria require. The predicate tree is walked by the
/// private helpers in this file, with a [SqlRenderContext] tracking bound
/// values and placeholders, and a [JoinPlan] resolving nested property paths.
///
/// It is mixed into `AbstractSqlDialect`; engines customize the output through
/// the [SqlDialect] switches (parameter style, `RETURNING`, unbounded limit
/// literal) rather than by rewriting the renderer.
///
/// ### Contract and invariants
/// - The returned [RenderedQuery]'s parameters are exactly the values bound
///   while rendering, in placeholder order.
/// - Negative `LIMIT`/`OFFSET` values throw [IllegalArgumentException].
/// - A predicate that references an unknown relationship or column throws
///   [QueryDerivationException].
///
/// ### See Also
/// - [SqlDialect]
/// - [SqlRenderContext]
/// - [JoinPlan]
/// - [QueryCriteria]
/// {@endtemplate}
mixin SqlQueryRendering on SqlDialect {
  @override
  RenderedQuery renderQuery(QueryCriteria criteria) {
    final metadata = criteria.getMetadata();
    final ctx = SqlRenderContext(this, criteria.getValues());

    if (criteria.getType() == QueryType.delete) {
      final where = _renderWhere(
        criteria.getPredicate(),
        metadata,
        ctx,
        JoinPlan.build(metadata, criteria, getMetadataRegistry()),
        null,
      );
      final discriminatorWhere = _withDiscriminator(where, metadata, ctx);
      final buffer = StringBuffer('DELETE FROM ${getQualifiedTable(metadata)}');
      if (discriminatorWhere != null) {
        buffer.write(' WHERE $discriminatorWhere');
      }
      return RenderedQuery(
        sql: buffer.toString(),
        parameters: ctx.effectiveValues,
      );
    }

    final joinPlan = JoinPlan.build(metadata, criteria, getMetadataRegistry());
    final unionSource = _hierarchyUnionSource(metadata);
    final needsAlias = unionSource != null ||
      joinPlan.hasJoins ||
      _hasNestedPath(criteria.getPredicate()) ||
      criteria.getSort().toList().any((order) => order.property.contains('.'));
    final alias = needsAlias ? 'e' : null;
    final from = unionSource != null
      ? '$unionSource AS ${escapeIdentifier('e')}'
      : alias == null
        ? getQualifiedTable(metadata)
        : '${getQualifiedTable(metadata)} AS ${escapeIdentifier(alias)}';

    final joins = joinPlan.render(this);
    final projection = _renderProjection(criteria, metadata, alias, joinPlan);
    final where = _renderWhere(
      criteria.getPredicate(),
      metadata,
      ctx,
      joinPlan,
      alias,
    );
    final discriminatorWhere = _withDiscriminator(where, metadata, ctx);
    final orderBy = _renderSort(criteria.getSort(), metadata, joinPlan, alias);
    final limit = _limitOf(criteria);
    final pagination = _renderLimitOffset(limit, criteria.getOffset());

    final buffer = StringBuffer('SELECT $projection FROM $from');
    if (joins.isNotEmpty) {
      buffer.write(' $joins');
    }
    if (discriminatorWhere != null) {
      buffer.write(' WHERE $discriminatorWhere');
    }
    if (orderBy.isNotEmpty) {
      buffer.write(' ORDER BY $orderBy');
    }
    if (pagination.isNotEmpty) {
      buffer.write(' $pagination');
    }
    if (criteria.getType() == QueryType.select) {
      buffer.write(_renderLock(criteria.getLockMode()));
    }

    return RenderedQuery(
      sql: buffer.toString(),
      parameters: ctx.effectiveValues,
    );
  }

  /// {@template jetleaf_sql_query_rendering_render_lock}
  /// Renders the row-locking clause for a `@Lock` mode.
  ///
  /// Exclusive pessimistic modes become `FOR UPDATE`; shared modes
  /// ([LockModeType.read] and [LockModeType.pessimisticRead]) become
  /// `FOR SHARE`. [LockModeType.optimistic] and `null` render nothing, because
  /// optimistic locking is a version check rather than a database lock.
  ///
  /// ### Parameters
  /// - [mode]: the requested lock mode, or `null`.
  ///
  /// ### Returns
  /// The clause with a leading space, or an empty string.
  /// {@endtemplate}
  String _renderLock(LockModeType? mode) {
    if (mode == null || mode.isOptimistic()) return '';
    return mode.isExclusive() ? ' FOR UPDATE' : ' FOR SHARE';
  }

  /// {@template jetleaf_sql_query_rendering_with_discriminator}
  /// Appends the single-table discriminator predicate for a subclass query.
  ///
  /// The hierarchy root is not filtered: it must see every concrete type. A
  /// subclass is filtered to its own discriminator value, bound after the
  /// predicate's values so placeholder numbering stays consistent.
  ///
  /// ### Parameters
  /// - [where]: the rendered predicate, or `null`.
  /// - [metadata]: the queried entity.
  /// - [ctx]: the render context.
  ///
  /// ### Returns
  /// The predicate with the discriminator clause, or [where] unchanged.
  /// {@endtemplate}
  String? _withDiscriminator(
    String? where,
    EntityMetadata<dynamic> metadata,
    SqlRenderContext ctx,
  ) {
    if (metadata.getRootEntityType() == null) return where;

    final column = metadata.getDiscriminatorColumn();
    final value = metadata.getDiscriminatorValue();
    if (column == null || value == null) return where;

    ctx.push(value);
    final clause = '${escapeIdentifier(column)} = ${ctx.placeholder()}';
    return where == null ? clause : '$where AND $clause';
  }

  /// {@template jetleaf_sql_query_rendering_has_nested_path}
  /// Whether [predicate] references a nested property path.
  ///
  /// A path is nested when any of its leaf parts has a property containing a
  /// `.`, which means joins or an alias may be required even when the
  /// [JoinPlan] has no join (for example a path that cannot be resolved).
  ///
  /// ### Parameters
  /// - [predicate]: the predicate tree, or `null`.
  ///
  /// ### Returns
  /// `false` for a `null` predicate; otherwise `true` if any part property
  /// contains a dot.
  /// {@endtemplate}
  bool _hasNestedPath(Criterion? predicate) =>
    predicate != null &&
    predicate.getParts().any((part) => part.getProperty().contains('.'));

  /// {@template jetleaf_sql_query_rendering_limit_of}
  /// Resolves the effective `LIMIT` for [criteria].
  ///
  /// Existence queries only need one row, so they force a limit of `1`
  /// regardless of what the criteria carries. Every other query type keeps the
  /// caller's limit, which may be `null` for no limit.
  ///
  /// ### Parameters
  /// - [criteria]: the query being rendered.
  ///
  /// ### Returns
  /// `1` for [QueryType.exists], otherwise [QueryCriteria.getLimit].
  /// {@endtemplate}
  int? _limitOf(QueryCriteria criteria) {
    if (criteria.getType() == QueryType.exists) {
      return 1;
    }
    return criteria.getLimit();
  }

  /// {@template jetleaf_sql_query_rendering_render_projection}
  /// Renders the select list for [criteria].
  ///
  /// The [QueryType] decides the shape:
  ///
  /// | Type | Projection |
  /// | --- | --- |
  /// | [QueryType.count] | `COUNT(*)` |
  /// | [QueryType.exists] | `1` |
  /// | [QueryType.select] | all select columns, prefixed by `DISTINCT ` when distinct |
  /// | [QueryType.delete], [QueryType.update] | all select columns |
  ///
  /// ### Parameters
  /// - [criteria]: the query being rendered.
  /// - [metadata]: metadata of the root entity.
  /// - [alias]: the root alias, or `null` when columns are unqualified.
  ///
  /// ### Returns
  /// The projection expression.
  /// {@endtemplate}
  String _renderProjection(QueryCriteria criteria, EntityMetadata<dynamic> metadata, String? alias, JoinPlan joinPlan) {
    switch (criteria.getType()) {
      case QueryType.count:
        return 'COUNT(*)';
      case QueryType.exists:
        return '1';
      case QueryType.delete:
      case QueryType.update:
        return _fullProjection(metadata, alias);
      case QueryType.select:
        final distinct = criteria.isDistinct() ? 'DISTINCT ' : '';
        return '$distinct${_fullProjection(metadata, alias)}${_fetchProjection(joinPlan)}';
    }
  }

  /// {@template jetleaf_sql_query_rendering_fetch_projection}
  /// Projects fetched relationship columns as `<alias>_<column>`.
  ///
  /// The row mapper hydrates fetched to-one relationships from those
  /// prefixed keys, so each column of a fetch join is emitted with its alias
  /// applied to both the source and the result name.
  ///
  /// ### Parameters
  /// - [joinPlan]: the plan whose [JoinPlan.getFetchJoins] are projected.
  ///
  /// ### Returns
  /// The projection fragments, each prefixed with `, `, or an empty string
  /// when there are no fetch joins.
  /// {@endtemplate}
  String _fetchProjection(JoinPlan joinPlan) {
    final buffer = StringBuffer();
    for (final join in joinPlan.getFetchJoins().values) {
      for (final column in join.target.getColumns()) {
        buffer.write(
          ', ${escapeIdentifier(join.alias)}.${escapeIdentifier(column.getName())} '
          'AS ${escapeIdentifier('${join.alias}_${column.getName()}')}',
        );
      }
    }
    return buffer.toString();
  }

  /// {@template jetleaf_sql_query_rendering_full_projection}
  /// Renders every select column of [metadata], comma-separated.
  ///
  /// Each column name is escaped by the dialect. When [alias] is given, every
  /// column is qualified as `alias.column` so it stays unambiguous once joins
  /// are added; otherwise the bare column name is emitted.
  ///
  /// ### Parameters
  /// - [metadata]: metadata of the entity to project.
  /// - [alias]: table alias to qualify with, or `null`.
  ///
  /// ### Returns
  /// The comma-separated projection, or an empty string when the entity has
  /// no select columns.
  /// {@endtemplate}
  String _fullProjection(EntityMetadata<dynamic> metadata, String? alias) => _hierarchyColumns(metadata)
    .map((column) => alias == null
      ? escapeIdentifier(column.getName())
      : '${escapeIdentifier(alias)}.${escapeIdentifier(column.getName())}',
    )
    .join(', ');

  /// {@template jetleaf_sql_query_rendering_hierarchy_columns}
  /// Returns the select columns of [metadata] plus those of every concrete
  /// subclass when it participates in a single-table hierarchy.
  ///
  /// All classes share one table, so projecting the union lets the row mapper
  /// hydrate the actual subtype chosen by the discriminator. Duplicates are
  /// removed case-insensitively, and the discriminator column is added when it
  /// is not already among the mapped columns.
  ///
  /// ### Parameters
  /// - [metadata]: the queried entity.
  ///
  /// ### Returns
  /// Distinct columns in root-first order.
  /// {@endtemplate}
  List<ColumnMetadata> _hierarchyColumns(EntityMetadata<dynamic> metadata) {
    final result = <ColumnMetadata>[];
    final seen = <String>{};

    void add(EntityMetadata<dynamic> source) {
      for (final column in source.getColumns()) {
        if (seen.add(column.getName().toLowerCase())) result.add(column);
      }
    }

    add(metadata);
    if (metadata.getDiscriminatorColumn() == null) return result;

    final discriminator = metadata.getDiscriminatorColumn()!;
    if (seen.add(discriminator.toLowerCase())) {
      result.add(
        ColumnMetadata(name: discriminator, property: discriminator, fieldType: String),
      );
    }

    final rootType = metadata.getRootEntityType() ?? metadata.getEntityType();
    try {
      final root = Class.forType<dynamic>(rootType);
      for (final cls in [root, ...root.getSubClasses()]) {
        try {
          add(getMetadataRegistry().getForType(cls.getType()));
        } on Object {
          // A subclass without runtime metadata contributes nothing.
        }
      }
    } on Object {
      // No hierarchy available; project what the metadata declares.
    }

    return result;
  }

  /// {@template jetleaf_sql_query_rendering_hierarchy_union_source}
  /// Builds a `UNION ALL` source for a joined or table-per-class hierarchy
  /// root, or `null` when [metadata] is not such a root.
  ///
  /// Every concrete table is projected onto the same column list: columns it
  /// owns are selected, missing ones become `NULL`, and the discriminator is
  /// emitted as a literal so the row mapper can hydrate the actual subtype.
  /// Each class table is complete in the current mapping, so the union is a
  /// correct read model for both strategies. A single-table strategy, a
  /// subclass (non-root) or a hierarchy with fewer than two materialized
  /// tables returns `null`, and the renderer falls back to a plain table
  /// source.
  ///
  /// ### Parameters
  /// - [metadata]: the queried entity.
  ///
  /// ### Returns
  /// A parenthesized union source, without an alias.
  /// {@endtemplate}
  String? _hierarchyUnionSource(EntityMetadata<dynamic> metadata) {
    final strategy = metadata.getInheritanceStrategy();
    if (strategy == null ||
        strategy == InheritanceType.singleTable ||
        metadata.getRootEntityType() != null) {
      return null;
    }

    final sources = <EntityMetadata<dynamic>>[];
    try {
      final root = Class.forType<dynamic>(metadata.getEntityType());
      for (final cls in [root, ...root.getSubClasses()]) {
        try {
          sources.add(getMetadataRegistry().getForType(cls.getType()));
        } on Object {
          // An unmaterialized subclass cannot contribute a table.
        }
      }
    } on Object {
      return null;
    }

    if (sources.length < 2) return null;

    final columns = _hierarchyColumns(metadata);
    final discriminator = metadata.getDiscriminatorColumn()?.toLowerCase();

    final selects = <String>[];
    for (final source in sources) {
      final available = {
        for (final column in source.getColumns()) column.getName().toLowerCase(),
      };
      final discriminatorValue = source.getDiscriminatorValue();

      final projections = <String>[];
      for (final column in columns) {
        final name = column.getName();
        final lower = name.toLowerCase();
        if (lower == discriminator && discriminatorValue != null) {
          projections.add("'${discriminatorValue.replaceAll("'", "''")}' AS ${escapeIdentifier(name)}");
        } else if (available.contains(lower)) {
          projections.add(escapeIdentifier(name));
        } else {
          projections.add('NULL AS ${escapeIdentifier(name)}');
        }
      }

      selects.add('SELECT ${projections.join(', ')} FROM ${getQualifiedTable(source)}');
    }

    return '(${selects.join(' UNION ALL ')})';
  }

  /// {@template jetleaf_sql_query_rendering_render_where}
  /// Renders the `WHERE` predicate, or nothing when there is none.
  ///
  /// ### Parameters
  /// - [predicate]: the predicate tree, or `null`.
  /// - [metadata]: metadata of the root entity.
  /// - [ctx]: the render context tracking values and placeholders.
  /// - [joinPlan]: the plan resolving nested paths to aliases.
  /// - [alias]: the root alias, or `null`.
  ///
  /// ### Returns
  /// The predicate SQL without the `WHERE` keyword, or `null` when
  /// [predicate] is `null`.
  /// {@endtemplate}
  String? _renderWhere(
    Criterion? predicate,
    EntityMetadata<dynamic> metadata,
    SqlRenderContext ctx,
    JoinPlan joinPlan,
    String? alias,
  ) {
    if (predicate == null) return null;
    return _renderCriterion(predicate, metadata, ctx, joinPlan, alias);
  }

  /// {@template jetleaf_sql_query_rendering_render_criterion}
  /// Recursively renders one [Criterion] node.
  ///
  /// A [PartCriterion] delegates to [_renderPart]. A [CompositeCriterion] is
  /// wrapped in parentheses and its children are joined with ` OR ` when it is
  /// a disjunction, otherwise ` AND `, preserving the tree's grouping.
  ///
  /// ### Parameters
  /// - [criterion]: the node to render.
  /// - [metadata]: metadata of the root entity.
  /// - [ctx]: the render context tracking values and placeholders.
  /// - [joinPlan]: the plan resolving nested paths to aliases.
  /// - [alias]: the root alias, or `null`.
  ///
  /// ### Returns
  /// The SQL fragment for the node.
  /// {@endtemplate}
  String _renderCriterion(
    Criterion criterion,
    EntityMetadata<dynamic> metadata,
    SqlRenderContext ctx,
    JoinPlan joinPlan,
    String? alias,
  ) {
    return switch (criterion) {
      PartCriterion() => _renderPart(criterion.getPart(), metadata, ctx, joinPlan, alias),
      CompositeCriterion() => '(${criterion.getChildren().map((child) => _renderCriterion(child, metadata, ctx, joinPlan, alias)).join(criterion.isOr() ? ' OR ' : ' AND ')})',
    };
  }

  /// {@template jetleaf_sql_query_rendering_render_part}
  /// Renders one leaf [Part] into an SQL comparison.
  ///
  /// It first resolves the column reference for the part's property, then
  /// switches on its [PartOperator]. Most operators consume exactly one value
  /// with [SqlRenderContext.take] and emit one placeholder; `between` consumes
  /// two; `IN`/`NOT IN` expand a collection through [_inPlaceholders]; and the
  /// `IS NULL`/`IS NOT NULL`/boolean-literal operators consume nothing.
  ///
  /// A `null` value for equality becomes `IS [NOT] NULL` instead of a
  /// comparison with a placeholder. When the part is case-insensitive, the
  /// reference (and, for `equals`, `notEquals`, `matches` and the `LIKE`
  /// family, the placeholder) is wrapped in `LOWER(...)`; the ordering
  /// operators ignore that flag. `LIKE` variants add no wildcards themselves.
  ///
  /// `Matches` renders `REGEXP`, which SQLite does not provide: the SQLite
  /// dialect throws [UnsupportedOperationException] instead of degrading to
  /// `LIKE`. Emptiness, existence and geo operators are rejected with
  /// [QueryDerivationException] because they need subqueries or spatial
  /// functions this renderer does not generate.
  ///
  /// ### Parameters
  /// - [part]: the predicate part, carrying property, operator and flags.
  /// - [metadata]: metadata of the root entity.
  /// - [ctx]: the render context tracking values and placeholders.
  /// - [joinPlan]: the plan resolving nested paths to aliases.
  /// - [alias]: the root alias, or `null`.
  ///
  /// ### Returns
  /// The SQL comparison.
  /// {@endtemplate}
  String _renderPart(
    Part part,
    EntityMetadata<dynamic> metadata,
    SqlRenderContext ctx,
    JoinPlan joinPlan,
    String? alias,
  ) {
    final operator = part.getOperator();

    // Reject operators that cannot be expressed correctly before resolving the
    // column: emptiness tests target collection relationships, which have no
    // column of their own, and the failure should explain the real reason.
    if (operator.isEmptinessTest()) {
      throw QueryDerivationException(
        'Operator ${operator.getKeyword()} on "${part.getProperty()}" cannot be rendered as SQL: '
        'collection emptiness needs an EXISTS/NOT EXISTS subquery (an IS NULL check on a column '
        'would be wrong). Use an explicit @Query with EXISTS.',
      );
    }

    if (operator.isExistenceTest()) {
      throw QueryDerivationException(
        'Operator ${operator.getKeyword()} on "${part.getProperty()}" needs a predicate subquery, '
        'which is not supported. Use an explicit @Query.',
      );
    }

    final reference = _columnReference(part.getProperty(), metadata, joinPlan, alias);
    final ignoreCase = part.isIgnoreCase();

    String ci(String expr) => ignoreCase ? 'LOWER($expr)' : expr;

    switch (operator) {
      case PartOperator.equals:
        final value = ctx.takeRaw();
        if (value == null) return '$reference IS NULL';
        ctx.push(value);
        return '${ci(reference)} = ${ignoreCase ? 'LOWER(${ctx.placeholder()})' : ctx.placeholder()}';
      case PartOperator.notEquals:
        final value = ctx.takeRaw();
        if (value == null) return '$reference IS NOT NULL';
        ctx.push(value);
        return '${ci(reference)} <> ${ignoreCase ? 'LOWER(${ctx.placeholder()})' : ctx.placeholder()}';
      case PartOperator.like:
      case PartOperator.notLike:
      case PartOperator.startingWith:
      case PartOperator.endingWith:
      case PartOperator.containing:
      case PartOperator.notContaining:
        final negate = operator == PartOperator.notLike || operator == PartOperator.notContaining;
        ctx.take();
        return '${ci(reference)} ${negate ? 'NOT ' : ''}LIKE ${ignoreCase ? 'LOWER(${ctx.placeholder()})' : ctx.placeholder()}';
      case PartOperator.greaterThan:
        ctx.take();
        return '$reference > ${ctx.placeholder()}';
      case PartOperator.greaterThanEqual:
        ctx.take();
        return '$reference >= ${ctx.placeholder()}';
      case PartOperator.lessThan:
        ctx.take();
        return '$reference < ${ctx.placeholder()}';
      case PartOperator.lessThanEqual:
        ctx.take();
        return '$reference <= ${ctx.placeholder()}';
      case PartOperator.before:
        ctx.take();
        return '$reference < ${ctx.placeholder()}';
      case PartOperator.after:
        ctx.take();
        return '$reference > ${ctx.placeholder()}';
      case PartOperator.between:
        ctx.take();
        final first = ctx.placeholder();
        ctx.take();
        final second = ctx.placeholder();
        return '$reference BETWEEN $first AND $second';
      case PartOperator.in_:
        return _inPlaceholders(ctx, reference, negate: false);
      case PartOperator.notIn:
        return _inPlaceholders(ctx, reference, negate: true);
      case PartOperator.isTrue:
        return '$reference = TRUE';
      case PartOperator.isFalse:
        return '$reference = FALSE';
      case PartOperator.isNull:
        return '$reference IS NULL';
      case PartOperator.isNotNull:
        return '$reference IS NOT NULL';
      case PartOperator.matches:
        if (getName() == 'sqlite') {
          throw UnsupportedOperationException(
            'Operator Matches on "${part.getProperty()}" is not supported by SQLite: '
            'SQLite has no built-in REGEXP operator (it only works when the application '
            'registers a regexp function). Use an explicit query instead.',
          );
        }
        ctx.take();
        return '${ci(reference)} REGEXP ${ignoreCase ? 'LOWER(${ctx.placeholder()})' : ctx.placeholder()}';
      case PartOperator.near:
        return _renderNear(reference, ctx);
      case PartOperator.within:
        return _renderWithin(reference, ctx);
      case PartOperator.isEmpty:
      case PartOperator.isNotEmpty:
      case PartOperator.exists:
      case PartOperator.notExists:
        // Handled by the pre-checks above with operator-specific messages; the
        // cases keep the switch exhaustive over PartOperator.
        throw QueryDerivationException('Operator ${operator.getKeyword()} on "${part.getProperty()}" is not renderable as SQL');
    }
  }

  /// {@template jetleaf_sql_query_rendering_render_near}
  /// Renders a `Near` predicate as a distance comparison.
  ///
  /// The single argument must be a [GeoCircle]. Its center coordinates and
  /// radius are bound as three parameters in that order, then the dialect's
  /// spatial distance form is emitted:
  /// - PostgreSQL: `ST_DWithin(...::geography, ...::geography, meters)`;
  /// - MySQL: `ST_Distance_Sphere(...) <= meters`;
  /// - SQLite/SpatiaLite: `Distance(GeomFromGeoJSON(...), MakePoint(...)) <= meters`;
  /// - others: a generic `ST_DWithin`.
  ///
  /// ### Parameters
  /// - [reference]: the rendered column reference.
  /// - [ctx]: the render context.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the argument is not a [GeoCircle].
  /// {@endtemplate}
  String _renderNear(String reference, SqlRenderContext ctx) {
    final value = ctx.takeRaw();
    if (value is! GeoCircle) {
      throw QueryDerivationException('Near requires a GeoCircle argument, got ${value.runtimeType}');
    }

    ctx.push(value.center.longitude);
    final longitude = ctx.placeholder();
    ctx.push(value.center.latitude);
    final latitude = ctx.placeholder();
    ctx.push(value.radiusMeters);
    final radius = ctx.placeholder();

    return switch (getName()) {
      'postgresql' =>
        'ST_DWithin($reference::geography, ST_SetSRID(ST_MakePoint($longitude, $latitude), 4326)::geography, $radius)',
      'mysql' => 'ST_Distance_Sphere($reference, ST_SRID(ST_Point($longitude, $latitude), 4326)) <= $radius',
      'sqlite' =>
        'Distance(GeomFromGeoJSON($reference), MakePoint($longitude, $latitude, 4326)) <= $radius',
      _ => 'ST_DWithin($reference, ST_SetSRID(ST_MakePoint($longitude, $latitude), 4326), $radius)',
    };
  }

  /// {@template jetleaf_sql_query_rendering_render_within}
  /// Renders a `Within` predicate.
  ///
  /// The single argument must be a [Geometry] or a [GeoBox]. Its GeoJSON is
  /// encoded and bound as one parameter, then the dialect's containment form
  /// is emitted:
  /// - PostgreSQL/MySQL: `ST_Within(reference, ST_GeomFromGeoJSON(?))`;
  /// - SQLite/SpatiaLite: `Within(GeomFromGeoJSON(reference), GeomFromGeoJSON(?))`;
  /// - others: the generic `ST_Within` form.
  ///
  /// ### Parameters
  /// - [reference]: the rendered column reference.
  /// - [ctx]: the render context.
  ///
  /// ### Throws
  /// [QueryDerivationException] when the argument is not a supported shape.
  /// {@endtemplate}
  String _renderWithin(String reference, SqlRenderContext ctx) {
    final value = ctx.takeRaw();
    final geometry = value is GeoBox
        ? value.toGeoJson()
        : value is Geometry
            ? value.toGeoJson()
            : null;
    if (geometry == null) {
      throw QueryDerivationException(
        'Within requires a Geometry or GeoBox argument, got ${value.runtimeType}',
      );
    }

    ctx.push(jsonEncode(geometry));
    final placeholder = ctx.placeholder();

    return switch (getName()) {
      'sqlite' => 'Within(GeomFromGeoJSON($reference), GeomFromGeoJSON($placeholder))',
      _ => 'ST_Within($reference, ST_GeomFromGeoJSON($placeholder))',
    };
  }

  /// {@template jetleaf_sql_query_rendering_in_placeholders}
  /// Renders an `IN` or `NOT IN` list for [reference].
  ///
  /// It consumes the raw next value with [SqlRenderContext.takeRaw]. An
  /// iterable is expanded item by item; anything else is treated as a
  /// single-item list. Each item is bound with [SqlRenderContext.push] and
  /// gets its own placeholder.
  ///
  /// An empty collection is special-cased because `IN (NULL)` would match
  /// nothing in either polarity: it renders `1 = 0` for `IN` and `1 = 1` for
  /// `NOT IN`, preserving the correct truth value.
  ///
  /// ### Parameters
  /// - [ctx]: the render context.
  /// - [reference]: the already-resolved column reference.
  /// - [negate]: `true` for `NOT IN`.
  ///
  /// ### Returns
  /// The `IN`/`NOT IN` expression, or the constant fallback for an empty list.
  /// {@endtemplate}
  String _inPlaceholders(SqlRenderContext ctx, String reference, {required bool negate}) {
    final value = ctx.takeRaw();
    final items = value is Iterable ? value.toList(growable: false) : [value];

    // An empty collection must not degrade to `IN (NULL)`: that matches
    // nothing for both IN and NOT IN.
    if (items.isEmpty) {
      return negate ? '1 = 1' : '1 = 0';
    }

    final placeholders = StringBuffer();
    for (final item in items) {
      ctx.push(item);
      if (placeholders.isNotEmpty) {
        placeholders.write(', ');
      }
      placeholders.write(ctx.placeholder());
    }
    return '$reference ${negate ? 'NOT ' : ''}IN ($placeholders)';
  }

  /// {@template jetleaf_sql_query_rendering_column_reference}
  /// Resolves a dotted property [path] to an escaped SQL column reference.
  ///
  /// It walks the segments: for each non-final segment it looks up the
  /// relationship on the current metadata, moves to the join registered for
  /// the accumulated prefix, and switches to that join's alias and target
  /// metadata. The final segment must be a column of the metadata reached so
  /// far; it is escaped and qualified with the current alias when one exists.
  ///
  /// ### Parameters
  /// - [path]: the property path, for example `author.name`.
  /// - [metadata]: metadata of the root entity.
  /// - [joinPlan]: the plan holding the joins for each relationship prefix.
  /// - [alias]: the root alias, or `null`.
  ///
  /// ### Returns
  /// The escaped, optionally alias-qualified column reference.
  ///
  /// ### Throws
  /// [QueryDerivationException] when an intermediate segment is not a
  /// relationship or the final segment is not a column.
  /// {@endtemplate}
  String _columnReference(
    String path,
    EntityMetadata<dynamic> metadata,
    JoinPlan joinPlan,
    String? alias,
  ) {
    final segments = path.split('.');
    var current = metadata;
    var currentAlias = alias;

    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      final isLast = i == segments.length - 1;

      if (!isLast) {
        final relationship = current.getRelationshipByProperty(segment);
        if (relationship == null) {
          throw QueryDerivationException('Segment "$segment" of path "$path" is not a relationship — cannot navigate deeper');
        }

        final prefix = segments.take(i + 1).join('.');
        currentAlias = joinPlan.aliasFor(pathPrefix: prefix);
        current = joinPlan.metadataFor(pathPrefix: prefix);
        continue;
      }

      final column = current.getColumnByProperty(segment);
      if (column == null) {
        throw QueryDerivationException('No column "$segment" on ${current.getSimpleName()} for path "$path"');
      }

      final reference = escapeIdentifier(column.getName());
      return currentAlias == null
        ? reference
        : '${escapeIdentifier(currentAlias)}.$reference';
    }

    throw QueryDerivationException('Unable to resolve property path "$path"');
  }

  /// {@template jetleaf_sql_query_rendering_render_sort}
  /// Renders the `ORDER BY` body for [sort].
  ///
  /// Each order becomes a column reference followed by `ASC` or `DESC`. When
  /// the order is case-insensitive, the reference is wrapped in `LOWER(...)`
  /// so the database sorts case-insensitively. Entries are joined with `, `.
  ///
  /// ### Parameters
  /// - [sort]: the ordering to render; may be empty.
  /// - [metadata]: metadata of the root entity.
  /// - [joinPlan]: the plan resolving nested paths to aliases.
  /// - [alias]: the root alias, or `null`.
  ///
  /// ### Returns
  /// The comma-separated ordering, or an empty string when [sort] is empty.
  ///
  /// ### Throws
  /// [QueryDerivationException] when an order property cannot be resolved.
  /// {@endtemplate}
  String _renderSort(
    Sort sort,
    EntityMetadata<dynamic> metadata,
    JoinPlan joinPlan,
    String? alias,
  ) {
    if (sort.isEmpty()) return '';

    final orders = <String>[];
    for (final order in sort.toList()) {
      final reference = _columnReference(order.property, metadata, joinPlan, alias);
      final direction = order.direction.isDescending() ? 'DESC' : 'ASC';
      if (order.ignoreCase) {
        orders.add('LOWER($reference) $direction');
        continue;
      }
      orders.add('$reference $direction');
    }

    return orders.join(', ');
  }

  /// {@template jetleaf_sql_query_rendering_render_limit_offset}
  /// Renders the `LIMIT`/`OFFSET` pagination clause.
  ///
  /// A non-null [limit] emits `LIMIT n`. A non-null [offset] emits
  /// `OFFSET n`; when there is no limit it first emits the dialect's
  /// unbounded limit literal ([SqlDialect.getUnboundedLimitLiteral]), because
  /// engines such as PostgreSQL require a `LIMIT` before `OFFSET`.
  ///
  /// ### Parameters
  /// - [limit]: maximum rows, or `null`.
  /// - [offset]: rows to skip, or `null`.
  ///
  /// ### Returns
  /// The pagination clause, or an empty string when both are `null`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when either value is negative.
  /// {@endtemplate}
  String _renderLimitOffset(int? limit, int? offset) {
    final buffer = StringBuffer();
    if (limit != null) {
      buffer.write('LIMIT ${_checkInt(limit)}');
    }

    if (offset != null) {
      if (buffer.isNotEmpty) {
        buffer.write(' ');
      } else {
        buffer.write('LIMIT ${getUnboundedLimitLiteral()} ');
      }
      buffer.write('OFFSET ${_checkInt(offset)}');
    }

    return buffer.toString();
  }

  /// {@template jetleaf_sql_query_rendering_check_int}
  /// Validates one `LIMIT`/`OFFSET` value.
  ///
  /// SQL does not accept negative row counts or offsets, so they are rejected
  /// before they reach the statement.
  ///
  /// ### Parameters
  /// - [value]: the candidate limit or offset.
  ///
  /// ### Returns
  /// [value] unchanged when it is zero or positive.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [value] is negative.
  /// {@endtemplate}
  static int _checkInt(int value) {
    if (value < 0) {
      throw IllegalArgumentException('LIMIT/OFFSET must not be negative (got $value)');
    }
    return value;
  }
}