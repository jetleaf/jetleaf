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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_query_procedure_method_executor_type}
/// Contract for executing **stored procedures** on behalf of `@Procedure`
/// repository methods.
///
/// A `DatabaseClient` (or a driver adapter) can implement it when the engine
/// supports stored procedures. The repository layer depends on this interface
/// only, so a client that cannot run procedures still satisfies the query
/// pipeline by reporting [supportsProcedures] as `false`.
///
/// ### Contract and invariants
/// - [supportsProcedures] is a cheap capability check; callers use it before
///   building a statement.
/// - [executeProcedure] returns the first result the procedure produces: a
///   scalar, a row map, or a list of row maps. Interpreting it is the caller's
///   job.
/// - When procedures are not supported, [executeProcedure] throws an
///   [UnsupportedOperationException] rather than returning `null`.
///
/// ### See Also
/// - `Procedure` annotation
/// - [DefaultProcedureMethodExecutor]
/// {@endtemplate}
abstract interface class ProcedureMethodExecutor {
  /// {@template jetleaf_query_procedure_method_executor_class}
  /// Reflective [Class] handle for [ProcedureMethodExecutor].
  ///
  /// It identifies the contract in Jetleaf's materialized runtime registry,
  /// so `Class<ProcedureMethodExecutor>()` comparisons and type lookups work
  /// without mirrors.
  /// {@endtemplate}
  static final Class<ProcedureMethodExecutor> CLASS = Class<ProcedureMethodExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_query_procedure_method_executor_supports_procedures}
  /// Returns `true` when the backing engine can execute stored procedures.
  ///
  /// ### Returns
  /// The capability flag; `false` means [executeProcedure] will throw.
  /// {@endtemplate}
  bool supportsProcedures();

  /// {@template jetleaf_query_procedure_method_executor_execute_procedure}
  /// Executes [procedureName] with positional and/or named parameters.
  ///
  /// ### Parameters
  /// - [procedureName]: the procedure to call.
  /// - [parameters]: positional arguments, in procedure order.
  /// - [namedParameters]: named arguments, keyed without a prefix.
  ///
  /// ### Returns
  /// The procedure's first result: a scalar, a row map, or a list of row maps.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when [supportsProcedures] is `false`.
  /// {@endtemplate}
  Future<Object?> executeProcedure(
    String procedureName, {
    List<Object?> parameters = const [],
    Map<String, Object?> namedParameters = const {},
  });
}

/// {@template jetleaf_procedure_invoker}
/// Callback that performs the actual stored-procedure call.
///
/// It exists so [DefaultProcedureMethodExecutor] can be wired to any driver or test
/// double without depending on a concrete `DatabaseClient`.
///
/// ### Parameters
/// - [procedureName]: the procedure to call.
/// - [parameters]: positional arguments.
/// - [namedParameters]: named arguments.
///
/// ### Returns
/// The procedure's first result.
/// {@endtemplate}
typedef ProcedureInvoker = Future<Object?> Function(
  String procedureName, {
  List<Object?> parameters,
  Map<String, Object?> namedParameters,
});

/// {@template jetleaf_default_procedure_executor}
/// Default [ProcedureMethodExecutor] that delegates to a [ProcedureInvoker].
///
/// It lets a client expose procedure support by supplying one callback, or
/// declare that it has none by setting [supportsProcedures] to `false`.
///
/// ### Example
/// ```dart
/// final executor = DefaultProcedureMethodExecutor(
///   (name, {parameters = const [], namedParameters = const {}}) async {
///     // call the driver here
///     return 42;
///   },
/// );
/// ```
///
/// ### See Also
/// - [ProcedureMethodExecutor]
/// - [ProcedureInvoker]
/// {@endtemplate}
final class DefaultProcedureMethodExecutor implements ProcedureMethodExecutor {
  /// {@template jetleaf_query_default_procedure_method_executor_class}
  /// Reflective [Class] handle for [DefaultProcedureMethodExecutor].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<DefaultProcedureMethodExecutor>()` comparisons and type lookups
  /// work without mirrors.
  /// {@endtemplate}
  static final Class<DefaultProcedureMethodExecutor> CLASS = Class<DefaultProcedureMethodExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_query_default_procedure_method_executor_invoker_field}
  /// The callback that performs the call.
  ///
  /// It is invoked by [executeProcedure] once the capability flag has been
  /// checked, so a driver adapter only has to provide the actual call.
  /// {@endtemplate}
  final ProcedureInvoker _invoker;

  /// {@template jetleaf_query_default_procedure_method_executor_supports_field}
  /// Whether the backing engine supports procedures.
  ///
  /// When `false`, [supportsProcedures] reports it and [executeProcedure]
  /// throws instead of calling [_invoker].
  /// {@endtemplate}
  final bool _supportsProcedures;

  /// {@template jetleaf_query_default_procedure_method_executor_constructor}
  /// Creates an executor around [invoker].
  ///
  /// {@macro jetleaf_default_procedure_executor}
  ///
  /// ### Parameters
  /// - [invoker]: the callback that performs the call.
  /// - [supportsProcedures]: whether the engine can run procedures; defaults
  ///   to `true`. When `false`, [executeProcedure] throws.
  /// {@endtemplate}
  DefaultProcedureMethodExecutor(
    ProcedureInvoker invoker, {
    bool supportsProcedures = true,
  })  : _invoker = invoker,
        _supportsProcedures = supportsProcedures;

  @override
  bool supportsProcedures() => _supportsProcedures;

  @override
  Future<Object?> executeProcedure(
    String procedureName, {
    List<Object?> parameters = const [],
    Map<String, Object?> namedParameters = const {},
  }) {
    if (!_supportsProcedures) {
      throw UnsupportedOperationException(
        'Stored procedures are not supported by this database client '
        '(requested "$procedureName")',
      );
    }
    return _invoker(
      procedureName,
      parameters: parameters,
      namedParameters: namedParameters,
    );
  }
}
