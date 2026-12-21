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

/// 💾 **JetLeaf Persistence Context Library**
///
/// Exposes the first-level cache and unit-of-work contracts used to track
/// entities across repository calls:
/// - [PersistenceContext] & [ConfigurablePersistenceContext] — read and
///   mutate the identity map, entity states and pending work.
/// - [AbstractPersistenceContext] & [DefaultPersistenceContext] — the shared
///   algorithm and its default implementation.
/// - [EntityState] & [EntitySnapshot] — lifecycle states and dirty checking.
/// - [PersistenceContextHolder] & [UnitOfWork] — zone binding and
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
library;

export './src/persistence/context/abstract_persistence_context.dart';
export './src/persistence/context/default_persistence_context.dart';
export './src/persistence/context/persistence_context.dart';
export './src/persistence/collection_change.dart';
export './src/persistence/entity_state.dart';
export './src/persistence/lazy/lazy.dart';
export './src/persistence/persistence_context_holder.dart';
export './src/persistence/snapshot/entity_snapshot.dart';
export './src/persistence/unit_of_work.dart';
