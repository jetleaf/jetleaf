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

import 'package:jetleaf_core/lang.dart';

import '../annotation/query.dart';
import '../exception/mapping_exception.dart';
import '../mapping/type_converter_registry.dart';
import '../paging/pageable.dart';
import '../paging/sort.dart';
import './part.dart';
import './part_tree.dart';

/// {@template jetleaf_bound_parameters}
/// The bound arguments for one repository query execution.
///
/// It carries three things:
/// - positional bind values, in the order the statement expects them;
/// - named bindings for `:param` placeholders;
/// - the [Pageable] or [Sort] extracted from the method arguments, when the
///   method declared one.
///
/// [ParameterBinder] produces instances of this type. The collections are
/// stored as given: the binder passes unmodifiable ones, but a caller that
/// constructs this class directly is responsible for not mutating them
/// afterwards.
/// {@endtemplate}
final class BoundParameters with EqualsAndHashCode {
  /// {@template jetleaf_query_bound_parameters_class}
  /// Reflective [Class] handle for [BoundParameters].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<BoundParameters>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### See Also
  /// - [BoundParameters]
  /// {@endtemplate}
  static final Class<BoundParameters> CLASS = Class<BoundParameters>(null, PackageNames.DATA);

  /// {@template jetleaf_query_bound_parameters_empty}
  /// Empty parameter bindings constant.
  ///
  /// No positional values, no named values, and no page or sort. Useful as a
  /// neutral default when a query has no parameters.
  /// {@endtemplate}
  static const BoundParameters empty = BoundParameters(
    positional: [],
    named: {},
  );

  /// {@template jetleaf_query_bound_parameters_positional}
  /// Positional bind values, in statement order.
  ///
  /// Produced by [ParameterBinder.bindDerived] or taken from the tail of a
  /// named binding's arguments. Exposed by [getPositional].
  /// {@endtemplate}
  final List<Object?> _positional;

  /// {@template jetleaf_query_bound_parameters_named}
  /// Named bind values for `:placeholder`s, keyed without the colon.
  ///
  /// Produced by [ParameterBinder.bindNamed]. Exposed by [getNamed].
  /// {@endtemplate}
  final Map<String, Object?> _named;

  /// {@template jetleaf_query_bound_parameters_pageable}
  /// The [Pageable] extracted from the method arguments, if any.
  ///
  /// It is kept apart from the bind values so the caller can apply the page to
  /// the statement. Exposed by [getPageable].
  /// {@endtemplate}
  final Pageable? _pageable;

  /// {@template jetleaf_query_bound_parameters_sort}
  /// The [Sort] extracted from the method arguments, if any.
  ///
  /// It is kept apart from the bind values so the caller can apply the ordering
  /// to the statement. Exposed by [getSort].
  /// {@endtemplate}
  final Sort? _sort;

  /// {@template jetleaf_query_bound_parameters_constructor}
  /// Creates a binding result.
  ///
  /// ### Parameters
  /// - [positional]: values for positional placeholders.
  /// - [named]: values for `:name` placeholders.
  /// - [pageable]: an optional page request separated from the values.
  /// - [sort]: an optional sort separated from the values.
  ///
  /// The collections are stored by reference; pass unmodifiable ones if the
  /// result must be immutable.
  /// {@endtemplate}
  const BoundParameters({
    required List<Object?> positional,
    required Map<String, Object?> named,
    Pageable? pageable,
    Sort? sort,
  })  : _positional = positional,
        _named = named,
        _pageable = pageable,
        _sort = sort;

  /// {@template jetleaf_query_bound_parameters_get_positional}
  /// Returns the ordered positional bind values.
  ///
  /// ### Returns
  /// The list supplied at construction, in statement order. It may be empty.
  /// {@endtemplate}
  List<Object?> getPositional() => _positional;

  /// {@template jetleaf_query_bound_parameters_get_named}
  /// Returns the named parameter bindings (`:name`).
  ///
  /// ### Returns
  /// A map from placeholder name (without `:`) to value. It may be empty.
  /// {@endtemplate}
  Map<String, Object?> getNamed() => _named;

