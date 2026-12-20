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

import '../../annotation/transactional.dart';
import './transaction_definition.dart';

/// {@template jetleaf_default_transaction_definition}
/// Immutable value-object implementation of [TransactionDefinition].
///
/// It bundles the attributes read from a `Transactional` annotation - or the
/// framework defaults when none was given - into one comparable object. The
/// `@Transactional` interceptor builds it per invocation, and
/// `AbstractPlatformTransactionManager` falls back to a default instance when
/// [PlatformTransactionManager.getTransaction] receives `null`. [TransactionTemplate]
/// uses the same default when no definition is supplied.
///
/// Defaults: [Propagation.required], [Isolation.defaultIsolation], a 30 second
/// timeout, read-write execution, rollback on [Exception] and [Error], no
/// rollback exclusions and no name.
///
/// Equality, `hashCode` and `toString` are value-based over every attribute
/// (see `EqualsAndHashCode`), so two definitions with the same attributes are
/// interchangeable.
///
/// ### Example
/// ```dart
/// const definition = DefaultTransactionDefinition(
///   propagation: Propagation.requiresNew,
///   timeoutSeconds: 5,
/// );
///
/// print(definition.getPropagation()); // Propagation.requiresNew
/// print(definition.getTimeoutSeconds()); // 5
/// ```
///
/// ### See Also
/// - [TransactionDefinition]
/// - [Propagation]
/// - [Isolation]
/// {@endtemplate}
final class DefaultTransactionDefinition with EqualsAndHashCode implements TransactionDefinition {
  /// {@template jetleaf_default_transaction_definition_class}
  /// Reflective [Class] handle for [DefaultTransactionDefinition].
  ///
  /// The handle carries the concrete type and the [PackageNames.DATA] namespace
  /// without a loaded declaration. It is used where a type token is needed, such
  /// as container registration or type comparison, rather than an instance.
  ///
  /// ### Notes
  /// The declaration payload is `null`; resolve it through the `Class` API when
  /// a declaration is required.
  ///
  /// ### See Also
  /// - [TransactionDefinition.CLASS]
  /// {@endtemplate}
  static final Class<DefaultTransactionDefinition> CLASS = Class<DefaultTransactionDefinition>(null, PackageNames.DATA);

  /// {@template jetleaf_default_transaction_definition_propagation}
  /// The propagation rule stored for this definition.
  ///
  /// Set from the `propagation` constructor argument; read back through
  /// [getPropagation] by the transaction manager to decide whether to join,
  /// create, suspend or reject a transaction.
  /// {@endtemplate}
  final Propagation _propagation;

  /// {@template jetleaf_default_transaction_definition_isolation}
  /// The isolation level stored for this definition.
  ///
  /// Set from the `isolation` constructor argument; read back through
  /// [getIsolation] when a new physical transaction is configured.
  /// {@endtemplate}
  final Isolation _isolation;

  /// {@template jetleaf_default_transaction_definition_timeout_seconds}
  /// The timeout in seconds stored for this definition.
  ///
  /// Set from the `timeoutSeconds` constructor argument; read back through
  /// [getTimeoutSeconds]. A non-positive value disables the timeout check.
  /// {@endtemplate}
  final int _timeoutSeconds;

  /// {@template jetleaf_default_transaction_definition_read_only}
  /// Whether the transaction is read-only.
  ///
  /// Set from the `readOnly` constructor argument; read back through
  /// [isReadOnly] and forwarded to the resource and to synchronizations.
  /// {@endtemplate}
  final bool _readOnly;

  /// {@template jetleaf_default_transaction_definition_rollback_for}
  /// The throwable types that force a rollback.
  ///
  /// Set from the `rollbackFor` constructor argument; read back through
  /// [getRollbackFor] and consulted by the interceptor when an invocation fails.
  /// The list is stored by reference, not copied.
  /// {@endtemplate}
  final List<ClassType<dynamic>> _rollbackFor;

  /// {@template jetleaf_default_transaction_definition_no_rollback_for}
  /// The throwable types exempt from a rollback.
  ///
  /// Set from the `noRollbackFor` constructor argument; read back through
  /// [getNoRollbackFor] and takes precedence over [_rollbackFor]. The list is
  /// stored by reference, not copied.
  /// {@endtemplate}
  final List<ClassType<dynamic>> _noRollbackFor;

  /// {@template jetleaf_default_transaction_definition_name}
  /// Optional descriptive name of the transaction.
  ///
  /// Set from the `name` constructor argument; read back through [getName] and
  /// used only in log messages and exception text. `null` when unnamed.
  /// {@endtemplate}
  final String? _name;

  /// {@template jetleaf_default_transaction_definition_constructor}
  /// Creates a transaction definition from explicit attributes.
  ///
  /// Every argument is optional; omitted arguments take the framework
  /// defaults. Arguments are stored as-is - no validation or normalization is
  /// performed - so a negative timeout or an unexpected isolation value is
  /// accepted here and only matters when the manager consumes it.
  ///
  /// ### Parameters
  /// - `propagation`: how to relate to an existing transaction. Defaults to
  ///   [Propagation.required].
  /// - `isolation`: the requested isolation level. Defaults to
  ///   [Isolation.defaultIsolation], meaning the driver default.
  /// - `timeoutSeconds`: the timeout in seconds; `0` or less disables it.
  ///   Defaults to `30`.
  /// - `readOnly`: whether the transaction is read-only. Defaults to `false`.
  /// - `rollbackFor`: throwable types that force a rollback. Defaults to
  ///   [Exception] and [Error].
  /// - `noRollbackFor`: throwable types exempt from a rollback. Defaults to an
  ///   empty list.
  /// - `name`: an optional label for logs and error messages. Defaults to
  ///   `null`.
  ///
  /// ### Notes
  /// The two type lists are stored by reference. Pass a `const` or unmodifiable
  /// list if the definition must stay stable after construction.
  ///
  /// ### Example
  /// ```dart
  /// const definition = DefaultTransactionDefinition(
  ///   propagation: Propagation.mandatory,
  ///   isolation: Isolation.serializable,
  ///   timeoutSeconds: 10,
  ///   readOnly: true,
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [TransactionDefinition]
  /// - [Propagation]
  /// - [Isolation]
  /// {@endtemplate}
  const DefaultTransactionDefinition({
    Propagation propagation = Propagation.required,
    Isolation isolation = Isolation.defaultIsolation,
    int timeoutSeconds = 30,
    bool readOnly = false,
    List<ClassType<dynamic>> rollbackFor = const [
      ClassType<Exception>(),
      ClassType<Error>(),
    ],
    List<ClassType<dynamic>> noRollbackFor = const [],
    String? name,
  })  : _propagation = propagation,
        _isolation = isolation,
        _timeoutSeconds = timeoutSeconds,
        _readOnly = readOnly,
        _rollbackFor = rollbackFor,
        _noRollbackFor = noRollbackFor,
        _name = name;

  @override
  Propagation getPropagation() => _propagation;

  @override
  Isolation getIsolation() => _isolation;

  @override
  int getTimeoutSeconds() => _timeoutSeconds;

  @override
  bool isReadOnly() => _readOnly;

  @override
  List<ClassType<dynamic>> getRollbackFor() => _rollbackFor;

  @override
  List<ClassType<dynamic>> getNoRollbackFor() => _noRollbackFor;

  @override
  String? getName() => _name;

  @override
  List<Object?> equalizedProperties() => [
    _propagation,
    _isolation,
    _timeoutSeconds,
    _readOnly,
    _rollbackFor,
    _noRollbackFor,
    _name,
  ];
}
