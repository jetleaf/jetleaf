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

import './default_type_converter_registry.dart';
import './type_converter.dart';

/// {@template jetleaf_type_converter_registry}
/// Read-only registry contract for resolving [TypeConverter] instances and
/// converting values between entity attributes and database columns/documents.
///
/// The registry owns an ordered list of converters. For each conversion it
/// walks that list in priority order, asks each converter whether it supports
/// the declared [Type], and delegates to the first one that does. When no
/// converter matches, the value passes through unchanged, which makes the
/// registry safe to use for types that need no transformation.
///
/// Repositories, row mappers and metadata builders use it as the single place
/// to turn an entity field into a driver value and back.
///
/// ### Contract and invariants
/// - `null` values are returned as `null` in both directions.
/// - Order matters: the first matching converter wins.
/// - [getConverters] exposes an unmodifiable snapshot; change the registry
///   through [register] or, for a configurable registry,
///   [ConfigurableTypeConverterRegistry.clear].
///
/// ### See Also
/// - [ConfigurableTypeConverterRegistry]
/// - [DefaultTypeConverterRegistry]
/// - [TypeConverter]
/// {@endtemplate}
abstract interface class TypeConverterRegistry {
  /// {@template jetleaf_type_converter_registry_class}
  /// Reflective [Class] handle for [TypeConverterRegistry].
  ///
  /// [Class] is Jetleaf's runtime type descriptor, carrying a declaration's
  /// name, package and kind. It is built from a `null` source and the
  /// `jetleaf_data` package name so the reflection layer can identify the
  /// registry contract without a hard-coded string.
  ///
  /// ### See Also
  /// - [TypeConverterRegistry]
  /// {@endtemplate}
  static final Class<TypeConverterRegistry> CLASS = Class<TypeConverterRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_type_converter_registry_instance}
  /// Shared default registry instance.
  ///
  /// This is the same object as [DefaultTypeConverterRegistry.instance], a
  /// process-wide registry pre-populated with the built-in converters. Use it
  /// for stateless conversions; create a new registry when you need isolated
  /// registrations.
  ///
  /// ### See Also
  /// - [getSharedInstance]
  /// - [DefaultTypeConverterRegistry]
  /// {@endtemplate}
  static final DefaultTypeConverterRegistry instance = DefaultTypeConverterRegistry.instance;

  /// {@template jetleaf_type_converter_registry_get_shared_instance}
  /// Returns the shared default registry.
  ///
  /// Equivalent to reading [instance] and to
  /// [DefaultTypeConverterRegistry.getSharedInstance]; provided so callers can
  /// depend on the interface alone.
  ///
  /// ### Returns
  /// The process-wide [DefaultTypeConverterRegistry].
  ///
  /// ### See Also
  /// - [instance]
  /// {@endtemplate}
  static DefaultTypeConverterRegistry getSharedInstance() => DefaultTypeConverterRegistry.getSharedInstance();

  /// {@template jetleaf_type_converter_registry_constructor}
  /// Creates a registry over [converters].
  ///
  /// Redirects to [DefaultTypeConverterRegistry], which copies the list so
  /// later changes to the caller's list do not affect the registry.
  ///
  /// ### Parameters
  /// - [converters]: the initial converter chain in priority order; defaults
  ///   to an empty list.
  ///
  /// ### Returns
  /// A new mutable registry that also implements
  /// [ConfigurableTypeConverterRegistry].
  ///
  /// ### Example
  /// ```dart
  /// final registry = TypeConverterRegistry();
  /// ```
  /// {@endtemplate}
  factory TypeConverterRegistry([List<TypeConverter> converters]) = DefaultTypeConverterRegistry;

  /// {@template jetleaf_type_converter_registry_defaults}
  /// Creates a registry pre-populated with the built-in converter chain.
  ///
  /// Redirects to [DefaultTypeConverterRegistry.defaults], which registers the
  /// built-in converters in their default priority order.
  ///
  /// ### Returns
  /// A new registry ready for common Dart types.
  ///
  /// ### See Also
  /// - [DefaultTypeConverterRegistry.defaults]
  /// {@endtemplate}
  factory TypeConverterRegistry.defaults() = DefaultTypeConverterRegistry.defaults;

  /// {@template jetleaf_type_converter_registry_get_converters}
  /// Returns the registered converters in priority order.
  ///
  /// The result is an unmodifiable view: callers can iterate it but must use
  /// [register] (or a configurable registry) to change the registry.
  ///
  /// ### Returns
  /// An unmodifiable list, highest priority first.
  /// {@endtemplate}
  List<TypeConverter> getConverters();

  /// {@template jetleaf_type_converter_registry_register}
  /// Registers [converter] in this registry.
  ///
  /// The default registry inserts at the front so the newest converter wins,
  /// unless [append] is `true`, in which case it is added at the end as a
  /// fallback.
  ///
  /// ### Parameters
  /// - [converter]: the converter to add.
  /// - [append]: whether to add it after the existing converters instead of
  ///   before them; defaults to `false`.
  /// {@endtemplate}
  void register(TypeConverter converter, {bool append = false});

  /// {@template jetleaf_type_converter_registry_to_column}
  /// Converts an entity attribute [value] of [attributeType] into its column
  /// or document representation.
  ///
  /// The first registered converter whose [TypeConverter.canConvertToColumn]
  /// accepts [attributeType] handles the value. A `null` value short-circuits
  /// to `null`, and an unconvertible value is returned unchanged.
  ///
  /// ### Parameters
  /// - [value]: the attribute value; may be `null`.
  /// - [attributeType]: the declared Dart type of the field.
  ///
  /// ### Returns
  /// The converted value, the original [value] when no converter matches, or
  /// `null` for a `null` input.
  ///
  /// ### See Also
  /// - [fromColumn]
  /// {@endtemplate}
  Object? toColumn(Object? value, Type attributeType);

  /// {@template jetleaf_type_converter_registry_from_column}
  /// Converts a column or document [value] back into [attributeType].
  ///
  /// The first registered converter whose [TypeConverter.canConvertFromColumn]
  /// accepts [attributeType] handles the value. A `null` value short-circuits
  /// to `null`, and an unconvertible value is returned unchanged.
  ///
  /// ### Parameters
  /// - [value]: the stored value; may be `null`.
  /// - [attributeType]: the declared Dart type of the destination field.
  ///
  /// ### Returns
  /// The reconstructed value, the original [value] when no converter matches,
  /// or `null` for a `null` input.
  ///
  /// ### See Also
  /// - [toColumn]
  /// {@endtemplate}
  Object? fromColumn(Object? value, Type attributeType);
}