  /// {@template jetleaf_query_bound_parameters_get_pageable}
  /// Returns the extracted [Pageable] argument, if provided.
  ///
  /// ### Returns
  /// The page request found among the method arguments, or `null`.
  /// {@endtemplate}
  Pageable? getPageable() => _pageable;

  /// {@template jetleaf_query_bound_parameters_get_sort}
  /// Returns the extracted [Sort] argument, if provided.
  ///
  /// ### Returns
  /// The sort found among the method arguments, or `null`.
  /// {@endtemplate}
  Sort? getSort() => _sort;

  @override
  List<Object?> equalizedProperties() => [
    _positional,
    _named,
    _pageable,
    _sort,
  ];
}

/// {@template jetleaf_parameter_binder}
/// Turns repository method arguments into the values a query executes with.
///
/// Two binding modes share one class:
/// - [bindDerived] for derived queries: it walks a [PartTree] and consumes one
///   argument per predicate parameter, in method-name order.
/// - [bindNamed] for declared queries: it maps arguments to `:name`
///   placeholders using `@Param` or the Dart parameter name.
///
/// Both modes:
/// - separate [Pageable] and [Sort] arguments from the value arguments;
/// - convert every value to its column representation through
///   [TypeConverterRegistry];
/// - wrap `StartingWith`, `EndingWith` and `Containing` string values with SQL
///   `LIKE` wildcards;
/// - return [BoundParameters].
///
/// The static helpers [normalizeArguments] and [normalizeExecutableArgument]
/// line the raw or intercepted arguments up with the method's declaration
/// order before binding.
///
/// ### Errors
/// Binding failures throw [QueryDerivationException], with the repository
/// method name in the message.
///
/// ### Example
/// ```dart
/// final binder = ParameterBinder();
/// final ordered = ParameterBinder.normalizeArguments(
///   positional,
///   named,
///   method,
///   methodName: 'findByLastName',
/// );
/// final bound = binder.bindDerived(
///   ordered,
///   tree,
///   methodName: 'findByLastName',
/// );
/// ```
/// {@endtemplate}
final class ParameterBinder with EqualsAndHashCode {
  /// {@template jetleaf_query_parameter_binder_class}
  /// Reflective [Class] handle for [ParameterBinder].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<ParameterBinder>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### See Also
  /// - [ParameterBinder]
  /// {@endtemplate}
  static final Class<ParameterBinder> CLASS = Class<ParameterBinder>(null, PackageNames.DATA);

  /// {@template jetleaf_query_parameter_binder_converters}
  /// The registry that converts Dart values to column values.
  ///
  /// Converters turn a Dart attribute value into the representation a column
  /// expects (and back), so the binder hands the dialect values it can bind
  /// directly.
  /// {@endtemplate}
  final TypeConverterRegistry _converters;

  /// {@template jetleaf_query_parameter_binder_constructor}
  /// Creates a binder.
  ///
  /// ### Parameters
  /// - [converters]: the registry to use. Defaults to
  ///   [TypeConverterRegistry.instance].
  ///
  /// {@macro jetleaf_parameter_binder}
  /// {@endtemplate}
  ParameterBinder([TypeConverterRegistry? converters])
      : _converters = converters ?? TypeConverterRegistry.instance;

  /// {@template jetleaf_query_parameter_binder_get_converters}
  /// Returns the [TypeConverterRegistry] used by this binder.
  ///
  /// ### Returns
  /// The registry passed to the constructor, or the shared default.
  /// {@endtemplate}
  TypeConverterRegistry getConverters() => _converters;

