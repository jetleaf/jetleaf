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

import '../annotation/query.dart';
import '../exception/data_access_exception.dart';
import '../mapping/type_converter_registry.dart';
import '../paging/pageable.dart';
import '../paging/sort.dart';
import 'part.dart';
import 'part_tree.dart';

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
  /// Reflective [Class] handle for [BoundParameters].
  static final Class<BoundParameters> CLASS = Class<BoundParameters>(null, PackageNames.DATA);

  /// Empty parameter bindings constant.
  ///
  /// No positional values, no named values, and no page or sort. Useful as a
  /// neutral default when a query has no parameters.
  static const BoundParameters empty = BoundParameters(
    positional: [],
    named: {},
  );

  /// Ordered positional bind values.
  final List<Object?> _positional;

  /// Named bindings, keyed by placeholder name without the `:`.
  final Map<String, Object?> _named;

  /// The page request extracted from the method arguments, if any.
  final Pageable? _pageable;

  /// The sort extracted from the method arguments, if any.
  final Sort? _sort;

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
  const BoundParameters({
    required List<Object?> positional,
    required Map<String, Object?> named,
    Pageable? pageable,
    Sort? sort,
  })  : _positional = positional,
        _named = named,
        _pageable = pageable,
        _sort = sort;

  /// Returns the ordered positional bind values.
  ///
  /// ### Returns
  /// The list supplied at construction, in statement order. It may be empty.
  List<Object?> getPositional() => _positional;

  /// Returns the named parameter bindings (`:name`).
  ///
  /// ### Returns
  /// A map from placeholder name (without `:`) to value. It may be empty.
  Map<String, Object?> getNamed() => _named;

  /// Returns the extracted [Pageable] argument, if provided.
  ///
  /// ### Returns
  /// The page request found among the method arguments, or `null`.
  Pageable? getPageable() => _pageable;

  /// Returns the extracted [Sort] argument, if provided.
  ///
  /// ### Returns
  /// The sort found among the method arguments, or `null`.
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
  /// Reflective [Class] handle for [ParameterBinder].
  static final Class<ParameterBinder> CLASS = Class<ParameterBinder>(null, PackageNames.DATA);

  /// The registry that converts Dart values to column values.
  final TypeConverterRegistry _converters;

  /// Creates a binder.
  ///
  /// ### Parameters
  /// - [converters]: the registry to use. Defaults to
  ///   [TypeConverterRegistry.instance].
  ///
  /// {@macro jetleaf_parameter_binder}
  ParameterBinder([TypeConverterRegistry? converters])
      : _converters = converters ?? TypeConverterRegistry.instance;

  /// Returns the [TypeConverterRegistry] used by this binder.
  ///
  /// ### Returns
  /// The registry passed to the constructor, or the shared default.
  TypeConverterRegistry getConverters() => _converters;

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

  /// Binds [orderedArguments] against a derived [tree].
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

  /// Binds [orderedArguments] for a `@Query`-declared [method].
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

  Object? _toColumn(Object? value) {
    if (value == null) return null;
    if (value is Iterable) {
      return value.map(_toColumn).toList(growable: false);
    }
    return _converters.toColumn(value, value.runtimeType);
  }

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

final class _Unset {
  static final _Unset instance = _Unset._();
  const _Unset._();
}