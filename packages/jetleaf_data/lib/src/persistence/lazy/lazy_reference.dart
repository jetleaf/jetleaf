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
import 'package:meta/meta.dart';

/// {@template jetleaf_lazy_value_loader}
/// Callback that performs the actual asynchronous load for a
/// [LazyReference].
///
/// A loader is supplied by generated code (or written by hand) and is expected
/// to query the relationship through a `LazyLoader`, a `Repository` or a
/// `PersistenceContext`. The reference owns caching and in-flight
/// de-duplication, so a loader does not need to memoize anything itself.
///
/// ### Returns
/// The loaded value, or `null` when the association is absent.
/// {@endtemplate}
typedef LazyValueLoader<T> = Future<T?> Function();

/// {@template jetleaf_lazy_reference}
/// Cached, explicitly asynchronous handle to one relationship value.
///
/// Dart has no transparent lazy property: reading a field is synchronous while
/// loading a relationship is not. A `LazyReference` is the honest alternative.
/// It holds the owning entity, the relationship property name, a
/// [LazyValueLoader] and the value once it has been loaded, and it exposes the
/// load as a [Future] through [get].
///
/// ### Behavior
/// - The first [get] runs the loader; concurrent calls share the same in-flight
///   future instead of issuing duplicate queries.
/// - A successful load is cached, including a `null` result: an absent
///   association is not queried again until [clear] is called.
/// - A failed load is not cached; the next [get] retries.
/// - [peek] never triggers I/O and returns `null` until something is loaded.
///
/// ### Example
/// ```dart
/// final reference = LazyReference<Profile>(
///   owner: user,
///   property: 'profile',
///   loader: () => loader.loadOne<Profile>(
///     owner: user,
///     property: 'profile',
///     reference: reference,
///     foreignKey: user.profileId,
///   ),
/// );
///
/// final profile = await reference.get(); // one query
/// final cached = reference.peek();       // no query
/// ```
///
/// ### See Also
/// - [AbstractLazyReference]
/// - [DefaultLazyReference]
/// - `LazyLoader`
/// {@endtemplate}
abstract interface class LazyReference<T> {
  /// {@template jetleaf_lazy_reference_class}
  /// Reflective [Class] descriptor for [LazyReference].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<LazyReference> CLASS = Class<LazyReference>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_lazy_reference_factory}
  /// Creates the default reference.
  ///
  /// ### Parameters
  /// - [owner]: the entity the relationship belongs to.
  /// - [loader]: callback that performs the actual load.
  /// - [property]: optional relationship property name for diagnostics.
  ///
  /// ### Returns
  /// A [DefaultLazyReference] wired to [loader].
  /// {@endtemplate}
  factory LazyReference({
    required Object owner,
    required LazyValueLoader<T> loader,
    String? property,
  }) = DefaultLazyReference<T>;

  /// {@template jetleaf_lazy_reference_get_owner}
  /// Returns the entity this reference belongs to.
  ///
  /// ### Returns
  /// The owner passed at construction, never `null`.
  /// {@endtemplate}
  Object getOwner();

  /// {@template jetleaf_lazy_reference_get_property}
  /// Returns the relationship property name, or the empty string when the
  /// reference was created without one.
  ///
  /// ### Returns
  /// The property name, never `null`.
  /// {@endtemplate}
  String getProperty();

  /// {@template jetleaf_lazy_reference_get}
  /// Loads the value on first use and returns the cached value afterwards.
  ///
  /// Concurrent calls while a load is running return the same future.
  ///
  /// ### Returns
  /// A future completing with the loaded value, which may be `null` when the
  /// association is absent.
  ///
  /// ### Behavior
  /// A successful load, including `null`, is cached. A failed load is not, so
  /// the next call retries.
  /// {@endtemplate}
  Future<T?> get();

  /// {@template jetleaf_lazy_reference_peek}
  /// Returns the cached value without loading, or `null` when nothing has been
  /// loaded yet.
  ///
  /// ### Returns
  /// The cached value; `null` both when nothing is loaded and when `null` was
  /// cached. Use [isLoaded] to distinguish the two.
  /// {@endtemplate}
  T? peek();

  /// {@template jetleaf_lazy_reference_is_loaded}
  /// Whether a value (including `null`) has been loaded and cached.
  ///
  /// ### Returns
  /// `true` after [get] succeeds or [cache] is called.
  /// {@endtemplate}
  bool isLoaded();

  /// {@template jetleaf_lazy_reference_is_loading}
  /// Whether a load is currently running.
  ///
  /// ### Returns
  /// `true` between the start of [get] and its completion or failure.
  /// {@endtemplate}
  bool isLoading();

  /// {@template jetleaf_lazy_reference_cache}
  /// Stores [value] as the loaded result without running the loader.
  ///
  /// Used by a `LazyLoader` that performs the query itself and hands the result
  /// back to the reference. It marks the reference as loaded even when [value]
  /// is `null`.
  ///
  /// ### Parameters
  /// - [value]: the value to cache.
  /// {@endtemplate}
  void cache(T? value);

  /// {@template jetleaf_lazy_reference_clear}
  /// Drops the cached value and any in-flight load, so the next [get] reloads.
  ///
  /// A load already in flight is not cancelled; its result is discarded when it
  /// completes because the generation changed.
  /// {@endtemplate}
  void clear();
}

