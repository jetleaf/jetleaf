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

/// {@template jetleaf_type_converter}
/// Contract for bidirectional conversion between **Dart entity attribute
/// values** and **database column or document representations**.
///
/// A converter is the bridge between an entity field's in-memory type and the
/// value a database driver can store. The mapping layer asks a converter
/// whether it handles a declared [Type] and, if so, hands it the value to
/// transform in one direction or the other. Implementations are normally
/// stateless and cheap to share, which is why the built-in converters are
/// `const`.
///
/// Two capability checks keep a conversion chain unambiguous:
/// - [canConvertToColumn] guards serialization through [toColumn].
/// - [canConvertFromColumn] guards deserialization through [fromColumn].
///
/// A converter may support only one direction, so callers must check the
/// matching capability before invoking the conversion.
///
/// ### Contract and invariants
/// - Capability methods receive the declared attribute [Type], not the runtime
///   type of a particular value.
/// - A `null` value means "no database value" and should be returned as `null`
///   unchanged.
/// - Converters do not mutate their input; they return a new representation.
///
/// ### See Also
/// - [BaseTypeConverter]
/// - `TypeConverterRegistry`
/// - `DefaultTypeConverterRegistry`
/// {@endtemplate}
abstract interface class TypeConverter {
  /// {@template jetleaf_type_converter_class}
  /// Reflective [Class] handle for [TypeConverter].
  ///
  /// [Class] is Jetleaf's runtime type descriptor: it exposes a declaration's
  /// name, package, kind and, for enums, its constant values. The handle is
  /// built from a `null` source and the `jetleaf_data` package name so the
  /// reflection layer can recognise the converter contract without relying on
  /// a hard-coded string.
  ///
  /// Framework code reads it when registering or inspecting converters;
  /// application code rarely needs it directly.
  ///
  /// ### See Also
  /// - [TypeConverter]
  /// {@endtemplate}
  static final Class<TypeConverter> CLASS = Class<TypeConverter>(null, PackageNames.DATA);

  /// {@template jetleaf_type_converter_can_convert_to_column}
  /// Reports whether this converter can serialize values of [attributeType]
  /// into a database column or document value.
  ///
  /// The registry calls this before [toColumn] to pick the first converter in
  /// its priority list that claims the type. A converter that returns `true`
  /// must be able to handle every non-null value of that type without
  /// surprising the caller.
  ///
  /// ### Parameters
  /// - [attributeType]: the declared Dart type of the entity field.
  ///
  /// ### Returns
  /// `true` when [toColumn] supports [attributeType]; otherwise `false`.
  ///
  /// ### See Also
  /// - [canConvertFromColumn]
  /// - [toColumn]
  /// {@endtemplate}
  bool canConvertToColumn(Type attributeType);

  /// {@template jetleaf_type_converter_can_convert_from_column}
  /// Reports whether this converter can deserialize a database column or
  /// document value into [attributeType].
  ///
  /// The registry calls this before [fromColumn] when rebuilding an entity
  /// field from a row. The check is separate from [canConvertToColumn] because
  /// some converters are deliberately one-directional.
  ///
  /// ### Parameters
  /// - [attributeType]: the declared Dart type the value should become.
  ///
  /// ### Returns
  /// `true` when [fromColumn] supports [attributeType]; otherwise `false`.
  ///
  /// ### See Also
  /// - [canConvertToColumn]
  /// - [fromColumn]
  /// {@endtemplate}
  bool canConvertFromColumn(Type attributeType);

  /// {@template jetleaf_type_converter_to_column}
  /// Converts an entity attribute [value] into its database representation.
  ///
  /// Callers first confirm support with [canConvertToColumn] for the field's
  /// declared type. The returned object must be something the target driver
  /// can bind as a column or document value.
  ///
  /// ### Parameters
  /// - [value]: the attribute value; may be `null`.
  ///
  /// ### Returns
  /// The database representation, or `null` when [value] is `null`.
  ///
  /// ### See Also
  /// - [fromColumn]
  /// {@endtemplate}
  Object? toColumn(Object? value);

  /// {@template jetleaf_type_converter_from_column}
  /// Converts a database column or document [value] into the target
  /// [attributeType].
  ///
  /// Callers first confirm support with [canConvertFromColumn]. Implementations
  /// usually return an instance of [attributeType], or `null` when the stored
  /// value is `null`.
  ///
  /// ### Parameters
  /// - [value]: the stored value; may be `null`.
  /// - [attributeType]: the declared Dart type of the destination field.
  ///
  /// ### Returns
  /// The reconstructed attribute value, or `null` for a `null` input.
  ///
  /// ### See Also
  /// - [toColumn]
  /// {@endtemplate}
  Object? fromColumn(Object? value, Type attributeType);
}

/// {@template jetleaf_base_type_converter}
/// Skeletal [TypeConverter] for symmetric converters that handle the same
/// [Type] in both directions.
///
/// Subclasses implement [canConvertToColumn] and the two conversion methods;
/// [canConvertFromColumn] is provided here as an alias of
/// [canConvertToColumn], so a converter that reads and writes the same type
/// only states that type once. Equality is derived from the runtime type, so
/// two instances of the same converter class compare equal.
///
/// ### Contract and invariants
/// - Subclasses must stay immutable; the built-in converters are `const`.
/// - Override [canConvertFromColumn] when the two directions differ.
///
/// ### See Also
/// - [TypeConverter]
/// {@endtemplate}
abstract class BaseTypeConverter with EqualsAndHashCode implements TypeConverter {
  /// {@template jetleaf_base_type_converter_constructor}
  /// Creates a constant, stateless converter.
  ///
  /// The constructor takes no arguments and stores no state; it exists so
  /// subclasses can be `const` and shared freely.
  ///
  /// ### See Also
  /// - [BaseTypeConverter]
  /// {@endtemplate}
  const BaseTypeConverter();

  @override
  bool canConvertToColumn(Type attributeType);

  @override
  bool canConvertFromColumn(Type attributeType) => canConvertToColumn(attributeType);

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}