/// {@template jetleaf_configurable_type_converter_registry}
/// Registry that can be changed after construction.
///
/// Extends the read-only [TypeConverterRegistry] with operations that remove
/// registrations. [DefaultTypeConverterRegistry] is the standard
/// implementation.
///
/// ### See Also
/// - [TypeConverterRegistry]
/// - [DefaultTypeConverterRegistry]
/// {@endtemplate}
abstract interface class ConfigurableTypeConverterRegistry implements TypeConverterRegistry {
  /// {@template jetleaf_configurable_type_converter_registry_class}
  /// Reflective [Class] handle for [ConfigurableTypeConverterRegistry].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration. It is
  /// built from a `null` source and the `jetleaf_data` package name so the
  /// reflection layer can identify the contract without a hard-coded string.
  ///
  /// ### See Also
  /// - [ConfigurableTypeConverterRegistry]
  /// {@endtemplate}
  static final Class<ConfigurableTypeConverterRegistry> CLASS = Class<ConfigurableTypeConverterRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_configurable_type_converter_registry_clear}
  /// Removes every registered converter.
  ///
  /// After this call the registry performs no transformation: values pass
  /// through both [TypeConverterRegistry.toColumn] and
  /// [TypeConverterRegistry.fromColumn] unchanged. The registry stays usable;
  /// register new converters to restore behavior.
  /// {@endtemplate}
  void clear();
}