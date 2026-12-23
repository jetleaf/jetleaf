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

import 'dart:convert' show base64Decode, base64Encode;
import 'dart:typed_data' show Uint8List;

import 'package:googleapis/firestore/v1.dart' show ArrayValue, MapValue, Value;
import 'package:jetleaf_core/lang.dart';

/// {@template firestore_field_codec}
/// Converts between plain Dart field maps and Firestore document values.
///
/// Firestore does not store JSON documents: every field is a tagged [Value]
/// such as `stringValue`, `integerValue` or `mapValue`, and a document is a
/// map of field name to value. Jetleaf Data, like the document-store
/// `DatabaseClient` contract, works with plain `Map<String, Object?>` values.
/// This codec converts between the two representations for callers that still
/// deal in the `googleapis` Firestore protobuf types; the Admin SDK transport
/// in this package does its own conversion and does not use it.
///
/// ### Supported values
/// | Dart value | Firestore value |
/// | --- | --- |
/// | `null` | `nullValue` |
/// | `bool` | `booleanValue` |
/// | `int` | `integerValue` (decimal string) |
/// | `double` | `doubleValue` |
/// | `String` | `stringValue` |
/// | `DateTime` | `timestampValue` (RFC 3339, UTC) |
/// | `Uint8List` | `bytesValue` (base64) |
/// | `List` | `arrayValue` |
/// | `Map<String, Object?>` | `mapValue` |
///
/// Nested lists and maps are converted recursively. Decoding is the inverse
/// and preserves the UTC instant of a timestamp; the original local time zone
/// is not stored by Firestore and therefore not restored.
///
/// ### Contract and invariants
/// - Encoding a value and decoding the result yields an equal value for every
///   supported type, except that a `DateTime` comes back as UTC and bytes come
///   back as [Uint8List].
/// - Unsupported types (for example a `Duration` or a custom object) and maps
///   with non-string keys are rejected with [IllegalArgumentException]; a
///   `TypeError` never escapes.
/// - A [Value] carrying more than one tagged field is rejected, because it is
///   ambiguous.
///
/// ### Example
/// ```dart
/// const codec = FirestoreFieldCodec();
/// final fields = codec.encodeFields({'name': 'Ada', 'age': 36});
/// final decoded = codec.decodeFields(fields); // {'name': 'Ada', 'age': 36}
/// ```
///
/// ### See Also
/// - `Value`
/// {@endtemplate}
final class FirestoreFieldCodec {
  /// {@template firestore_field_codec_constructor}
  /// Creates a stateless codec.
  ///
  /// The codec keeps no state; a single `const` instance can be shared by all
  /// transports and tests.
  /// {@endtemplate}
  const FirestoreFieldCodec();

  /// {@template firestore_field_codec_encode_fields}
  /// Converts a Jetleaf field map into Firestore document fields.
  ///
  /// Each entry becomes a [Value] through [encodeValue]; the key is used
  /// verbatim as the Firestore field path segment.
  ///
  /// ### Parameters
  /// - [fields]: the document fields to encode.
  ///
  /// ### Returns
  /// A new map of field name to [Value].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when a key is empty or a value is not
  /// supported.
  /// {@endtemplate}
  Map<String, Value> encodeFields(Map<String, Object?> fields) {
    final result = <String, Value>{};
    for (final entry in fields.entries) {
      if (entry.key.isEmpty) {
        throw IllegalArgumentException('Firestore field names must not be empty.');
      }
      result[entry.key] = encodeValue(entry.value);
    }
    return result;
  }

  /// {@template firestore_field_codec_decode_fields}
  /// Converts Firestore document fields into a Jetleaf field map.
  ///
  /// It is the inverse of [encodeFields], used after `get`, `create`, `patch`
  /// and `runQuery` responses.
  ///
  /// ### Parameters
  /// - [fields]: the document fields returned by Firestore.
  ///
  /// ### Returns
  /// A new map of field name to plain Dart value.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when a value uses an unsupported Firestore
  /// representation.
  /// {@endtemplate}
  Map<String, Object?> decodeFields(Map<String, Value> fields) => {
    for (final entry in fields.entries) entry.key: decodeValue(entry.value),
  };

