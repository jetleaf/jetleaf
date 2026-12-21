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

/// {@template jetleaf_plugin_api_version_range}
/// Inclusive range of `jetleaf_plugin` SPI versions an extension supports.
///
/// The SPI is versioned as a single integer. An extension does not claim one
/// exact version but a closed interval `[minimum, maximum]`, so it can state
/// that it works with several host releases at once. Before running an
/// extension the host checks [includes] against [PluginApiVersion.CURRENT] and
/// rejects the extension when its range does not contain the host version.
///
/// Use [PluginApiVersion.CURRENT_RANGE] to support exactly the host's version,
/// or widen the range when an extension is known to be compatible with more.
///
/// ### Contract and invariants
/// - Both bounds are inclusive: `minimum` and `maximum` themselves are
///   supported.
/// - The constructor does not validate the bounds, so a range with
///   `minimum > maximum` is constructible but [includes] then always returns
///   `false`.
///
/// ### Example
/// ```dart
/// const range = PluginApiVersionRange(minimum: 1, maximum: 2);
/// range.includes(1); // true
/// range.includes(2); // true
/// range.includes(3); // false
/// ```
///
/// ### See Also
/// - [PluginApiVersion]
/// - [PluginApiVersionRange.minimum]
/// - [PluginApiVersionRange.maximum]
/// {@endtemplate}
final class PluginApiVersionRange with EqualsAndHashCode {
  /// {@template jetleaf_plugin_api_version_range_class}
  /// Reflective [Class] handle for [PluginApiVersionRange].
  ///
  /// [Class] is the runtime descriptor of a Dart type: it carries the type
  /// argument and the owning package name, and is used wherever a type has to
  /// be passed as a value (registries, pod definitions, reflective lookups).
  /// The handle is built with a `null` protection domain, which defaults to the
  /// current one, and [PackageNames.PLUGIN] as its package.
  ///
  /// ### See Also
  /// - [PluginApiVersionRange]
  /// {@endtemplate}
  static final Class<PluginApiVersionRange> CLASS =
      Class<PluginApiVersionRange>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_api_version_range_minimum}
  /// Lowest supported SPI version, inclusive.
  ///
  /// The host's version must be greater than or equal to it for an extension
  /// declaring this range to be accepted. It is one half of the interval tested
  /// by [includes] and is compared together with [maximum]; neither bound is
  /// validated against the other at construction.
  ///
  /// ### See Also
  /// - [maximum]
  /// - [includes]
  /// {@endtemplate}
  final int minimum;

  /// {@template jetleaf_plugin_api_version_range_maximum}
  /// Highest supported SPI version, inclusive.
  ///
  /// The host's version must be less than or equal to it for an extension
  /// declaring this range to be accepted. It closes the interval tested by
  /// [includes]; when it is lower than [minimum] the range matches nothing.
  ///
  /// ### See Also
  /// - [minimum]
  /// - [includes]
  /// {@endtemplate}
  final int maximum;

  /// {@template jetleaf_plugin_api_version_range_constructor}
  /// Creates an inclusive range from [minimum] to [maximum].
  ///
  /// Both bounds are stored as given: the constructor performs no validation,
  /// so callers are responsible for passing `minimum <= maximum` if they want
  /// the range to match anything. Instances are immutable and can be `const`.
  ///
  /// ### Parameters
  /// - [minimum]: the lowest supported SPI version, inclusive.
  /// - [maximum]: the highest supported SPI version, inclusive.
  ///
  /// ### Example
  /// ```dart
  /// const range = PluginApiVersionRange(minimum: 1, maximum: 1);
  /// ```
  ///
  /// ### See Also
  /// - [includes]
  /// {@endtemplate}
  const PluginApiVersionRange({
    required this.minimum,
    required this.maximum,
  });

  /// {@template jetleaf_plugin_api_version_range_includes}
  /// Returns `true` when [version] is between [minimum] and [maximum],
  /// inclusive.
  ///
  /// This is the check the host performs against [PluginApiVersion.CURRENT]
  /// before running an extension. Both bounds count as supported, and a range
  /// whose bounds are inverted matches nothing.
  ///
  /// ### Parameters
  /// - [version]: the SPI version to test, usually [PluginApiVersion.CURRENT].
  ///
  /// ### Returns
  /// `true` for `minimum <= version <= maximum`, otherwise `false`.
  ///
  /// ### Example
  /// ```dart
  /// const range = PluginApiVersionRange(minimum: 1, maximum: 2);
  /// range.includes(2); // true
  /// range.includes(0); // false
  /// ```
  /// {@endtemplate}
  bool includes(int version) => version >= minimum && version <= maximum;

  @override
  List<Object?> equalizedProperties() => [minimum, maximum];
}

/// {@template jetleaf_plugin_api_version}
/// Versions of the extension SPI implemented by this host release.
///
/// The SPI is a single integer that changes when the shape of the extension
/// API changes incompatibly. Extensions declare support through
/// [PluginApiVersionRange]; the host advertises [CURRENT] and [CURRENT_RANGE]
/// so an extension can compare against what it is running on.
///
/// This type is a namespace of constants and is never instantiated.
///
/// ### See Also
/// - [PluginApiVersionRange]
/// - `PluginExtension.readSupportedApiVersions`
/// {@endtemplate}
abstract final class PluginApiVersion {
  /// {@template jetleaf_plugin_api_version_current}
  /// The SPI version implemented by this release.
  ///
  /// It is the value the host checks against an extension's declared range and
  /// the one an extension should compare with when it needs to adapt to a
  /// newer host. Advanced only when the extension API changes in a way that
  /// older extensions cannot follow.
  ///
  /// ### See Also
  /// - [CURRENT_RANGE]
  /// - [PluginApiVersionRange.includes]
  /// {@endtemplate}
  static const int CURRENT = 1;

  /// {@template jetleaf_plugin_api_version_current_range}
  /// The range matching [CURRENT].
  ///
  /// A convenience for extensions that support exactly the host's version:
  /// return it from `readSupportedApiVersions` instead of building
  /// `PluginApiVersionRange(minimum: CURRENT, maximum: CURRENT)` by hand. Because
  /// it is a closed interval of one value, it only matches [CURRENT].
  ///
  /// ### See Also
  /// - [CURRENT]
  /// - [PluginApiVersionRange]
  /// {@endtemplate}
  static const PluginApiVersionRange CURRENT_RANGE = PluginApiVersionRange(
    minimum: 1,
    maximum: 1,
  );
}
