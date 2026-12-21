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
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_convert_annotation}
/// Declares a **field-level** `TypeConverter` for one entity attribute.
///
/// The converter named by [converter] is resolved when the column metadata is
/// built and is preferred over any converter registered in the global
/// `TypeConverterRegistry` for that field. This makes the override local: other
/// fields of the same Dart type keep using the registry's converter.
///
/// ### Usage Example
/// ```dart
/// final class UpperCaseConverter implements TypeConverter {
///   const UpperCaseConverter();
///
///   @override
///   bool canConvertToColumn(Type attributeType) => attributeType == String;
///
///   @override
///   bool canConvertFromColumn(Type attributeType) => attributeType == String;
///
///   @override
///   Object? toColumn(Object? value) => value?.toString().toUpperCase();
///
///   @override
///   Object? fromColumn(Object? value, Type attributeType) => value?.toString().toLowerCase();
/// }
///
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @Convert(converter: ClassType<UpperCaseConverter>())
///   String? handle;
///
///   User();
/// }
/// ```
///
/// ### Design Notes
/// - The converter class must implement `TypeConverter` and expose a public
///   no-argument constructor; it is instantiated reflectively.
/// - The override applies in both directions (`toColumn` and `fromColumn`).
///
/// ### See Also
/// - [Enumerated]
/// - [Temporal]
/// - [Lob]
/// {@endtemplate}
@Target({TargetKind.field})
final class Convert extends ReflectableAnnotation with EqualsAndHashCode {
  /// Reflective [Class] handle for [Convert].
  static final Class<Convert> CLASS = Class<Convert>(null, PackageNames.DATA);

  /// The converter implementation to use for the annotated field.
  final ClassType<Object> converter;

  /// {@macro jetleaf_convert_annotation}
  const Convert({required this.converter});

  @override
  Type get annotationType => Convert;

  @override
  List<Object?> equalizedProperties() => [converter];
}

/// {@template jetleaf_enum_type}
/// How an enum attribute is stored in its column.
///
/// | Value | Stored representation |
/// |-------|-----------------------|
/// | [ordinal] | The zero-based declaration index as an integer |
/// | [name] | The constant's Dart name as a string |
///
/// ### See Also
/// - [Enumerated]
/// {@endtemplate}
enum EnumType {
  /// Store the enum's zero-based declaration index.
  ordinal,

  /// Store the enum constant's name.
  name,
}

/// {@template jetleaf_enumerated_annotation}
/// Declares how an enum field is persisted.
///
/// Without this annotation the global enum converter decides the
/// representation (it writes the constant name). With it, the column metadata
/// records the requested [value] and the mapping layer converts accordingly:
/// [EnumType.ordinal] writes `enum.index` and reads it back by position, while
/// [EnumType.name] writes and reads the constant name.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class Product {
///   @Id()
///   int? id;
///
///   @Enumerated(EnumType.name)
///   Status? status;
///
///   Product();
/// }
/// ```
///
/// ### See Also
/// - [EnumType]
/// - [Convert]
/// {@endtemplate}
@Target({TargetKind.field})
final class Enumerated extends ReflectableAnnotation with EqualsAndHashCode {
  /// Reflective [Class] handle for [Enumerated].
  static final Class<Enumerated> CLASS = Class<Enumerated>(null, PackageNames.DATA);

  /// The storage representation; [EnumType.ordinal] by default.
  final EnumType value;

  /// {@macro jetleaf_enumerated_annotation}
  const Enumerated([this.value = EnumType.ordinal]);

  @override
  Type get annotationType => Enumerated;

  @override
  List<Object?> equalizedProperties() => [value];
}

/// {@template jetleaf_temporal_type}
/// Which portion of a [DateTime] attribute is significant.
///
/// | Value | Meaning |
/// |-------|---------|
/// | [date] | Calendar date only |
/// | [time] | Time of day only |
/// | [timestamp] | Full date and time |
///
/// ### See Also
/// - [Temporal]
/// {@endtemplate}
enum TemporalType {
  /// Keep only the calendar date.
  date,

  /// Keep only the time of day.
  time,

  /// Keep the full date and time.
  timestamp,
}

/// {@template jetleaf_temporal_annotation}
/// Declares which portion of a [DateTime] field is persisted.
///
/// The chosen [value] is recorded on the column metadata so dialects and
/// converters can map the field to a `DATE`, `TIME` or `TIMESTAMP` column. The
/// default is [TemporalType.timestamp], which preserves the full instant.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class Event {
///   @Id()
///   String? id;
///
///   @Temporal(TemporalType.date)
///   DateTime? day;
///
///   Event();
/// }
/// ```
///
/// ### See Also
/// - [TemporalType]
/// - [Convert]
/// {@endtemplate}
@Target({TargetKind.field})
final class Temporal extends ReflectableAnnotation with EqualsAndHashCode {
  /// Reflective [Class] handle for [Temporal].
  static final Class<Temporal> CLASS = Class<Temporal>(null, PackageNames.DATA);

  /// The significant portion of the date-time value.
  final TemporalType value;

  /// {@macro jetleaf_temporal_annotation}
  const Temporal([this.value = TemporalType.timestamp]);

  @override
  Type get annotationType => Temporal;

  @override
  List<Object?> equalizedProperties() => [value];
}

/// {@template jetleaf_lob_annotation}
/// Marks a field as a **large object** (`LOB`) column.
///
/// The flag is recorded on the column metadata so a SQL dialect can choose a
/// `TEXT`, `BLOB` or `CLOB` type instead of a length-bounded one. It does not
/// change how the value is converted: strings and byte lists pass through the
/// ordinary converter chain.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class DocumentRecord {
///   @Id()
///   String? id;
///
///   @Lob()
///   String? body;
///
///   DocumentRecord();
/// }
/// ```
///
/// ### See Also
/// - [Convert]
/// {@endtemplate}
@Target({TargetKind.field})
final class Lob extends ReflectableAnnotation with EqualsAndHashCode {
  /// Reflective [Class] handle for [Lob].
  static final Class<Lob> CLASS = Class<Lob>(null, PackageNames.DATA);

  /// {@macro jetleaf_lob_annotation}
  const Lob();

  @override
  Type get annotationType => Lob;

  @override
  List<Object?> equalizedProperties() => [Lob];
}