  /// {@template jetleaf_query_parameter_binder_normalize_arguments}
  /// Normalizes positional and named call arguments into the declaration order
  /// of [method]'s parameters.
  ///
  /// ### Parameters
  /// - [positionalArguments]: the arguments passed positionally.
  /// - [namedArguments]: the arguments passed by name, keyed by [Symbol].
  /// - [method]: the method whose parameter list defines the order.
  /// - [methodName]: the name used in error messages.
  ///
  /// ### Returns
  /// One entry per declared parameter, in declaration order. Optional
  /// parameters that were not supplied become `null`. Extra positional
  /// arguments are appended at the end.
  ///
  /// ### Throws
  /// [QueryDerivationException] when a required parameter has no argument.
  ///
  /// ### Behavior
  /// Positional parameters consume the positional arguments in order; named
  /// parameters are matched by `Symbol(parameter name)`. Named arguments that
  /// match no parameter are ignored.
  ///
  /// ### Example
  /// For `Future<User?> find(String email, {bool active = true})`:
  /// ```dart
  /// final ordered = ParameterBinder.normalizeArguments(
  ///   ['ada@example.com'],
  ///   {Symbol('active'): false},
  ///   method,
  ///   methodName: 'find',
  /// );
  /// // ['ada@example.com', false]
  /// ```
  /// {@endtemplate}
  static List<Object?> normalizeArguments(
    List<Object?> positionalArguments,
    Map<Symbol, Object?> namedArguments,
    Method method, {
    required String methodName,
  }) {
    final parameters = method.getParameters().toList();
    final result = List<Object?>.filled(parameters.length, _Unset.instance);

    var positionalIndex = 0;
    for (var i = 0; i < parameters.length; i++) {
      final parameter = parameters[i];
      if (parameter.isPositional()) {
        if (positionalIndex < positionalArguments.length) {
          result[i] = positionalArguments[positionalIndex++];
        }
        continue;
      }

      final name = parameter.getName();
      final symbol = Symbol(name);
      if (namedArguments.containsKey(symbol)) {
        result[i] = namedArguments[symbol];
      }
    }

    while (positionalIndex < positionalArguments.length) {
      result.add(positionalArguments[positionalIndex++]);
    }

    for (var i = 0; i < result.length; i++) {
      if (identical(result[i], _Unset.instance)) {
        final parameter = i < parameters.length ? parameters[i] : null;
        if (parameter != null && parameter.isOptional()) {
          result[i] = null;
          continue;
        }

        throw QueryDerivationException(
          'Missing argument for parameter "${parameter?.getName() ?? i}" of $methodName',
          methodName: methodName,
        );
      }
    }

    return result;
  }

  /// {@template jetleaf_query_parameter_binder_normalize_executable_argument}
  /// Normalizes an [ExecutableArgument] from Jetleaf's interception pipeline
  /// into declaration order for [method].
  ///
  /// ### Parameters
  /// - [argument]: the intercepted invocation's arguments, with named entries
  ///   keyed by `String`.
  /// - [method]: the method whose parameter list defines the order.
  /// - [methodName]: the name used in error messages.
  ///
  /// ### Returns
  /// The same result as [normalizeArguments], after converting the named keys
  /// to [Symbol]s.
  /// {@endtemplate}
  static List<Object?> normalizeExecutableArgument(
    ExecutableArgument argument,
    Method method, {
    required String methodName,
  }) {
    final namedBySymbol = <Symbol, Object?>{
      for (final entry in argument.getNamedArguments().entries) ...{
        Symbol(entry.key): entry.value
      },
    };
    return normalizeArguments(
      argument.getPositionalArguments(),
      namedBySymbol,
      method,
      methodName: methodName,
    );
  }

