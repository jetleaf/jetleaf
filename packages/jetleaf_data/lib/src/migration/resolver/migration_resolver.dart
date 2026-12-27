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

import '../core/migration.dart';
import '../core/migration_models.dart';
import '../configuration/migration_properties.dart';

/// {@template jetleaf_data_migration_resolver_migration_resolver}
/// Orders, filters and reconciles the available migrations for a run.
///
/// Resolution is the step between discovery and execution: the engine has a
/// list of [Migration] definitions and the rows already in the history, and
/// needs the ordered subset that should run (or be reported) for this run.
/// `DefaultMigrationResolver` applies baseline suppression, target and
/// cherry-pick filtering and deterministic ordering; replace the pod to
/// customize resolution.
///
/// ### Contract and invariants
/// - Implementations are pure: they read their arguments and return a new
///   ordered list without touching the database.
/// - The result contains migrations from `available` only; history rows are
///   inputs, not output entries.
/// - Versioned migrations come before repeatable ones, each group ordered
///   deterministically.
///
/// ### See Also
/// - [Migration] for the definitions being resolved.
/// - [AppliedMigration] for the history rows.
/// - [MigrationProperties] for the run configuration.
/// {@endtemplate}
abstract interface class MigrationResolver {
  /// {@template jetleaf_data_migration_resolver_migration_resolver_class_handle}
  /// Reflective [Class] handle for [MigrationResolver].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the
  /// represented type and its owning package without `dart:mirrors`. The handle
  /// is registered in the materialized runtime registry, so `Class<T>()`
  /// equality and pod lookups can find this interface by type. The migration
  /// initializer uses it to select the configured resolver.
  ///
  /// It is a `static final`, initialized once when the library loads, and is
  /// tagged with [PackageNames.DATA] because the interface ships in
  /// `jetleaf_data`.
  ///
  /// ### See Also
  /// - [Class]
  /// {@endtemplate}
  static final Class<MigrationResolver> CLASS = Class<MigrationResolver>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_resolver_migration_resolver_resolve}
  /// Resolves [available] against [applied] using [properties].
  ///
  /// It is called once per run, after the history is loaded and before
  /// anything executes. The returned order is the execution order; the engine
  /// pairs each entry with its history row afterwards to compute
  /// [MigrationState].
  ///
  /// ### Parameters
  /// - [available]: every migration discovered from the sources, in discovery
  ///   order.
  /// - [applied]: the history rows already recorded in the store; used, for
  ///   example, to find a baseline.
  /// - [properties]: the run configuration (target, cherry-pick, baseline
  ///   flags) the resolver filters with.
  ///
  /// ### Returns
  /// The filtered migrations in execution order: versioned migrations first,
  /// ascending by version, then repeatable migrations by id. Empty when
  /// everything is filtered out.
  ///
  /// ### Contract and invariants
  /// - The inputs are not mutated.
  /// - Every element of the result comes from [available].
  /// - The call performs no I/O and changes no history.
  ///
  /// ### Throws
  /// Implementations may reject invalid configuration, for example a
  /// malformed [MigrationProperties.target], with a `MigrationException`.
  ///
  /// ### See Also
  /// - [MigrationInfo] for the state pairing produced alongside resolution.
  /// {@endtemplate}
  List<Migration> resolve(
    List<Migration> available, {
    required List<AppliedMigration> applied,
    required MigrationProperties properties,
  });
}