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

import './built_in_type_converters.dart';
import './type_converter.dart';
import './type_converter_registry.dart';

/// {@template jetleaf_default_type_converter_registry}
/// Default [ConfigurableTypeConverterRegistry] backed by an ordered list of
/// [TypeConverter] instances.
///
/// Every read and write of the backing list runs inside [synchronized] on that
/// list, so the registry is safe for concurrent asynchronous use within one
/// isolate. Converters are consulted in list order; the chain from
/// [DefaultTypeConverterRegistry.defaults] places specialized converters before
/// the catch-all [IdentityConverter].
///
/// ### Usage Example
/// ```dart
/// final registry = DefaultTypeConverterRegistry.defaults();
/// final isoString = registry.toColumn(DateTime.now(), DateTime);
/// ```
///
/// ### See Also
/// - [TypeConverterRegistry]
/// - [ConfigurableTypeConverterRegistry]
/// {@endtemplate}
final class DefaultTypeConverterRegistry with EqualsAndHashCode implements ConfigurableTypeConverterRegistry {
  /// {@template jetleaf_default_type_converter_registry_class}
  /// Reflective [Class] handle for [DefaultTypeConverterRegistry].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration, built
  /// here from a `null` source and the `jetleaf_data` package name. It lets the
  /// reflection layer identify the registry without a hard-coded string.
  ///
  /// ### See Also
  /// - [DefaultTypeConverterRegistry]
  /// {@endtemplate}
  static final Class<DefaultTypeConverterRegistry> CLASS = Class<DefaultTypeConverterRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_default_type_converter_registry_instance}
  /// Process-wide shared default registry.
  ///
  /// Initialized once with [DefaultTypeConverterRegistry.defaults], so it
  /// already contains the built-in converters. Because registrations are
  /// mutable, code that must not observe another component's converters should
  /// build its own instance instead of using this one.
  ///
  /// ### See Also
  /// - [getSharedInstance]
  /// {@endtemplate}
  static final DefaultTypeConverterRegistry instance = DefaultTypeConverterRegistry.defaults();

  /// {@template jetleaf_default_type_converter_registry_get_shared_instance}
  /// Returns the process-wide shared registry.
  ///
  /// Equivalent to reading [instance]; provided as a method for callers that
  /// prefer an accessor.
  ///
  /// ### Returns
  /// The shared [DefaultTypeConverterRegistry].
  /// {@endtemplate}
  static DefaultTypeConverterRegistry getSharedInstance() => instance;

  /// {@template jetleaf_default_type_converter_registry_converters}
  /// Mutable backing list of converters, highest priority first.
  ///
  /// It is copied from the constructor argument so the caller keeps ownership
  /// of the original list. Access is guarded by [synchronized] on this list in
  /// every operation that reads or changes it.
  /// {@endtemplate}
  final List<TypeConverter> _converters;

  /// {@template jetleaf_default_type_converter_registry_constructor}
  /// Creates a registry containing [converters].
  ///
  /// The list is copied, so mutating the argument afterwards does not affect
  /// the registry.
  ///
  /// ### Parameters
  /// - [converters]: the initial converter chain in priority order; defaults
  ///   to an empty list.
  ///
  /// ### Example
  /// ```dart
  /// final registry = DefaultTypeConverterRegistry();
  /// ```
  /// {@endtemplate}
  DefaultTypeConverterRegistry([List<TypeConverter> converters = const []])
      : _converters = List.of(converters);

  /// {@template jetleaf_default_type_converter_registry_defaults}
  /// Creates a registry pre-populated with the built-in converters.
  ///
  /// Registers, in order, [BoolConverter], [DateTimeConverter],
  /// [EnumConverter], [NumberConverter] and [IdentityConverter]. The identity
  /// converter is last so it acts as the fallback for any type the others do
  /// not claim.
  ///
  /// ### Returns
  /// A new registry with the default chain.
  ///
  /// ### See Also
  /// - [TypeConverterRegistry.defaults]
  /// {@endtemplate}
  factory DefaultTypeConverterRegistry.defaults() => DefaultTypeConverterRegistry([
    const BoolConverter(),
    const DateTimeConverter(),
    const EnumConverter(),
    const NumberConverter(),
    const GeometryConverter(),
    const IdentityConverter(),
  ]);

  @override
  List<TypeConverter> getConverters() => synchronized(_converters, () => List.unmodifiable(_converters));

  @override
  void register(TypeConverter converter, {bool append = false}) {
    synchronized(_converters, () {
      if (append) {
        _converters.add(converter);
      } else {
        _converters.insert(0, converter);
      }
    });
  }

  @override
  void clear() {
    synchronized(_converters, _converters.clear);
  }

  @override
  Object? toColumn(Object? value, Type attributeType) {
    if (value == null) return null;

    return synchronized(_converters, () {
      for (final converter in _converters) {
        if (converter.canConvertToColumn(attributeType)) {
          return converter.toColumn(value);
        }
      }
      return value;
    });
  }

  @override
  Object? fromColumn(Object? value, Type attributeType) {
    if (value == null) return null;

    return synchronized(_converters, () {
      for (final converter in _converters) {
        if (converter.canConvertFromColumn(attributeType)) {
          return converter.fromColumn(value, attributeType);
        }
      }
      return value;
    });
  }

  @override
  List<Object?> equalizedProperties() => [_converters, runtimeType];
}