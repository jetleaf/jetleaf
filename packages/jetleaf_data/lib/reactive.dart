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

/// {@template jetleaf_data_reactive_library}
/// ⚡ **Jetleaf Reactive Repository Library**
///
/// Reactive repository contracts and their executor, built on Dart's native
/// asynchronous primitives: [Future] for a single result and [Stream] for many.
///
/// ### Exported groups
/// - **Contracts**: [ReactiveCrudRepository] and
///   [ReactivePagingAndSortingRepository].
/// - **Execution**: [ReactiveRepositoryExecutor] and
///   [DefaultReactiveRepositoryExecutor].
/// - **Implementation**: [SimpleReactiveRepository].
///
/// ### Streaming model
/// Multi-result operations return lazy streams backed by paged reads. Nothing
/// is materialized up front, each page is fetched only when the consumer is
/// ready for it, and cancelling the subscription stops further reads.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/reactive.dart';
///
/// final repo = SimpleReactiveRepository<TestUser, int>(
///   DefaultReactiveRepositoryExecutor(executor),
/// );
///
/// await for (final user in repo.findAll()) {
///   print(user.email);
/// }
/// ```
/// {@endtemplate}
library;

import 'dart:async';

export './src/repository/reactive/default_reactive_repository_executor.dart';
export './src/repository/reactive/reactive_crud_repository.dart';
export './src/repository/reactive/reactive_paging_and_sorting_repository.dart';
export './src/repository/reactive/reactive_repository_executor.dart';
export './src/repository/reactive/simple_reactive_repository.dart';
