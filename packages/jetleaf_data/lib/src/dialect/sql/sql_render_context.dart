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
import '../base/sql_dialect.dart';

/// {@template jetleaf_sql_render_context}
/// Mutable state threaded through one SQL query rendering.
///
/// The renderer walks a [Criterion] tree and, for every predicate part, needs
/// two things: the next value from the query's positional argument list, and
/// the placeholder text to put in the SQL. [SqlRenderContext] owns both sides:
/// it consumes [source] values in order, records the values that actually end
/// up bound in [effectiveValues], and formats placeholders in the
/// [dialect]'s style.
///
/// Keeping the consumed values separate from the source list is what makes the
/// placeholder numbering correct: operators may consume a value without
/// binding it, or expand one collection into many bound values, and
/// [effectiveValues] always mirrors the placeholders that were emitted.
///
/// ### Contract and invariants
/// - [source] is read-only input; it is never mutated.
/// - Values are consumed exactly once and in order.
/// - After rendering, [effectiveValues] is the positional parameter list to
///   pass to the driver alongside the SQL.
/// - Consuming more values than [source] holds throws
///   [IllegalStateException].
///
/// ### See Also
/// - [SqlDialect]
/// - [QueryCriteria]
/// {@endtemplate}
final class SqlRenderContext {
  /// {@template jetleaf_sql_render_context_dialect}
  /// The dialect whose parameter style drives [placeholder].
  ///
  /// It is also available to the renderer for identifier escaping and other
  /// engine-specific decisions.
  /// {@endtemplate}
  final SqlDialect dialect;
  /// {@template jetleaf_sql_render_context_source}
  /// The positional argument values supplied by the query, in predicate order.
  ///
  /// They are consumed one by one through [take] or [takeRaw]. The list is
  /// never modified, so it can be reused as the original argument list.
  /// {@endtemplate}
  final List<Object?> source;
  /// {@template jetleaf_sql_render_context_source_index}
  /// Index of the next unconsumed value in [source].
  ///
  /// Starts at `0` and advances only through [takeRaw]. When it reaches
  /// [source]'s length, further consumption throws.
  /// {@endtemplate}
  int _sourceIndex = 0;
  /// {@template jetleaf_sql_render_context_effective_values}
  /// The values actually bound, in placeholder order.
  ///
  /// [take] appends each consumed value, and [push] appends values that did
  /// not come from [source] (the items of an `IN` collection). Its length is
  /// the 1-based index used by dollar-numbered placeholders.
  /// {@endtemplate}
  final List<Object?> effectiveValues = [];

  /// {@template jetleaf_sql_render_context_constructor}
  /// Creates a context for rendering with [dialect] over [source].
  ///
  /// The context starts at the beginning of [source] with no bound values yet.
  ///
  /// ### Parameters
  /// - [dialect]: the dialect that determines placeholder syntax.
  /// - [source]: the query's positional argument values.
  /// {@endtemplate}
  SqlRenderContext(this.dialect, this.source);

  /// {@template jetleaf_sql_render_context_take}
  /// Consumes the next source value and records it as bound.
  ///
  /// Most operators call this once per placeholder: the value is both removed
  /// from [source] and appended to [effectiveValues], so a later
  /// [placeholder] addresses it.
  ///
  /// ### Returns
  /// The consumed value, which may be `null` (for example a null equality
  /// check).
  ///
  /// ### Throws
  /// [IllegalStateException] when [source] is exhausted.
  /// {@endtemplate}
  Object? take() {
    final value = takeRaw();
    effectiveValues.add(value);
    return value;
  }

  /// {@template jetleaf_sql_render_context_take_raw}
  /// Consumes the next source value without recording it as bound.
  ///
  /// It is used when one argument expands into several bound values, as with
  /// `IN`: the collection is consumed here, then each item is bound separately
  /// with [push].
  ///
  /// ### Returns
  /// The next value from [source], possibly `null`.
  ///
  /// ### Throws
  /// [IllegalStateException] when [source] is exhausted.
  /// {@endtemplate}
  Object? takeRaw() {
    if (_sourceIndex >= source.length) {
      throw IllegalStateException('Predicate consumes more values than supplied');
    }
    return source[_sourceIndex++];
  }

  /// {@template jetleaf_sql_render_context_push}
  /// Records [value] as bound without consuming from [source].
  ///
  /// Used for values derived from an already-consumed argument, such as each
  /// item of an `IN` collection, so that every emitted placeholder has a
  /// matching parameter.
  ///
  /// ### Parameters
  /// - [value]: the value to append to [effectiveValues].
  /// {@endtemplate}
  void push(Object? value) => effectiveValues.add(value);

  /// {@template jetleaf_sql_render_context_placeholder}
  /// Returns the placeholder for the most recently recorded bound value.
  ///
  /// For [SqlParameterStyle.questionMark] it is always `?`. For
  /// [SqlParameterStyle.dollarNumbered] it is `$N`, where `N` is
  /// [effectiveValues]'s length, so call it after [take] or [push].
  ///
  /// ### Returns
  /// The placeholder text for the dialect's parameter style.
  /// {@endtemplate}
  String placeholder() {
    switch (dialect.getParameterStyle()) {
      case SqlParameterStyle.questionMark:
        return '?';
      case SqlParameterStyle.dollarNumbered:
        return '\$${effectiveValues.length}';
    }
  }
}