  /// {@template jetleaf_query_parameter_binder_bind_derived}
  /// Binds [orderedArguments] against a derived [tree].
  ///
  /// ### Parameters
  /// - [orderedArguments]: arguments in method declaration order, usually from
  ///   [normalizeArguments].
  /// - [tree]: the parsed method name, whose parts define the predicates.
  /// - [methodName]: the name used in error messages.
  ///
  /// ### Returns
  /// A [BoundParameters] with the positional values for each predicate
  /// parameter, an empty named map, and the extracted [Pageable]/[Sort].
  ///
  /// ### Behavior
  /// - [Pageable] and [Sort] arguments are removed from the value stream and
  ///   kept on the result. If several are supplied, the last one wins.
  /// - Parts are consumed in order, `part.getParameterCount()` values each.
  /// - `In` and `NotIn` require an [Iterable] and convert each element to its
  ///   column value.
  /// - `StartingWith`, `EndingWith`, `Containing` and `NotContaining` wrap
  ///   string values with `%`.
  /// - `Matches` keeps the regular expression verbatim (no wildcards) and
  ///   requires a [String] argument.
  /// - Argument-free operators (`IsNull`, `IsNotNull`, `True`, `False`,
  ///   `IsEmpty`, `IsNotEmpty`, `Exists`, `NotExists`) consume nothing.
  ///
  /// ### Throws
  /// [QueryDerivationException] when there are too few arguments for a part,
  /// when an `In`/`NotIn` argument is not iterable, when a `Matches` argument
  /// is not a [String], or when arguments remain after all parts are consumed.
  /// {@endtemplate}
  BoundParameters bindDerived(
    List<Object?> orderedArguments,
    PartTree tree, {
    required String methodName,
  }) {
    final positional = <Object?>[];
    Pageable? pageable;
    Sort? sort;

    final valueArgs = <Object?>[];
    for (final argument in orderedArguments) {
      if (argument is Pageable) {
        pageable = argument;
        continue;
      }
      if (argument is Sort) {
        sort = argument;
        continue;
      }
      valueArgs.add(argument);
    }

    var cursor = 0;
    for (final part in tree.getParts()) {
      final paramCount = part.getParameterCount();
      final op = part.getOperator();
      for (var i = 0; i < paramCount; i++) {
        if (cursor >= valueArgs.length) {
          throw QueryDerivationException(
            'Not enough arguments for "${part.getProperty()}" in $methodName — expected $paramCount',
            methodName: methodName,
          );
        }

        final raw = valueArgs[cursor++];

        if (op == PartOperator.matches && raw is! String) {
          throw QueryDerivationException(
            'Operator ${op.getKeyword()} on "${part.getProperty()}" requires a String regular expression argument, got ${raw.runtimeType}',
            methodName: methodName,
          );
        }

        if (op == PartOperator.in_ || op == PartOperator.notIn) {
          if (raw is! Iterable) {
            throw QueryDerivationException(
              'Operator ${op.getKeyword()} on "${part.getProperty()}" requires an Iterable argument, got ${raw.runtimeType}',
              methodName: methodName,
            );
          }

          positional.add(_toColumn(raw.toList(growable: false)));
          continue;
        }

        positional.add(_toColumn(_wrapLikeValue(part, raw)));
      }
    }

    if (cursor < valueArgs.length) {
      throw QueryDerivationException(
        'Too many arguments for $methodName — consumed $cursor of ${valueArgs.length}',
        methodName: methodName,
      );
    }

    return BoundParameters(
      positional: List.unmodifiable(positional),
      named: const {},
      pageable: pageable,
      sort: sort,
    );
  }

