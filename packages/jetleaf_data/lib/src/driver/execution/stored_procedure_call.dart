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

import '../client/query_result.dart';

/// {@template jetleaf_stored_procedure_call}
/// Contract describing one invocation of a stored procedure.
///
/// A call carries the procedure name plus the values to bind. Values can be
/// positional ([getParameters]), matching the procedure's parameter order, or
/// named ([getNamedParameters]) for drivers that support named binding. The
/// same call object is consumed by a [ProcedureExecutor].
///
/// ### Contract and invariants
/// - [getProcedureName] is never empty.
/// - [getParameters] and [getNamedParameters] return read-only views.
/// - The `add...` methods mutate the call and return it for chaining.
///
/// ### Usage Example
/// ```dart
/// final call = SimpleStoredProcedureCall('transfer_funds')
///   ..addParameter(100)
///   ..addNamedParameter('from_account', 'A-1');
/// ```
///
/// ### See Also
/// - [SimpleStoredProcedureCall]
/// - [ProcedureExecutor]
/// {@endtemplate}
abstract interface class StoredProcedureCall {
  /// {@template jetleaf_stored_procedure_call_class}
  /// Reflective [Class] handle for [StoredProcedureCall].
  ///
  /// [Class] is JetLeaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the call contract to the container
  /// and reflection utilities.
  /// {@endtemplate}
  static final Class<StoredProcedureCall> CLASS = Class<StoredProcedureCall>(null, PackageNames.DATA);

  /// {@template jetleaf_stored_procedure_call_get_procedure_name}
  /// Returns the stored procedure name.
  ///
  /// ### Returns
  /// The procedure identifier supplied at construction, as passed to the
  /// database; it may include a schema or catalog qualifier.
  ///
  /// ### See Also
  /// - [getParameters]
  /// {@endtemplate}
  String getProcedureName();

  /// {@template jetleaf_stored_procedure_call_get_parameters}
  /// Returns the positional bind values, in call order.
  ///
  /// The list is read-only; use [addParameter] to append.
  /// {@endtemplate}
  List<Object?> getParameters();

  /// {@template jetleaf_stored_procedure_call_get_named_parameters}
  /// Returns the named bind values keyed by parameter name.
  ///
  /// The map is read-only; use [addNamedParameter] to add an entry. Later
  /// values for the same name replace earlier ones.
  /// {@endtemplate}
  Map<String, Object?> getNamedParameters();

  /// {@template jetleaf_stored_procedure_call_add_parameter}
  /// Appends a positional bind [value].
  ///
  /// ### Parameters
  /// - [value]: the value to bind at the next positional slot.
  ///
  /// ### Returns
  /// This call, so calls can be chained.
  /// {@endtemplate}
  StoredProcedureCall addParameter(Object? value);

  /// {@template jetleaf_stored_procedure_call_add_named_parameter}
  /// Adds or replaces a named bind [value] under [name].
  ///
  /// ### Parameters
  /// - [name]: the procedure parameter name.
  /// - [value]: the value to bind.
  ///
  /// ### Returns
  /// This call, so calls can be chained.
  /// {@endtemplate}
  StoredProcedureCall addNamedParameter(String name, Object? value);
}

/// {@template jetleaf_simple_stored_procedure_call}
/// Default mutable [StoredProcedureCall] implementation.
///
/// It stores positional values in a list and named values in a map, both
/// exposed read-only. Equality is value-based over the procedure name and the
/// current bindings, so two calls are equal only when they would invoke the
/// same procedure with the same values.
///
/// ### See Also
/// - [StoredProcedureCall]
/// - [ProcedureExecutor]
/// {@endtemplate}
final class SimpleStoredProcedureCall with EqualsAndHashCode implements StoredProcedureCall {
  /// {@template jetleaf_simple_stored_procedure_call_class}
  /// Reflective [Class] handle for [SimpleStoredProcedureCall].
  ///
  /// [Class] is JetLeaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the call to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<SimpleStoredProcedureCall> CLASS = Class<SimpleStoredProcedureCall>(null, PackageNames.DATA);

  /// {@template jetleaf_simple_stored_procedure_call_procedure_name}
  /// The procedure to invoke, fixed at construction.
  ///
  /// Guaranteed non-empty by the constructor and returned by
  /// [getProcedureName].
  /// {@endtemplate}
  final String _procedureName;

