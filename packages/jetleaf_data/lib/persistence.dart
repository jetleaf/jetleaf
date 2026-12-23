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

/// {@template jetleaf_data_persistence_library}
/// 💾 **Jetleaf Persistence Context Library**
///
/// The first-level cache and unit-of-work contracts used to track entities
/// across repository calls:
/// - [PersistenceContext] and [ConfigurablePersistenceContext] - read and
///   mutate the identity map, entity states and pending work.
/// - [AbstractPersistenceContext] and [DefaultPersistenceContext] - the shared
///   algorithm and its default implementation.
/// - [EntityState] and [EntitySnapshot] - lifecycle states and dirty checking.
/// - [CollectionChange] - a recorded change to an entity collection.
/// - [LazyLoader], [LazyReference] and their defaults - deferred relationship
///   loading.
/// - [PersistenceContextHolder] and [UnitOfWork] - zone binding and
///   transaction-aware execution.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/persistence.dart';
///
/// final unitOfWork = UnitOfWork();
/// await unitOfWork.runInTransaction(transactionManager, (context) async {
///   final user = await userRepository.findById(1);
///   user?.name = 'Ada';
/// }, userRepository.flush);
/// ```
/// {@endtemplate}
library;

export './src/persistence/context/abstract_persistence_context.dart' hide EntityEntry, PendingLink;
export './src/persistence/context/default_persistence_context.dart';
export './src/persistence/context/persistence_context.dart';
export './src/persistence/collection_change.dart';
export './src/persistence/entity_state.dart';
export './src/persistence/lazy/lazy_loader.dart' hide DefaultLazyLoader;
export './src/persistence/lazy/lazy_reference.dart' hide DefaultLazyReference;
export './src/persistence/persistence_context_holder.dart';
export './src/persistence/snapshot/entity_snapshot.dart';
export './src/persistence/unit_of_work.dart';