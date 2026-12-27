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
  /// {@template jetleaf_entity_callback_class}
  /// Reflective [Class] handle for [EntityCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<EntityCallback> CLASS = Class<EntityCallback>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_entity_callback_supports}
  /// Reports whether this callback applies to [entity].
  ///
  /// The default implementations use `entity is T`, which makes a callback
  /// for `Object` match everything and a callback for a concrete type match
  /// only that type and its subtypes. The dispatcher checks it before every
  /// invocation, so an incompatible entity skips the callback entirely.
  ///
  /// ### Parameters
  /// - [entity]: the value flowing through the callback chain; may be `null`.
  ///
  /// ### Returns
  /// `true` when the callback should be invoked for [entity].
  ///
  /// ### Contract and invariants
  /// Implementations must not mutate [entity] and should stay cheap: the
  /// check runs once per callback and per entity in a phase.
  /// {@endtemplate}
  bool supports(Object? entity);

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
  /// {@template jetleaf_before_save_callback_class}
  /// Reflective [Class] handle for [BeforeSaveCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<BeforeSaveCallback> CLASS = Class<BeforeSaveCallback>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_before_save_callback_on_before_save}
  /// Transforms [entity] before it is saved.
  ///
  /// The dispatcher runs every matching callback in ascending
  /// [EntityCallback.getOrder], passing each result to the next one; the final
  /// value is what the repository persists. Use it to stamp audit fields,
  /// normalize input or reject invalid state by throwing.
  ///
  /// ### Parameters
  /// - [entity]: the entity about to be persisted.
  /// - [aggregateChange]: the change descriptor that triggered the save.
  ///
  /// ### Returns
  /// The entity to persist. It may be [entity] itself or a changed copy.
  ///
  /// ### Contract and invariants
  /// The returned value must be assignable to [T]; the dispatcher casts it back.
  /// {@endtemplate}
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
  /// {@template jetleaf_after_save_callback_class}
  /// Reflective [Class] handle for [AfterSaveCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<AfterSaveCallback> CLASS = Class<AfterSaveCallback>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_after_save_callback_on_after_save}
  /// Transforms [entity] after it has been saved.
  ///
  /// Matching callbacks chain in ascending [EntityCallback.getOrder], each
  /// receiving the previous result. Because the write already happened, use it
  /// for side effects and for filling values the store generated, such as ids
  /// or timestamps.
  ///
  /// ### Parameters
  /// - [entity]: the persisted entity.
  /// - [aggregateChange]: the change descriptor that triggered the save.
  ///
  /// ### Returns
  /// The entity exposed to the caller; usually [entity] itself.
  ///
  /// ### Contract and invariants
  /// The returned value must be assignable to [T]; the dispatcher casts it back.
  /// {@endtemplate}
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
  /// {@template jetleaf_before_convert_callback_class}
  /// Reflective [Class] handle for [BeforeConvertCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<BeforeConvertCallback> CLASS = Class<BeforeConvertCallback>(null, PackageNames.DATA);

  /// {@template jetleaf_before_convert_callback_on_before_convert}
  /// Prepares [aggregate] for conversion to a persistent representation.
  ///
  /// It runs before the mapper reads the aggregate, so changes made here are
  /// what gets written. Matching callbacks chain in ascending
  /// [EntityCallback.getOrder].
  ///
  /// ### Parameters
  /// - [aggregate]: the domain object about to be converted.
  ///
  /// ### Returns
  /// The aggregate to convert; it may be [aggregate] or a changed copy.
  ///
  /// ### Contract and invariants
  /// The returned value must be assignable to [T]; the dispatcher casts it back.
  /// {@endtemplate}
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
  /// {@template jetleaf_after_convert_callback_class}
  /// Reflective [Class] handle for [AfterConvertCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<AfterConvertCallback> CLASS = Class<AfterConvertCallback>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_after_convert_callback_on_after_convert}
  /// Finishes converting a persistent representation into [entity].
  ///
  /// It runs after the mapper rebuilt the entity and before it is returned to
  /// the caller, so use it to reconnect value objects or derive transient
  /// fields. Matching callbacks chain in ascending [EntityCallback.getOrder].
  ///
  /// ### Parameters
  /// - [entity]: the domain entity produced by the mapper.
  ///
  /// ### Returns
  /// The entity to expose to the caller; it may be [entity] or a changed copy.
  ///
  /// ### Contract and invariants
  /// The returned value must be assignable to [T]; the dispatcher casts it back.
  /// {@endtemplate}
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
  /// {@template jetleaf_after_load_callback_class}
  /// Reflective [Class] handle for [AfterLoadCallback].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<AfterLoadCallback> CLASS = Class<AfterLoadCallback>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_after_load_callback_on_after_load}
  /// Post-processes [entity] after it has been loaded.
  ///
  /// It runs once the entity is fully materialized, so it can populate derived
  /// state that is not stored in the data store. Matching callbacks chain in
  /// ascending [EntityCallback.getOrder].
  ///
  /// ### Parameters
  /// - [entity]: the loaded entity.
  ///
  /// ### Returns
  /// The entity to expose to the caller; it may be [entity] or a changed copy.
  ///
  /// ### Contract and invariants
  /// The returned value must be assignable to [T]; the dispatcher casts it back.
  /// {@endtemplate}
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
  /// {@template jetleaf_entity_callbacks_class}
  /// Reflective [Class] handle for [EntityCallbacks].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<EntityCallbacks> CLASS = Class<EntityCallbacks>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_entity_callbacks_add}
  /// Registers one callback.
  ///
  /// Callbacks are kept in registration order, and that order breaks ties
  /// between two callbacks with the same [EntityCallback.getOrder]. Registering
  /// the same instance twice is allowed and makes it run twice.
  ///
  /// ### Parameters
  /// - [callback]: an [EntityCallback]; usually a concrete phase callback.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [callback] is not an [EntityCallback].
  ///
  /// ### Notes
  /// The parameter is typed [Object] so callers can pass values discovered at
  /// runtime, for example by a component scan; the check happens inside.
  /// {@endtemplate}
  void add(Object callback);

  /// {@template jetleaf_entity_callbacks_add_all}
  /// Registers every callback in [callbacks].
  ///
  /// Each element goes through [add], so validation and ordering behave
  /// exactly as for a single registration. Iteration stops at the first
  /// invalid element, after the earlier ones were already added.
  ///
  /// ### Parameters
  /// - [callbacks]: the callbacks to add, in order.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when any element is not an [EntityCallback].
  /// {@endtemplate}
  void addAll(Iterable<Object> callbacks);

  /// {@template jetleaf_entity_callbacks_callbacks_of}
  /// Returns the registered callbacks assignable to [T].
  ///
  /// The filter is a runtime type test, so [T] may be a concrete callback type
  /// such as `BeforeSaveCallback` or a broad type such as `Object`. The result
  /// preserves registration order and is not sorted by
  /// [EntityCallback.getOrder]; use it for inspection, not dispatch.
  ///
  /// ### Type parameters
  /// - [T]: the callback type to keep.
  ///
  /// ### Returns
  /// The matching callbacks. The default implementation returns a lazy view
  /// over the registry, so it also reflects callbacks added later; copy it if
  /// you store it.
  /// {@endtemplate}
  Iterable<T> callbacksOf<T>();

  /// {@template jetleaf_entity_callbacks_before_save}
  /// Runs the [BeforeSaveCallback] chain.
  ///
  /// Every registered callback whose [EntityCallback.supports] accepts the
  /// current value runs in ascending [EntityCallback.getOrder], each receiving
  /// the previous result. The chain starts from [entity].
  ///
  /// ### Parameters
  /// - [entity]: the entity about to be saved.
  /// - [aggregateChange]: the change descriptor that triggered the save.
  ///
  /// ### Returns
  /// The entity produced by the last matching callback, or [entity] when none
  /// matched.
  ///
  /// ### Notes
  /// The final value is cast back to [T]; a callback that returns another
  /// type fails at runtime.
  /// {@endtemplate}
  T invokeBeforeSave<T>(T entity, Object aggregateChange);

  /// {@template jetleaf_entity_callbacks_after_save}
  /// Runs the [AfterSaveCallback] chain.
  ///
  /// Every registered callback whose [EntityCallback.supports] accepts the
  /// current value runs in ascending [EntityCallback.getOrder], each receiving
  /// the previous result. The chain starts from [entity].
  ///
  /// ### Parameters
  /// - [entity]: the persisted entity.
  /// - [aggregateChange]: the change descriptor that triggered the save.
  ///
  /// ### Returns
  /// The entity produced by the last matching callback, or [entity] when none
  /// matched.
  ///
  /// ### Notes
  /// The final value is cast back to [T]; a callback that returns another
  /// type fails at runtime.
  /// {@endtemplate}
  T invokeAfterSave<T>(T entity, Object aggregateChange);

  /// {@template jetleaf_entity_callbacks_before_convert}
  /// Runs the [BeforeConvertCallback] chain.
  ///
  /// Every registered callback whose [EntityCallback.supports] accepts the
  /// current value runs in ascending [EntityCallback.getOrder], each receiving
  /// the previous result. The chain starts from [aggregate].
  ///
  /// ### Parameters
  /// - [aggregate]: the domain aggregate about to be converted.
  ///
  /// ### Returns
  /// The aggregate produced by the last matching callback, or [aggregate] when
  /// none matched.
  ///
  /// ### Notes
  /// The final value is cast back to [T]; a callback that returns another
  /// type fails at runtime.
  /// {@endtemplate}
  T invokeBeforeConvert<T>(T aggregate);

  /// {@template jetleaf_entity_callbacks_after_convert}
  /// Runs the [AfterConvertCallback] chain.
  ///
  /// Every registered callback whose [EntityCallback.supports] accepts the
  /// current value runs in ascending [EntityCallback.getOrder], each receiving
  /// the previous result. The chain starts from [entity].
  ///
  /// ### Parameters
  /// - [entity]: the entity produced by the mapper.
  ///
  /// ### Returns
  /// The entity produced by the last matching callback, or [entity] when none
  /// matched.
  ///
  /// ### Notes
  /// The final value is cast back to [T]; a callback that returns another
  /// type fails at runtime.
  /// {@endtemplate}
  T invokeAfterConvert<T>(T entity);

  /// {@template jetleaf_entity_callbacks_after_load}
  /// Runs the [AfterLoadCallback] chain.
  ///
  /// Every registered callback whose [EntityCallback.supports] accepts the
  /// current value runs in ascending [EntityCallback.getOrder], each receiving
  /// the previous result. The chain starts from [entity].
  ///
  /// ### Parameters
  /// - [entity]: the entity loaded from the data store.
  ///
  /// ### Returns
  /// The entity produced by the last matching callback, or [entity] when none
  /// matched.
  ///
  /// ### Notes
  /// The final value is cast back to [T]; a callback that returns another
  /// type fails at runtime.
  /// {@endtemplate}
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
  /// {@template jetleaf_abstract_entity_callbacks_callbacks}
  /// The registered callbacks, in registration order.
  ///
  /// The registry owns the list and appends to it in [add] and [addAll].
  /// Equality of the registry uses an unmodifiable view of it, so two
  /// registries are equal when they hold the same callbacks in the same order.
  /// {@endtemplate}
  final List<Object> _callbacks;

  /// {@macro jetleaf_abstract_entity_callbacks}
  ///
  /// ### Parameters
  /// - [callbacks]: optional initial callbacks, kept in iteration order.
  ///
  /// ### Notes
  /// The iterable is copied into a new list, so later changes to it do not
  /// affect the registry.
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

  /// {@template jetleaf_abstract_entity_callbacks_get_ordered_callbacks_of}
  /// Returns the callbacks assignable to [T], sorted for dispatch.
  ///
  /// Callbacks implementing [Ordered] are sorted by [Ordered.getOrder];
  /// others use `0`. Equal orders keep registration order.
  ///
  /// ### Type parameters
  /// - [T]: the callback type to collect.
  ///
  /// ### Returns
  /// A new ordered list; mutating it does not affect the registry.
  ///
  /// ### Behavior
  /// It walks the registry once, pairs each matching callback with its index,
  /// sorts with [OrderComparator] and falls back to the index when orders are
  /// equal, then unwraps the callbacks.
  /// {@endtemplate}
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