  /// {@template jetleaf_simple_stored_procedure_call_parameters}
  /// Positional bind values, in call order.
  ///
  /// Appended by [addParameter] and exposed as a read-only view by
  /// [getParameters]. Empty until a value is added.
  /// {@endtemplate}
  final List<Object?> _parameters = [];

  /// {@template jetleaf_simple_stored_procedure_call_named_parameters}
  /// Named bind values keyed by parameter name.
  ///
  /// Written by [addNamedParameter], where a later value for an existing name
  /// replaces the earlier one, and exposed as a read-only view by
  /// [getNamedParameters]. Empty until an entry is added.
  /// {@endtemplate}
  final Map<String, Object?> _namedParameters = {};

  /// {@template jetleaf_simple_stored_procedure_call_constructor}
  /// Creates an empty call for the procedure named [procedureName].
  ///
  /// ### Parameters
  /// - [procedureName]: the stored procedure to invoke.
  ///
  /// ### Throws
  /// An [IllegalArgumentException] when [procedureName] is empty.
  /// {@endtemplate}
  SimpleStoredProcedureCall(this._procedureName) {
    if (_procedureName.isEmpty) {
      throw IllegalArgumentException('procedureName: must not be empty (got _procedureName)');
    }
  }

  /// {@template jetleaf_simple_stored_procedure_call_with_parameters}
  /// Creates a call preloaded with positional [parameters].
  ///
  /// ### Parameters
  /// - [procedureName]: the stored procedure to invoke.
  /// - [parameters]: positional bind values, in order.
  ///
  /// ### Returns
  /// A call whose [getParameters] contains [parameters].
  ///
  /// ### Throws
  /// An [IllegalArgumentException] when [procedureName] is empty.
  /// {@endtemplate}
  factory SimpleStoredProcedureCall.withParameters(String procedureName, List<Object?> parameters) {
    final call = SimpleStoredProcedureCall(procedureName);
    for (final parameter in parameters) {
      call.addParameter(parameter);
    }
    return call;
  }

  @override
  String getProcedureName() => _procedureName;

  @override
  List<Object?> getParameters() => List.unmodifiable(_parameters);

  @override
  Map<String, Object?> getNamedParameters() => Map.unmodifiable(_namedParameters);

  @override
  StoredProcedureCall addParameter(Object? value) {
    _parameters.add(value);
    return this;
  }

  @override
  StoredProcedureCall addNamedParameter(String name, Object? value) {
    _namedParameters[name] = value;
    return this;
  }

  @override
  List<Object?> equalizedProperties() => [_procedureName, _parameters, _namedParameters];
}

/// {@template jetleaf_procedure_executor}
/// SPI for drivers that can run stored procedures.
///
/// It is intentionally separate from `DatabaseClient`: a driver implements it
/// only when it can build and execute a procedure call for its dialect, so
/// clients without procedure support stay unaffected. No dialect changes are
/// required; the executor owns dialect-specific rendering.
///
/// ### Contract and invariants
/// - [executeProcedure] runs exactly one call and returns its result.
/// - Implementations must not mutate the supplied [StoredProcedureCall].
/// - A procedure may return rows, an affected-row count, out parameters or
///   nothing; the [QueryResult] models all of them.
///
/// ### See Also
/// - [StoredProcedureCall]
/// - [SimpleStoredProcedureCall]
/// - [QueryResult]
/// {@endtemplate}
abstract interface class ProcedureExecutor {
  /// {@template jetleaf_procedure_executor_class}
  /// Reflective [Class] handle for [ProcedureExecutor].
  ///
  /// [Class] is JetLeaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the executor contract to the container
  /// and reflection utilities.
  /// {@endtemplate}
  static final Class<ProcedureExecutor> CLASS = Class<ProcedureExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_procedure_executor_execute_procedure}
  /// Executes [call] and returns its result.
  ///
  /// ### Parameters
  /// - [call]: the procedure name and bind values.
  ///
  /// ### Returns
  /// The procedure's [QueryResult]; an empty result when it returns nothing.
  ///
  /// ### Throws
  /// The driver's exception when the procedure is missing, the bindings do not
  /// match, or the connection fails.
  /// {@endtemplate}
  Future<QueryResult> executeProcedure(StoredProcedureCall call);
}