/// {@template jetleaf_abstract_lazy_reference}
/// Shared caching algorithm for [LazyReference] implementations.
///
/// It stores the owner, property, loader and loaded value, de-duplicates
/// concurrent loads and caches both present and absent results. Subclasses
/// normally add nothing and only exist to provide the concrete `CLASS`
/// handle.
///
/// ### Value semantics
/// Equality compares the owner, the property, whether the value is loaded and
/// the loaded value. Two references for the same owner and property are equal
/// while both are unloaded, and stop being equal once one of them loads a
/// different value.
/// {@endtemplate}
abstract class AbstractLazyReference<T>
    with EqualsAndHashCode
    implements LazyReference<T> {
  /// {@template jetleaf_abstract_lazy_reference_owner}
  /// The entity the referenced relationship belongs to.
  ///
  /// Stored as given and returned by [getOwner]; it also participates in
  /// equality.
  /// {@endtemplate}
  final Object _owner;
  /// {@template jetleaf_abstract_lazy_reference_property}
  /// The relationship property name, or the empty string when none was given.
  ///
  /// Used for diagnostics and equality, not for loading.
  /// {@endtemplate}
  final String _property;
  /// {@template jetleaf_abstract_lazy_reference_loader}
  /// Callback that performs the actual asynchronous load.
  ///
  /// Invoked at most once per loaded generation; caching and de-duplication
  /// happen in [get], so the loader does not need to memoize.
  /// {@endtemplate}
  final LazyValueLoader<T> _loader;

  /// {@template jetleaf_abstract_lazy_reference_value}
  /// The cached value, or `null` before anything is loaded.
  ///
  /// A cached `null` is a real result: [_loaded] distinguishes it from "not
  /// loaded yet".
  /// {@endtemplate}
  T? _value;
  /// {@template jetleaf_abstract_lazy_reference_loaded}
  /// Whether [_value] holds a cached result, including a cached `null`.
  /// {@endtemplate}
  bool _loaded = false;
  /// {@template jetleaf_abstract_lazy_reference_pending}
  /// The in-flight load, shared by concurrent [get] calls, or `null` when idle.
  /// {@endtemplate}
  Future<T?>? _pending;
  /// {@template jetleaf_abstract_lazy_reference_generation}
  /// Counter bumped by [clear] to invalidate in-flight loads.
  ///
  /// A load only writes its result when its captured generation still matches,
  /// so a result that arrives after [clear] is discarded.
  /// {@endtemplate}
  int _generation = 0;

  /// {@template jetleaf_abstract_lazy_reference_constructor}
  /// Creates a reference over [owner] and [loader].
  ///
  /// ### Parameters
  /// - [owner]: the entity the relationship belongs to.
  /// - [loader]: callback that performs the load.
  /// - [property]: optional relationship property name; stored as the empty
  ///   string when omitted.
  ///
  /// ### Notes
  /// Nothing is loaded by the constructor; the first [get] runs [loader].
  /// {@endtemplate}
  AbstractLazyReference({
    required Object owner,
    required LazyValueLoader<T> loader,
    String? property,
  }) : _owner = owner,
       _loader = loader,
       _property = property ?? '';

  @override
  Object getOwner() => _owner;

  @override
  String getProperty() => _property;

  @override
  Future<T?> get() {
    if (_loaded) return Future<T?>.value(_value);
    final pending = _pending;
    if (pending != null) return pending;

    final generation = _generation;
    final future = _load(generation);
    _pending = future;
    return future;
  }

  /// {@template jetleaf_abstract_lazy_reference_load}
  /// Runs the loader and caches its result for [generation].
  ///
  /// ### Parameters
  /// - [generation]: the generation captured when the load started.
  ///
  /// ### Behavior
  /// The result is cached only while the generation is unchanged; a [clear]
  /// during the load discards it. The pending future is cleared in a `finally`,
  /// so a failure also resets the in-flight state and allows a retry.
  /// {@endtemplate}
  Future<T?> _load(int generation) async {
    try {
      final value = await _loader();
      if (generation == _generation) {
        _value = value;
        _loaded = true;
      }
      return value;
    } finally {
      if (generation == _generation) {
        _pending = null;
      }
    }
  }

  @override
  T? peek() => _value;

  @override
  bool isLoaded() => _loaded;

  @override
  bool isLoading() => _pending != null;

  @override
  void clear() {
    _generation++;
    _value = null;
    _loaded = false;
    _pending = null;
  }

  @override
  void cache(T? value) {
    _value = value;
    _loaded = true;
  }

  @override
  List<Object?> equalizedProperties() => [_owner, _property, _loaded, _value];
}

/// {@template jetleaf_default_lazy_reference}
/// Default [LazyReference] implementation.
///
/// It inherits the caching algorithm from [AbstractLazyReference] and only
/// contributes its reflective handle.
/// {@endtemplate}
@internal
final class DefaultLazyReference<T> extends AbstractLazyReference<T> {
  /// {@template jetleaf_default_lazy_reference_class}
  /// Reflective [Class] descriptor for [DefaultLazyReference].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<DefaultLazyReference> CLASS = Class<DefaultLazyReference>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_default_lazy_reference_constructor}
  /// Creates a reference over [owner] and [loader].
  ///
  /// ### Parameters
  /// - [owner]: the entity the relationship belongs to.
  /// - [loader]: callback that performs the load.
  /// - [property]: optional relationship property name.
  ///
  /// ### Notes
  /// Forwards everything to [AbstractLazyReference]; it adds no behavior.
  /// {@endtemplate}
  DefaultLazyReference({
    required super.owner,
    required super.loader,
    super.property,
  });
}