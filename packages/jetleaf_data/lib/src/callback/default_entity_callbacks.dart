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

import './entity_callbacks.dart';

/// {@template jetleaf_default_entity_callbacks}
/// Default [EntityCallbacks] dispatcher.
///
/// It keeps callbacks in registration order, filters them per entity through
/// [EntityCallback.supports] and runs each phase in ascending
/// [EntityCallback.getOrder]. Every callback receives the previous callback's
/// result, so enrichments compose. A callback declared for `Object` matches
/// every entity.
///
/// ### Usage Example
/// ```dart
/// final callbacks = DefaultEntityCallbacks();
/// callbacks.add(StampUpdatedAt());
/// callbacks.add(AuditSavedEntities());
///
/// final saved = callbacks.invokeAfterSave(user, change);
/// ```
///
/// ### Contract and invariants
/// - Registration order breaks ties between equal orders.
/// - A phase with no matching callback returns the input unchanged.
/// - A callback must return a value assignable to the entity type.
///
/// ### See Also
/// - [AbstractEntityCallbacks]
/// - [EntityCallbacks]
/// {@endtemplate}
final class DefaultEntityCallbacks extends AbstractEntityCallbacks {
  /// {@template jetleaf_default_entity_callbacks_class}
  /// Reflective [Class] handle for [DefaultEntityCallbacks].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DefaultEntityCallbacks> CLASS = Class<DefaultEntityCallbacks>(null, PackageNames.DATA);

  /// {@macro jetleaf_default_entity_callbacks}
  ///
  /// ### Parameters
  /// - [callbacks]: optional initial callbacks, kept in iteration order.
  DefaultEntityCallbacks([super.callbacks]);

  @override
  T invokeBeforeSave<T>(T entity, Object aggregateChange) {
    var result = entity;
    for (final callback in getOrderedCallbacksOf<BeforeSaveCallback>()) {
      if (callback.supports(result)) {
        result = callback.onBeforeSave(result, aggregateChange) as T;
      }
    }
    return result;
  }

  @override
  T invokeAfterSave<T>(T entity, Object aggregateChange) {
    var result = entity;
    for (final callback in getOrderedCallbacksOf<AfterSaveCallback>()) {
      if (callback.supports(result)) {
        result = callback.onAfterSave(result, aggregateChange) as T;
      }
    }
    return result;
  }

  @override
  T invokeBeforeConvert<T>(T aggregate) {
    var result = aggregate;
    for (final callback in getOrderedCallbacksOf<BeforeConvertCallback>()) {
      if (callback.supports(result)) {
        result = callback.onBeforeConvert(result) as T;
      }
    }
    return result;
  }

  @override
  T invokeAfterConvert<T>(T entity) {
    var result = entity;
    for (final callback in getOrderedCallbacksOf<AfterConvertCallback>()) {
      if (callback.supports(result)) {
        result = callback.onAfterConvert(result) as T;
      }
    }
    return result;
  }

  @override
  T invokeAfterLoad<T>(T entity) {
    var result = entity;
    for (final callback in getOrderedCallbacksOf<AfterLoadCallback>()) {
      if (callback.supports(result)) {
        result = callback.onAfterLoad(result) as T;
      }
    }
    return result;
  }
}