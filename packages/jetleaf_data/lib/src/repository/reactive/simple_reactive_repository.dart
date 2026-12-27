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

import '../../../repository.dart';
import 'default_reactive_repository_executor.dart';
import 'reactive_paging_and_sorting_repository.dart';
import 'reactive_repository_executor.dart';

/// {@template jetleaf_simple_reactive_repository}
/// A ready-to-use [ReactivePagingAndSortingRepository] backed by a
/// [ReactiveRepositoryExecutor].
///
/// The reactive contracts already provide default implementations of every
/// operation; this class supplies the executor those defaults dispatch to. It
/// is the reactive counterpart of [SimpleJetleafRepository] in the sense that
/// you can instantiate it directly instead of declaring an abstract
/// `@Repository` interface.
///
/// ### Usage Example
/// ```dart
/// final repo = SimpleReactiveRepository<TestUser, int>(
///   DefaultReactiveRepositoryExecutor(executor, batchSize: 100),
/// );
///
/// final user = await repo.findById(1);
/// final all = await repo.findAll().toList();
/// ```
///
/// ### Type parameters
/// | Parameter | Meaning |
/// | --- | --- |
/// | `T` | The entity type the repository manages. |
/// | `ID` | The type of the entity's identifier. |
///
/// ### See Also
/// - [ReactivePagingAndSortingRepository], the contract it implements.
/// - [DefaultReactiveRepositoryExecutor], the usual executor.
/// {@endtemplate}
class SimpleReactiveRepository<T, ID> extends ReactivePagingAndSortingRepository<T, ID> {
  /// {@template jetleaf_simple_reactive_repository_class}
  /// Reflective [Class] handle for [SimpleReactiveRepository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<SimpleReactiveRepository> CLASS = Class<SimpleReactiveRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_simple_reactive_repository_executor}
  /// The reactive executor every operation dispatches to.
  ///
  /// It is returned by [getReactiveExecutor] and its delegate is attached to
  /// the inherited [Repository.executor] field, so classic query entry points
  /// and reactive streams share one execution path.
  /// {@endtemplate}
  final ReactiveRepositoryExecutor _executor;

  /// {@template jetleaf_simple_reactive_repository_constructor}
  /// Creates a repository over [executor].
  ///
  /// The executor's delegate, when it has one, is attached through
  /// [setExecutor] so the inherited query methods also work.
  ///
  /// ### Parameters
  /// - [executor]: the reactive executor to dispatch to.
  ///
  /// {@macro jetleaf_simple_reactive_repository}
  /// {@endtemplate}
  SimpleReactiveRepository(this._executor) {
    final delegate = _executor.getDelegate();
    if (delegate != null) {
      setExecutor(delegate);
    }
  }

  /// {@template jetleaf_simple_reactive_repository_from_executor}
  /// Creates a repository that adapts an ordinary [RepositoryExecutor].
  ///
  /// It wraps [executor] in a [DefaultReactiveRepositoryExecutor] with the
  /// given [batchSize] and attaches [executor] to this repository.
  ///
  /// ### Parameters
  /// - [executor]: the executor that performs the actual reads and writes.
  /// - [batchSize]: entities per streamed page; must be greater than zero.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [batchSize] is not positive.
  /// {@endtemplate}
  SimpleReactiveRepository.fromExecutor(
    RepositoryExecutor executor, {
    int batchSize = RepositoryExecutor.DEFAULT_STREAM_BATCH_SIZE,
  }) : _executor = DefaultReactiveRepositoryExecutor(executor, batchSize: batchSize) {
    setExecutor(executor);
  }

  @override
  ReactiveRepositoryExecutor? getReactiveExecutor() => _executor;
}