  /// {@template firestore_field_codec_encode_value}
  /// Encodes one Dart value as a Firestore [Value].
  ///
  /// The mapping is the one documented on [FirestoreFieldCodec]. Integers are
  /// written as decimal strings because Firestore's JSON representation keeps
  /// them as strings to avoid the precision loss of JSON numbers; doubles stay
  /// numbers. Timestamps are normalized with `toUtc()` before formatting.
  ///
  /// ### Parameters
  /// - [value]: the value to encode.
  ///
  /// ### Returns
  /// A [Value] with exactly one tagged field set.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for an unsupported runtime type or a map with
  /// a non-string key.
  /// {@endtemplate}
  Value encodeValue(Object? value) {
    if (value == null) {
      return Value(nullValue: 'NULL_VALUE');
    }
    if (value is bool) {
      return Value(booleanValue: value);
    }
    if (value is int) {
      return Value(integerValue: '$value');
    }
    if (value is double) {
      return Value(doubleValue: value);
    }
    if (value is String) {
      return Value(stringValue: value);
    }
    if (value is DateTime) {
      return Value(timestampValue: value.toUtc().toIso8601String());
    }
    if (value is Uint8List) {
      return Value(bytesValue: base64Encode(value));
    }
    if (value is List) {
      return Value(
        arrayValue: ArrayValue(
          values: [for (final element in value) encodeValue(element)],
        ),
      );
    }
    if (value is Map) {
      final fields = <String, Value>{};
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is! String) {
          throw IllegalArgumentException('Firestore map keys must be strings, got ${key.runtimeType}.');
        }
        fields[key] = encodeValue(entry.value);
      }
      return Value(mapValue: MapValue(fields: fields));
    }
    throw IllegalArgumentException(
      'Cannot encode a value of type ${value.runtimeType} as a Firestore '
      'field; supported types are null, bool, int, double, String, DateTime, '
      'Uint8List, List and Map<String, Object?>.',
    );
  }

  /// {@template firestore_field_codec_decode_value}
  /// Decodes one Firestore [Value] into a plain Dart value.
  ///
  /// The tagged field determines the result: `integerValue` is parsed to an
  /// `int`, `doubleValue` stays a `double`, `timestampValue` becomes a UTC
  /// `DateTime`, `bytesValue` becomes a [Uint8List] and `nullValue` becomes
  /// `null`. `referenceValue` is returned as its document path string, because
  /// the codec has no transport to resolve it.
  ///
  /// ### Parameters
  /// - [value]: the Firestore value.
  ///
  /// ### Returns
  /// The decoded value, or `null` for `nullValue`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the value is empty, carries several
  /// tagged fields, has an unparsable number or timestamp, or uses an
  /// unsupported representation such as `functionValue`.
  /// {@endtemplate}
  Object? decodeValue(Value value) {
    final present = _presentFields(value);
    if (present.isEmpty) {
      throw IllegalArgumentException('A Firestore value must carry exactly one tagged field, got none.');
    }
    if (present.length > 1) {
      throw IllegalArgumentException(
        'A Firestore value must carry exactly one tagged field, got '
        '${present.join(', ')}.',
      );
    }

    switch (present.single) {
      case 'nullValue':
        return null;
      case 'booleanValue':
        return value.booleanValue;
      case 'integerValue':
        final raw = value.integerValue!;
        return int.tryParse(raw) ?? (throw IllegalArgumentException('The Firestore integerValue "$raw" is not a Dart int.'));
      case 'doubleValue':
        return value.doubleValue;
      case 'stringValue':
        return value.stringValue;
      case 'timestampValue':
        final raw = value.timestampValue!;
        final parsed = DateTime.tryParse(raw);
        if (parsed == null) {
          throw IllegalArgumentException('The Firestore timestampValue "$raw" is not an RFC 3339 instant.');
        }
        return parsed.toUtc();
      case 'bytesValue':
        final raw = value.bytesValue!;
        try {
          return Uint8List.fromList(base64Decode(raw.replaceAll('-', '+').replaceAll('_', '/')));
        } on FormatException catch (error) {
          throw IllegalArgumentException('The Firestore bytesValue is not valid base64: ${error.message}');
        }
      case 'referenceValue':
        return value.referenceValue;
      case 'arrayValue':
        return [
          for (final element in value.arrayValue?.values ?? const <Value>[])
            decodeValue(element),
        ];
      case 'mapValue':
        final fields = value.mapValue?.fields ?? const <String, Value>{};
        return {
          for (final entry in fields.entries)
            entry.key: decodeValue(entry.value),
        };
      default:
        throw IllegalArgumentException('Unsupported Firestore value representation: ${present.single}.');
    }
  }

  /// Lists the tagged fields that are set on [value].
  ///
  /// `Value` is a plain mutable object with one nullable property per tag, so
  /// "set" means "non-null". `nullValue` is special: its wire format is the
  /// string `NULL_VALUE`, and a null property would mean "not set", which is
  /// why the generated class always writes `NULL_VALUE` when the key exists.
  static List<String> _presentFields(Value value) {
    final present = <String>[];
    if (value.arrayValue != null) present.add('arrayValue');
    if (value.booleanValue != null) present.add('booleanValue');
    if (value.bytesValue != null) present.add('bytesValue');
    if (value.doubleValue != null) present.add('doubleValue');
    if (value.fieldReferenceValue != null) present.add('fieldReferenceValue');
    if (value.functionValue != null) present.add('functionValue');
    if (value.geoPointValue != null) present.add('geoPointValue');
    if (value.integerValue != null) present.add('integerValue');
    if (value.mapValue != null) present.add('mapValue');
    if (value.nullValue != null) present.add('nullValue');
    if (value.pipelineValue != null) present.add('pipelineValue');
    if (value.referenceValue != null) present.add('referenceValue');
    if (value.stringValue != null) present.add('stringValue');
    if (value.timestampValue != null) present.add('timestampValue');
    if (value.variableReferenceValue != null) {
      present.add('variableReferenceValue');
    }
    return present;
  }
}
