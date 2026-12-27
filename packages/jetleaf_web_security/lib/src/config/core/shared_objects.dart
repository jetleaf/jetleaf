import 'package:jetleaf_core/lang.dart' show IllegalStateException;

/// {@template shared_objects}
/// Type-keyed bag of objects that every security configurer can read.
///
/// Configurers run in two phases. During [SharedObjects]-aware initialization
/// they may look up long-lived collaborators - an authentication manager, a
/// context repository, an entry point, a trust resolver - that were supplied by
/// the application or by another configurer. Sharing them here keeps
/// configurers independent: none needs a constructor parameter for every
/// collaborator it might use.
///
/// ### Contract and invariants
/// - Values are keyed by their declared contract type, so a configurer asks for
///   what it needs (`get<AuthenticationManager>()`), not for an implementation.
/// - A lookup also finds a value stored under a subtype of the requested type.
///   When several stored values match, the most recently stored exact key wins
///   first, then the first matching value in insertion order.
/// - [put] replaces any value stored under the same exact type.
/// - The collection is mutable while the chain is configured and must not be
///   mutated once the first build has started.
///
/// ### Example
/// ```dart
/// final shared = SharedObjects();
/// shared.put<AuthenticationEntryPoint>(const BearerAuthenticationEntryPoint());
/// final entryPoint = shared.get<AuthenticationEntryPoint>();
/// ```
///
/// ### See also
/// - [SecurityConfigurer] - the consumer of shared objects.
/// {@endtemplate}
class SharedObjects {
  /// Values stored by exact contract type.
  final Map<Type, Object> _objects = {};

  /// {@macro shared_objects}
  SharedObjects();

  /// Stores [object] under its static type [T].
  ///
  /// ### Parameters
  /// - [object]: The collaborator to publish. Storing a new value for the same
  ///   [T] replaces the previous one.
  void put<T extends Object>(T object) {
    _objects[T] = object;
  }

  /// Returns the object registered for [T], or `null` when none matches.
  ///
  /// ### Returns
  /// An exact-key match first; otherwise the first stored value assignable to
  /// [T]. A missing value yields `null` rather than an error, so callers can
  /// fall back to a default.
  T? get<T extends Object>() {
    final exact = _objects[T];
    if (exact is T) return exact;

    for (final value in _objects.values) {
      if (value is T) return value;
    }
    return null;
  }

  /// Returns the object registered for [T] and fails when none exists.
  ///
  /// ### Throws
  /// [IllegalStateException] when no stored value is assignable to [T].
  ///
  /// ### Returns
  /// The resolved object.
  T require<T extends Object>() {
    final value = get<T>();
    if (value == null) {
      throw IllegalStateException('No shared object of type $T is registered');
    }
    return value;
  }

  /// Returns whether any stored value is assignable to [T].
  bool contains<T extends Object>() => get<T>() != null;

  /// Returns an unmodifiable snapshot of the stored values keyed by type.
  Map<Type, Object> obtainEntries() => Map.unmodifiable(_objects);
}
