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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../../paging/page.dart';
import '../../paging/pageable.dart';
import '../../paging/sort.dart';
import '../../../repository.dart';
import 'reactive_repository_executor.dart';

/// {@template jetleaf_default_reactive_repository_executor}
/// The default [ReactiveRepositoryExecutor], adapting a [RepositoryExecutor].
///
/// It adds no storage engine of its own. Single-result operations are
/// forwarded to the wrapped executor as [Future]s, and multi-result
/// operations are streamed lazily through the executor's streaming readers
/// ([RepositoryExecutor.streamAll], [RepositoryExecutor.streamAllById] and
/// [RepositoryExecutor.streamAllSorted]). Those readers are cursor-backed when
/// the client supports cursors and otherwise fall back to paged reads through
/// [RepositoryExecutor.findPage], so a reactive query never blocks to
/// materialize the whole result set and a cancelled subscription stops
/// reading.
///
/// ### Composition
/// - [getDelegate] exposes the wrapped [RepositoryExecutor], so a repository
///   can attach it and share one execution path.
/// - [getBatchSize] controls how many entities one streamed page holds.
///
/// ### Usage Example
/// ```dart
/// final executor = DefaultReactiveRepositoryExecutor(
///   DefaultRepositoryExecutor(factory),
///   batchSize: 100,
/// );
/// final repo = SimpleReactiveRepository<TestUser, int>(executor);
///
/// await for (final user in repo.findAll()) {
///   print(user.email);
/// }
/// ```
///
/// ### See Also
/// - [ReactiveRepositoryExecutor], the contract.
/// - [ReactiveCrudRepository], which consumes it.
/// {@endtemplate}
class DefaultReactiveRepositoryExecutor extends ReactiveRepositoryExecutor with EqualsAndHashCode {
  /// {@template jetleaf_default_reactive_repository_executor_class}
  /// Reflective class descriptor for [DefaultReactiveRepositoryExecutor].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DefaultReactiveRepositoryExecutor> CLASS = Class<DefaultReactiveRepositoryExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_default_reactive_repository_executor_delegate}
  /// The ordinary executor every operation is forwarded to.
  ///
  /// It supplies the client, dialect, transaction handling and entity mapping
  /// behind the reactive facade. It is also part of this executor's equality.
  /// {@endtemplate}
  final RepositoryExecutor _delegate;

  /// {@template jetleaf_default_reactive_repository_executor_batch_size}
  /// The number of entities read per page when a stream is consumed.
  ///
  /// It bounds the memory of one read. A larger value means fewer round trips;
  /// a smaller one means less loaded per page and earlier cancellation.
  /// {@endtemplate}
  final int _batchSize;

  /// {@template jetleaf_default_reactive_repository_executor_constructor}
  /// Creates a reactive adapter over [delegate].
  ///
  /// ### Parameters
  /// - [delegate]: the executor that performs the actual reads and writes.
  /// - [batchSize]: entities per streamed page; defaults to
  ///   [RepositoryExecutor.DEFAULT_STREAM_BATCH_SIZE] and must be greater
  ///   than zero.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [batchSize] is not positive.
  ///
  /// {@macro jetleaf_default_reactive_repository_executor}
  /// {@endtemplate}
  DefaultReactiveRepositoryExecutor(
    this._delegate, {
    int batchSize = RepositoryExecutor.DEFAULT_STREAM_BATCH_SIZE,
  }) : _batchSize = batchSize {
    if (batchSize <= 0) {
      throw IllegalArgumentException('batchSize must be greater than zero, got $batchSize');
    }
  }

  /// {@template jetleaf_default_reactive_repository_executor_get_batch_size}
  /// Returns the number of entities one streamed page holds.
  ///
  /// Use it when you build a matching [Pageable] yourself or want to log the
  /// read granularity.
  /// {@endtemplate}
  int getBatchSize() => _batchSize;

  @override
  RepositoryExecutor getDelegate() => _delegate;

  @override
  Future<T?> findById<T, ID>(ID id, Repository<T, ID> repository) => _delegate.findById(id, repository);

  @override
  Future<bool> existsById<T, ID>(ID id, Repository<T, ID> repository) => _delegate.existsById(id, repository);

  @override
  Future<int> getCount<T, ID>(Repository<T, ID> repository) => _delegate.getCount(repository);

  @override
  Stream<T> findAll<T, ID>(Repository<T, ID> repository) => _delegate.streamAll(repository, batchSize: _batchSize);

  @override
  Stream<T> findAllById<T, ID>(Iterable<ID> ids, Repository<T, ID> repository) =>
      _delegate.streamAllById(ids, repository, batchSize: _batchSize);

  @override
  Stream<T> findAllSorted<T, ID>(Sort sort, Repository<T, ID> repository) =>
      _delegate.streamAllSorted(sort, repository, batchSize: _batchSize);

  @override
  Future<S> save<T, ID, S extends T>(S entity, Repository<T, ID> repository) => _delegate.save(entity, repository);

  @override
  Stream<S> saveAll<T, ID, S extends T>(Iterable<S> entities, Repository<T, ID> repository) async* {
    for (final entity in entities) {
      yield await _delegate.save<T, ID, S>(entity, repository);
    }
  }

  @override
  Future<void> deleteById<T, ID>(ID id, Repository<T, ID> repository) => _delegate.deleteById(id, repository);

  @override
  Future<void> deleteEntity<T, ID>(T entity, Repository<T, ID> repository) => _delegate.deleteEntity(entity, repository);

  @override
  Future<void> deleteAllById<T, ID>(Iterable<ID> ids, Repository<T, ID> repository) =>
      _delegate.deleteAllById(ids, repository);

  @override
  Future<void> deleteAllEntities<T, ID>(Iterable<T> entities, Repository<T, ID> repository) =>
      _delegate.deleteAllEntities(entities, repository);

  @override
  Future<void> deleteAll<T, ID>(Repository<T, ID> repository) => _delegate.deleteAll(repository);

  @override
  Future<Page<T>> findPage<T, ID>(Pageable pageable, Repository<T, ID> repository) =>
      _delegate.findPage(pageable, repository);

  @override
  List<Object?> equalizedProperties() => [_delegate, _batchSize];
}
