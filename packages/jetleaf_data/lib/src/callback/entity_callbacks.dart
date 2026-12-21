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

/// {@template jetleaf_entity_callback}
/// Common contract for **entity lifecycle callbacks**.
///
/// A callback participates in one phase of an entity's life (save, convert or
/// load). The generic parameter [T] is the entity type the callback is
/// interested in. Because Dart reifies generic type arguments, [supports] can
/// decide matching with a plain `entity is T` check: a callback declared for
/// `Object` therefore applies to every entity, while one declared for `User`
/// only applies to users and their subtypes.
///
/// ### Contract and invariants
/// - [supports] must not mutate the entity.
/// - [getOrder] follows [Ordered] semantics: lower values run first.
/// - Implementations are usually stateless and shared.
///
/// ### See Also
/// - [BeforeSaveCallback]
/// - [AfterSaveCallback]
/// - [BeforeConvertCallback]
/// - [AfterConvertCallback]
/// - [AfterLoadCallback]
/// - [EntityCallbacks]
/// {@endtemplate}
@Generic(EntityCallback)
abstract interface class EntityCallback<T> implements Ordered {
  /// Reflective [Class] handle for [EntityCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<EntityCallback> CLASS = Class<EntityCallback>(
    null,
    PackageNames.DATA,
  );

  /// Reports whether this callback applies to [entity].
  ///
  /// The default implementations use `entity is T`, which makes a callback
  /// for `Object` match everything and a callback for a concrete type match
  /// only that type and its subtypes.
  ///
  /// ### Parameters
  /// - [entity]: the value flowing through the callback chain; may be `null`.
  ///
  /// ### Returns
  /// `true` when the callback should be invoked for [entity].
  bool supports(Object? entity);

  /// Returns the execution order, lower values first.
  ///
  /// ### Returns
  /// The sort key. Dispatchers order callbacks ascending and break ties by
  /// registration order.
  @override
  int getOrder();
}

/// {@template jetleaf_abstract_entity_callback}
/// Skeletal [EntityCallback] with sensible defaults.
///
/// It implements [supports] with the reified `entity is T` check and
/// [getOrder] with `0`, so a concrete callback only overrides the phase method
/// it cares about. Subclasses may still override either member, for example to
/// implement [Ordered].
///
/// ### See Also
/// - [EntityCallback]
/// {@endtemplate}
abstract class AbstractEntityCallback<T> with EqualsAndHashCode implements EntityCallback<T> {
  /// {@macro jetleaf_abstract_entity_callback}
  const AbstractEntityCallback();

  @override
  bool supports(Object? entity) => entity is T;

  @override
  int getOrder() => 0;

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}

/// {@template jetleaf_before_save_callback}
/// Callback invoked **before an entity is saved**.
///
/// It receives the entity and the aggregate change that triggered the save,
/// and returns the entity to persist. Returning a different instance lets the
/// callback enrich, normalize or replace the entity; the returned value is fed
/// to the next matching callback.
///
/// ### Usage Example
/// ```dart
/// final class StampUpdatedAt extends AbstractEntityCallback<User>
///     implements BeforeSaveCallback<User> {
///   @override
///   User onBeforeSave(User entity, Object aggregateChange) =>
///       entity.copyWith(updatedAt: DateTime.now());
/// }
/// ```
///
/// ### See Also
/// - [AfterSaveCallback]
/// - [EntityCallbacks]
/// {@endtemplate}
@Generic(BeforeSaveCallback)
abstract interface class BeforeSaveCallback<T> implements EntityCallback<T> {
  /// Reflective [Class] handle for [BeforeSaveCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<BeforeSaveCallback> CLASS = Class<BeforeSaveCallback>(
    null,
    PackageNames.DATA,
  );

  /// Transforms [entity] before it is saved.
  ///
  /// ### Parameters
  /// - [entity]: the entity about to be persisted.
  /// - [aggregateChange]: the change descriptor that triggered the save.
  ///
  /// ### Returns
  /// The entity to persist. It may be [entity] itself or a changed copy.
  T onBeforeSave(T entity, Object aggregateChange);
}

/// {@template jetleaf_after_save_callback}
/// Callback invoked **after an entity has been saved**.
///
/// It runs once persistence succeeded and may return a changed entity, for
/// example one carrying generated values that were not available before the
/// write.
///
/// ### See Also
/// - [BeforeSaveCallback]
/// - [EntityCallbacks]
/// {@endtemplate}
@Generic(AfterSaveCallback)
abstract interface class AfterSaveCallback<T> implements EntityCallback<T> {
  /// Reflective [Class] handle for [AfterSaveCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<AfterSaveCallback> CLASS = Class<AfterSaveCallback>(
    null,
    PackageNames.DATA,
  );

  /// Transforms [entity] after it has been saved.
  ///
  /// ### Parameters
  /// - [entity]: the persisted entity.
  /// - [aggregateChange]: the change descriptor that triggered the save.
  ///
  /// ### Returns
  /// The entity exposed to the caller; usually [entity] itself.
  T onAfterSave(T entity, Object aggregateChange);
}

