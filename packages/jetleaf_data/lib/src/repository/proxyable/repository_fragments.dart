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

/// {@template jetleaf_repository_fragments}
/// Runtime composition of repository fragment implementations.
///
/// A fragment is a non-repository interface a repository contract composes in,
/// for example a `SearchFragment` with a `search` method. Generated
/// repositories bind each fragment implementation as a constructor dependency
/// and delegate to it directly. Hand-written repositories, or a repository
/// running through `ProxyableRepository`, can compose fragments at runtime
/// instead: this class holds the implementations and dispatches a call to the
/// first one that declares the member.
///
/// ### Dispatch
/// A member is looked up reflectively on each implementation's class, in
/// order, so the order of [getImplementations] is the precedence order.
/// `Object` members (`toString`, `hashCode`, ...) are never dispatched.
///
/// ### Example
/// ```dart
/// final fragments = RepositoryFragments([UserSearchFragmentImpl()]);
///
/// if (fragments.handles('search')) {
///   final result = await fragments.invoke('search', ['ada'], const {});
/// }
/// ```
///
/// ### See Also
/// - `ProxyableRepository`, which accepts an instance to dispatch fragments
///   before query derivation.
/// {@endtemplate}
final class RepositoryFragments with EqualsAndHashCode {
  /// {@template jetleaf_repository_fragments_class}
  /// Reflective [Class] handle for [RepositoryFragments].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<RepositoryFragments>()` comparisons and type lookups work without
  /// mirrors.
  /// {@endtemplate}
  static final Class<RepositoryFragments> CLASS = Class<RepositoryFragments>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_fragments_object_members}
  /// Members every implementation inherits from `Object`; never fragment API.
  ///
  /// They are excluded so `handles('toString')` is false and a call cannot be
  /// dispatched to an inherited `Object` member instead of a real fragment
  /// method.
  /// {@endtemplate}
  static const Set<String> OBJECT_MEMBERS = {
    'toString',
    'hashCode',
    'runtimeType',
    'noSuchMethod',
    '==',
  };

  /// The implementations, in dispatch precedence order.
  final List<Object> _implementations;

  /// {@template jetleaf_repository_fragments_constructor}
  /// Creates a composition over [implementations].
  ///
  /// ### Parameters
  /// - [implementations]: fragment implementations. The first one that
  ///   declares a member handles it. The list is copied to an unmodifiable
  ///   list.
  /// {@endtemplate}
  RepositoryFragments(Iterable<Object> implementations)
      : _implementations = List<Object>.unmodifiable(implementations);

  /// {@template jetleaf_repository_fragments_get_implementations}
  /// Returns the fragment implementations in dispatch order.
  /// {@endtemplate}
  List<Object> getImplementations() => _implementations;

  /// {@template jetleaf_repository_fragments_is_empty}
  /// Whether no fragment implementation was supplied.
  /// {@endtemplate}
  bool isEmpty() => _implementations.isEmpty;

  /// {@template jetleaf_repository_fragments_handles}
  /// Whether some implementation declares [memberName].
  ///
  /// ### Parameters
  /// - [memberName]: the member name, without a trailing `=` for setters.
  ///
  /// ### Returns
  /// `true` when at least one implementation exposes the member.
  /// {@endtemplate}
  bool handles(String memberName) {
    if (OBJECT_MEMBERS.contains(memberName)) return false;
    for (final implementation in _implementations) {
      if (_memberOf(implementation, memberName) != null) return true;
    }
    return false;
  }

  /// {@template jetleaf_repository_fragments_invoke}
  /// Dispatches a member call to the first implementation that declares it.
  ///
  /// ### Parameters
  /// - [memberName]: the member name, without a trailing `=` for setters.
  /// - [positional]: positional arguments in declaration order.
  /// - [named]: named arguments keyed by symbol.
  ///
  /// ### Returns
  /// Whatever the fragment implementation returns, including a [Future].
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when no implementation declares
  /// [memberName].
  /// {@endtemplate}
  dynamic invoke(
    String memberName,
    List<Object?> positional, [
    Map<Symbol, Object?> named = const {},
  ]) {
    for (final implementation in _implementations) {
      final member = _memberOf(implementation, memberName);
      if (member == null) continue;

      final namedArguments = <String, dynamic>{
        for (final entry in named.entries) _symbolName(entry.key): entry.value,
      };
      return member.invoke(implementation, namedArguments, positional);
    }

    throw UnsupportedOperationException(
      'No fragment implementation handles "$memberName" '
      '(${_implementations.map((implementation) => implementation.runtimeType).join(', ')})',
    );
  }

  /// Returns the reflective member named [memberName] on [implementation],
  /// or `null` when the implementation does not declare it.
  Method? _memberOf(Object implementation, String memberName) {
    try {
      return Class.forType<dynamic>(implementation.runtimeType).getMethod(memberName);
    } on Object {
      return null;
    }
  }

  /// Returns the plain name of [symbol].
  static String _symbolName(Symbol symbol) {
    final raw = symbol.toString();
    final match = RegExp(r'Symbol\("([A-Za-z_][A-Za-z0-9_]*)"\)').firstMatch(raw);
    return match?.group(1) ?? (raw.startsWith('#') ? raw.substring(1) : raw);
  }

  @override
  List<Object?> equalizedProperties() => [_implementations];
}