/// {@template jetleaf_callback_entry}
/// A callback plus its registration index, used for stable ordering.
///
/// [AbstractEntityCallbacks.getOrderedCallbacksOf] builds one entry per
/// registered callback assignable to the requested type, sorts them by
/// [Ordered.getOrder] and then by [index], and finally unwraps the callback.
/// Keeping the index is what makes two callbacks with the same order run in
/// the order they were registered.
///
/// ### Type parameters
/// - [T]: the callback type requested by the caller.
///
/// ### See Also
/// - [AbstractEntityCallbacks.getOrderedCallbacksOf]
/// {@endtemplate}
final class _CallbackEntry<T> {
  /// {@template jetleaf_callback_entry_callback}
  /// The callback being ordered.
  ///
  /// It is the value returned to the dispatcher once sorting finished and is
  /// always assignable to [T].
  /// {@endtemplate}
  final T callback;
  /// {@template jetleaf_callback_entry_index}
  /// The callback's position in the registry when it was collected.
  ///
  /// It is the tie-breaker when two callbacks report the same
  /// [Ordered.getOrder], which reproduces registration order for equal orders.
  /// {@endtemplate}
  final int index;

  /// {@macro jetleaf_callback_entry}
  ///
  /// ### Parameters
  /// - [callback]: the callback to order, already known to be a [T].
  /// - [index]: its zero-based position in the registry.
  const _CallbackEntry(this.callback, this.index);
}