/// {@template jetleaf_before_convert_callback}
/// Callback invoked **before a domain aggregate is converted** into its
/// persistent representation.
///
/// Use it to prepare the aggregate for mapping, for example by normalizing
/// values or expanding embedded objects.
///
/// ### See Also
/// - [AfterConvertCallback]
/// - [EntityCallbacks]
/// {@endtemplate}
@Generic(BeforeConvertCallback)
abstract interface class BeforeConvertCallback<T> implements EntityCallback<T> {
  /// Reflective [Class] handle for [BeforeConvertCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<BeforeConvertCallback> CLASS = Class<BeforeConvertCallback>(null, PackageNames.DATA);

  /// Prepares [aggregate] for conversion to a persistent representation.
  ///
  /// ### Parameters
  /// - [aggregate]: the domain object about to be converted.
  ///
  /// ### Returns
  /// The aggregate to convert; it may be [aggregate] or a changed copy.
  T onBeforeConvert(T aggregate);
}

/// {@template jetleaf_after_convert_callback}
/// Callback invoked **after a persistent representation has been converted**
/// back into a domain entity.
///
/// Use it to finish hydrating the domain object, for example by reconnecting
/// value objects or deriving transient fields.
///
/// ### See Also
/// - [BeforeConvertCallback]
/// - [AfterLoadCallback]
/// - [EntityCallbacks]
/// {@endtemplate}
@Generic(AfterConvertCallback)
abstract interface class AfterConvertCallback<T> implements EntityCallback<T> {
  /// Reflective [Class] handle for [AfterConvertCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<AfterConvertCallback> CLASS = Class<AfterConvertCallback>(
    null,
    PackageNames.DATA,
  );

  /// Finishes converting a persistent representation into [entity].
  ///
  /// ### Parameters
  /// - [entity]: the domain entity produced by the mapper.
  ///
  /// ### Returns
  /// The entity to expose to the caller; it may be [entity] or a changed copy.
  T onAfterConvert(T entity);
}

/// {@template jetleaf_after_load_callback}
/// Callback invoked **after an entity has been loaded** from the data store.
///
/// It runs once the entity is fully materialized, so it can populate derived
/// state that is not stored in the database.
///
/// ### See Also
/// - [AfterConvertCallback]
/// - [EntityCallbacks]
/// {@endtemplate}
@Generic(AfterLoadCallback)
abstract interface class AfterLoadCallback<T> implements EntityCallback<T> {
  /// Reflective [Class] handle for [AfterLoadCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<AfterLoadCallback> CLASS = Class<AfterLoadCallback>(
    null,
    PackageNames.DATA,
  );

  /// Post-processes [entity] after it has been loaded.
  ///
  /// ### Parameters
  /// - [entity]: the loaded entity.
  ///
  /// ### Returns
  /// The entity to expose to the caller; it may be [entity] or a changed copy.
  T onAfterLoad(T entity);
}