  /// {@template jetleaf_query_parameter_binder_bind_named}
  /// Binds [orderedArguments] for a `@Query`-declared [method].
  ///
  /// ### Parameters
  /// - [orderedArguments]: arguments in method declaration order.
  /// - [method]: supplies the parameter names and `@Param` annotations.
  /// - [methodName]: the name used for context.
  /// - [query]: the declared statement. It is accepted for callers that have
  ///   it, but binding currently uses only the method parameters.
  ///
  /// ### Returns
  /// A [BoundParameters] whose named map holds one entry per value argument,
  /// keyed by `@Param`'s name or the Dart parameter name, plus any extracted
  /// [Pageable]/[Sort]. Arguments beyond the declared parameters become
  /// positional values.
  ///
  /// ### Behavior
  /// - [Pageable] and [Sort] arguments are extracted and not bound by name.
  /// - Duplicate names overwrite earlier entries.
  /// - Named bindings the query does not use are simply ignored later.
  /// - Placeholder existence is not checked here; the query expander checks it.
  /// {@endtemplate}
  BoundParameters bindNamed(
    List<Object?> orderedArguments,
    Method method, {
    required String methodName,
    required String query,
  }) {
    final positional = <Object?>[];
    final named = <String, Object?>{};
    Pageable? pageable;
    Sort? sort;

    final parameters = method.getParameters().toList();
    for (var i = 0; i < orderedArguments.length && i < parameters.length; i++) {
      final argument = orderedArguments[i];
      final parameter = parameters[i];

      if (argument is Pageable) {
        pageable = argument;
        continue;
      }
      if (argument is Sort) {
        sort = argument;
        continue;
      }

      final paramAnnotation = parameter.getDirectAnnotation<Param>();
      final name = paramAnnotation?.name ?? parameter.getName();
      named[name] = _toColumn(argument);
    }

    for (var i = parameters.length; i < orderedArguments.length; i++) {
      positional.add(_toColumn(orderedArguments[i]));
    }

    return BoundParameters(
      positional: List.unmodifiable(positional),
      named: Map.unmodifiable(named),
      pageable: pageable,
      sort: sort,
    );
  }

  /// {@template jetleaf_query_parameter_binder_to_column}
  /// Converts one Dart value to its column representation.
  ///
  /// `null` stays `null`, an [Iterable] is converted element by element into a
  /// list, and anything else goes through [TypeConverterRegistry.toColumn]
  /// with its runtime type.
  ///
  /// ### Parameters
  /// - [value]: the Dart value to convert.
  ///
  /// ### Returns
  /// `null`, a converted list, or the registry's column form of the value.
  /// {@endtemplate}
  Object? _toColumn(Object? value) {
    if (value == null) return null;
    if (value is Iterable) {
      return value.map(_toColumn).toList(growable: false);
    }
    return _converters.toColumn(value, value.runtimeType);
  }

  /// {@template jetleaf_query_parameter_binder_wrap_like_value}
  /// Adds `LIKE` wildcards around a string value when the part needs them.
  ///
  /// Only [String] values are wrapped:
  /// - `StartingWith`: `value%`
  /// - `EndingWith`: `%value`
  /// - `Containing` and `NotContaining`: `%value%`
  ///
  /// Any other operator or value is returned unchanged.
  ///
  /// ### Parameters
  /// - [part]: the part whose operator decides the wildcard placement.
  /// - [value]: the raw bound value.
  ///
  /// ### Returns
  /// The wildcard-wrapped string, or [value] unchanged.
  /// {@endtemplate}
  Object? _wrapLikeValue(Part part, Object? value) {
    if (value is! String) return value;

    switch (part.getOperator()) {
      case PartOperator.startingWith:
        return '$value%';
      case PartOperator.endingWith:
        return '%$value';
      case PartOperator.containing:
      case PartOperator.notContaining:
        return '%$value%';
      default:
        return value;
    }
  }

  @override
  List<Object?> equalizedProperties() => [_converters];
}

/// {@template jetleaf_query_unset}
/// Sentinel that distinguishes "argument not supplied" from an explicit
/// `null` while normalizing arguments.
///
/// [ParameterBinder.normalizeArguments] fills slots with it, then replaces
/// remaining sentinels with `null` for optional parameters or reports a missing
/// argument for required ones.
///
/// It exists because a `null` argument is a legitimate value: the slot for an
/// omitted argument must be distinguishable from one that was passed `null`
/// explicitly.
/// {@endtemplate}
final class _Unset {
  /// {@template jetleaf_query_unset_instance}
  /// The single sentinel instance.
  ///
  /// It marks a parameter slot that has received no argument yet, so an
  /// explicit `null` can be told apart from "not supplied".
  /// {@endtemplate}
  static final _Unset instance = _Unset._();

  /// {@template jetleaf_query_unset_constructor}
  /// Creates the private sentinel.
  ///
  /// The constructor is private so [instance] stays the only value; identity
  /// checks against it are what detect an unfilled slot.
  /// {@endtemplate}
  const _Unset._();
}