/// {@template jetleaf_entity_callbacks}
/// Ordered registry and dispatcher for [EntityCallback]s.
///
/// Callbacks are registered as plain objects and dispatched per phase. During
/// dispatch, only callbacks that [EntityCallback.supports] the current entity
/// run, and they run in ascending [EntityCallback.getOrder] order with
/// registration order breaking ties. Each callback receives the result of the
/// previous one, so a chain can enrich or replace the entity.
///
/// ### Usage Example
/// ```dart
/// final callbacks = DefaultEntityCallbacks()
///   ..add(StampUpdatedAt())
///   ..add(NotifyAudit());
///
/// final saved = callbacks.invokeBeforeSave(user, change);
/// ```
///
/// ### Contract and invariants
/// - A callback for `Object` applies to every entity.
/// - Registration rejects objects that are not [EntityCallback]s.
/// - Phase methods return the input unchanged when no callback matches.
///
/// ### See Also
/// - [DefaultEntityCallbacks]
/// {@endtemplate}
abstract interface class EntityCallbacks {
  /// Reflective [Class] handle for [EntityCallbacks].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<EntityCallbacks> CLASS = Class<EntityCallbacks>(
    null,
    PackageNames.DATA,
  );

  /// Registers one callback.
  ///
  /// ### Parameters
  /// - [callback]: an [EntityCallback]; usually a concrete phase callback.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [callback] is not an [EntityCallback].
  void add(Object callback);

  /// Registers every callback in [callbacks].
  ///
  /// ### Parameters
  /// - [callbacks]: the callbacks to add, in order.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when any element is not an [EntityCallback].
  void addAll(Iterable<Object> callbacks);

  /// Returns the registered callbacks assignable to [T].
  ///
  /// The result preserves registration order and is not sorted by
  /// [EntityCallback.getOrder]; use it for inspection, not dispatch.
  ///
  /// ### Returns
  /// A new list containing each matching callback.
  Iterable<T> callbacksOf<T>();

  /// Runs the [BeforeSaveCallback] chain.
  ///
  /// ### Parameters
  /// - [entity]: the entity about to be saved.
  /// - [aggregateChange]: the change descriptor that triggered the save.
  ///
  /// ### Returns
  /// The entity produced by the last matching callback, or [entity].
  T invokeBeforeSave<T>(T entity, Object aggregateChange);

  /// Runs the [AfterSaveCallback] chain.
  ///
  /// ### Parameters
  /// - [entity]: the persisted entity.
  /// - [aggregateChange]: the change descriptor that triggered the save.
  ///
  /// ### Returns
  /// The entity produced by the last matching callback, or [entity].
  T invokeAfterSave<T>(T entity, Object aggregateChange);

  /// Runs the [BeforeConvertCallback] chain.
  ///
  /// ### Parameters
  /// - [aggregate]: the domain aggregate about to be converted.
  ///
  /// ### Returns
  /// The aggregate produced by the last matching callback, or [aggregate].
  T invokeBeforeConvert<T>(T aggregate);

  /// Runs the [AfterConvertCallback] chain.
  ///
  /// ### Parameters
  /// - [entity]: the entity produced by the mapper.
  ///
  /// ### Returns
  /// The entity produced by the last matching callback, or [entity].
  T invokeAfterConvert<T>(T entity);

  /// Runs the [AfterLoadCallback] chain.
  ///
  /// ### Parameters
  /// - [entity]: the entity loaded from the data store.
  ///
  /// ### Returns
  /// The entity produced by the last matching callback, or [entity].
  T invokeAfterLoad<T>(T entity);
}

/// {@template jetleaf_abstract_entity_callbacks}
/// Skeletal [EntityCallbacks] that owns the callback registry.
///
/// It implements registration, lookup and ordering, and leaves the per-phase
/// invocation methods to a subclass such as [DefaultEntityCallbacks]. Equality
/// is based on the registered callbacks, in order.
///
/// ### See Also
/// - [EntityCallbacks]
/// - [DefaultEntityCallbacks]
/// {@endtemplate}
abstract class AbstractEntityCallbacks with EqualsAndHashCode implements EntityCallbacks {
  /// The registered callbacks, in registration order.
  final List<Object> _callbacks;

  /// {@macro jetleaf_abstract_entity_callbacks}
  ///
  /// ### Parameters
  /// - [callbacks]: optional initial callbacks, kept in iteration order.
  AbstractEntityCallbacks([Iterable<Object> callbacks = const []])
    : _callbacks = List.of(callbacks);

  @override
  void add(Object callback) {
    if (callback is! EntityCallback) {
      throw IllegalArgumentException('Expected an EntityCallback but got ${callback.runtimeType}');
    }
    _callbacks.add(callback);
  }

  @override
  void addAll(Iterable<Object> callbacks) {
    for (final callback in callbacks) {
      add(callback);
    }
  }

  @override
  Iterable<T> callbacksOf<T>() => _callbacks.whereType<T>();

  /// Returns the callbacks assignable to [T], sorted for dispatch.
  ///
  /// Callbacks implementing [Ordered] are sorted by [Ordered.getOrder];
  /// others use `0`. Equal orders keep registration order.
  ///
  /// ### Returns
  /// A new ordered list.
  List<T> getOrderedCallbacksOf<T>() {
    final entries = <_CallbackEntry<T>>[];
    for (var index = 0; index < _callbacks.length; index++) {
      final callback = _callbacks[index];
      if (callback is T) {
        entries.add(_CallbackEntry<T>(callback as T, index));
      }
    }

    entries.sort((a, b) {
      final byOrder = OrderComparator.INSTANCE.compare(a.callback as Object, b.callback as Object);
      return byOrder != 0 ? byOrder : a.index.compareTo(b.index);
    });

    return [for (final entry in entries) entry.callback];
  }

  @override
  List<Object?> equalizedProperties() => [List.unmodifiable(_callbacks)];
}

/// A callback plus its registration index, used for stable ordering.
final class _CallbackEntry<T> {
  final T callback;
  final int index;

  const _CallbackEntry(this.callback, this.index);
}
