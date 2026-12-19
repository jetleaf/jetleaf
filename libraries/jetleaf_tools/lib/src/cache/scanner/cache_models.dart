import 'dart:convert';

import 'package:jetleaf_core/lang.dart';

// ====================================================== SUBCLASS ENTRY ===================================================

/// {@template jetleaf_tools_subclass_entry}
/// A single entry in the subclass graph: maps a parent qualified name
/// to its direct children.
///
/// The entry describes one edge set of the runtime type hierarchy. Children
/// include subclasses, interface implementors and mixin users, so a consumer
/// can answer "what types extend or implement this type?" without scanning all
/// declarations again.
///
/// Entries are value objects ([EqualsAndHashCode]) and support three
/// representations: JSON for the runtime manifest, and a compact binary form
/// for the cache.
/// {@endtemplate}
class SubClassEntry with EqualsAndHashCode {
  /// The qualified name of the parent class.
  final String parentQualifiedName;

  /// The qualified names of direct children (subclasses, implementors, mixers).
  final List<String> childQualifiedNames;

  /// {@macro jetleaf_tools_subclass_entry}
  const SubClassEntry({
    required this.parentQualifiedName,
    required this.childQualifiedNames,
  });

  /// Creates a [SubClassEntry] from a JSON map.
  ///
  /// Expects `parentQualifiedName` as a string and `childQualifiedNames` as a
  /// list of strings. Missing or mistyped entries throw, because a corrupt
  /// manifest must not be interpreted silently.
  factory SubClassEntry.fromJson(Map<String, dynamic> json) {
    return SubClassEntry(
      parentQualifiedName: json['parentQualifiedName'] as String,
      childQualifiedNames: (json['childQualifiedNames'] as List<dynamic>).map((e) => e as String).toList(),
    );
  }

  /// Converts this entry to a JSON map.
  Map<String, dynamic> toJson() => {
    'parentQualifiedName': parentQualifiedName,
    'childQualifiedNames': childQualifiedNames,
  };

  /// Serializes this entry to a compact binary format.
  ///
  /// Layout: parent string, one byte for the child count, then each child
  /// string. Strings are length-prefixed UTF-8 (see `_writeString`).
  List<int> serialize() {
    final bytes = <int>[];
    _writeString(bytes, parentQualifiedName);
    bytes.add(childQualifiedNames.length);
    for (final child in childQualifiedNames) {
      _writeString(bytes, child);
    }
    return bytes;
  }

  /// Deserializes a [SubClassEntry] from binary data starting at [offset].
  /// Returns the entry and the new offset.
  ///
  /// The input is trusted: malformed data can throw `RangeError` or
  /// `FormatException`, which cache readers catch.
  static (SubClassEntry, int) deserialize(List<int> data, int offset) {
    final (parentQn, newOffset) = _readString(data, offset);
    final childCount = data[newOffset];
    var currentOffset = newOffset + 1;
    final children = <String>[];
    for (var i = 0; i < childCount; i++) {
      final (child, nextOffset) = _readString(data, currentOffset);
      children.add(child);
      currentOffset = nextOffset;
    }
    return (
      SubClassEntry(parentQualifiedName: parentQn, childQualifiedNames: children),
      currentOffset,
    );
  }

  /// {@macro jetleaf_tools_subclass_entry}
  @override
  List<Object?> equalizedProperties() => [parentQualifiedName, childQualifiedNames];
}

// =================================================== ANNOTATED METHOD ENTRY ================================================

/// {@template jetleaf_tools_annotated_method_entry}
/// A single entry representing a method annotated with a specific annotation.
///
/// The runtime uses it to find methods by annotation without reflecting over
/// every declaration: the class and method are stored as simple names, and
/// [uri] identifies the library that declares the class so the entry can be
/// resolved unambiguously.
///
/// Entries are value objects and support JSON and compact binary forms.
/// {@endtemplate}
class AnnotatedMethodEntry with EqualsAndHashCode {
  /// The simple name of the annotation.
  final String annotationName;

  /// The simple name of the class containing the method.
  final String className;

  /// The simple name of the method.
  final String methodName;

  /// The URI of the library containing the class.
  final String uri;

  /// {@macro jetleaf_tools_annotated_method_entry}
  const AnnotatedMethodEntry({
    required this.annotationName,
    required this.className,
    required this.methodName,
    required this.uri,
  });

  /// Creates an [AnnotatedMethodEntry] from a JSON map.
  ///
  /// Expects string values for `annotationName`, `className`, `methodName` and
  /// `uri`. Missing or mistyped entries throw.
  factory AnnotatedMethodEntry.fromJson(Map<String, dynamic> json) {
    return AnnotatedMethodEntry(
      annotationName: json['annotationName'] as String,
      className: json['className'] as String,
      methodName: json['methodName'] as String,
      uri: json['uri'] as String,
    );
  }

  /// Converts this entry to a JSON map.
  Map<String, dynamic> toJson() => {
    'annotationName': annotationName,
    'className': className,
    'methodName': methodName,
    'uri': uri,
  };

  /// Serializes this entry to a compact binary format.
  ///
  /// Layout: `annotationName`, `className`, `methodName`, `uri`, each as a
  /// length-prefixed UTF-8 string (see `_writeString`).
  List<int> serialize() {
    final bytes = <int>[];
    _writeString(bytes, annotationName);
    _writeString(bytes, className);
    _writeString(bytes, methodName);
    _writeString(bytes, uri);
    return bytes;
  }

  /// Deserializes an [AnnotatedMethodEntry] from binary data starting at [offset].
  ///
  /// Reads the four strings in serialization order and returns the entry plus
  /// the offset immediately after it. Malformed input can throw.
  static (AnnotatedMethodEntry, int) deserialize(List<int> data, int offset) {
    final (annotationName, off1) = _readString(data, offset);
    final (className, off2) = _readString(data, off1);
    final (methodName, off3) = _readString(data, off2);
    final (uri, off4) = _readString(data, off3);
    return (
      AnnotatedMethodEntry(
        annotationName: annotationName,
        className: className,
        methodName: methodName,
        uri: uri,
      ),
      off4,
    );
  }

  /// {@macro jetleaf_tools_annotated_method_entry}
  @override
  List<Object?> equalizedProperties() => [annotationName, className, methodName, uri];
}

// ==================================================== RUNTIME HINT ENTRY ==================================================

/// {@template jetleaf_tools_runtime_hint_entry}
/// A single entry representing a `RuntimeHint` or `RuntimeHintProvider`
/// implementation.
///
/// Runtime hints teach the AOT runtime how to materialize otherwise
/// non-reifiable generic types. [type] records which of the two contracts the
/// class implements so the runtime can treat it as a direct hint or as a
/// provider that produces hints.
///
/// Entries are value objects and support JSON and compact binary forms.
/// {@endtemplate}
class RuntimeHintEntry with EqualsAndHashCode {
  /// The qualified name of the class.
  final String qualifiedName;

  /// The simple name of the class.
  final String name;

  /// The type of hint: `direct` for `RuntimeHint`, `provider` for
  /// `RuntimeHintProvider`.
  final String type;

  /// {@macro jetleaf_tools_runtime_hint_entry}
  const RuntimeHintEntry({
    required this.qualifiedName,
    required this.name,
    required this.type,
  });

  /// Creates a [RuntimeHintEntry] from a JSON map.
  ///
  /// Expects string values for `qualifiedName`, `name` and `type`. Missing or
  /// mistyped entries throw.
  factory RuntimeHintEntry.fromJson(Map<String, dynamic> json) {
    return RuntimeHintEntry(
      qualifiedName: json['qualifiedName'] as String,
      name: json['name'] as String,
      type: json['type'] as String,
    );
  }

  /// Converts this entry to a JSON map.
  Map<String, dynamic> toJson() => {
    'qualifiedName': qualifiedName,
    'name': name,
    'type': type,
  };

  /// Serializes this entry to a compact binary format.
  ///
  /// Layout: `qualifiedName`, `name`, `type`, each as a length-prefixed UTF-8
  /// string (see `_writeString`).
  List<int> serialize() {
    final bytes = <int>[];
    _writeString(bytes, qualifiedName);
    _writeString(bytes, name);
    _writeString(bytes, type);
    return bytes;
  }

  /// Deserializes a [RuntimeHintEntry] from binary data starting at [offset].
  ///
  /// Reads the three strings in serialization order and returns the entry plus
  /// the offset immediately after it. Malformed input can throw.
  static (RuntimeHintEntry, int) deserialize(List<int> data, int offset) {
    final (qualifiedName, off1) = _readString(data, offset);
    final (name, off2) = _readString(data, off1);
    final (type, off3) = _readString(data, off2);
    return (
      RuntimeHintEntry(
        qualifiedName: qualifiedName,
        name: name,
        type: type,
      ),
      off3,
    );
  }

  /// {@macro jetleaf_tools_runtime_hint_entry}
  @override
  List<Object?> equalizedProperties() => [qualifiedName, name, type];
}

// ================================================== HELPER FUNCTIONS =====================================================

/// Writes a length-prefixed UTF-8 string to [bytes].
///
/// The length is encoded big-endian in one byte when it is below 128, and in
/// two bytes otherwise: `0x80 | (length >> 8)` followed by `length & 0xFF`.
/// This supports lengths up to 32767 bytes.
///
/// [bytes] is mutated in place; [value] is UTF-8 encoded.
void _writeString(List<int> bytes, String value) {
  final encoded = utf8.encode(value);
  // Use variable-length encoding for string length
  if (encoded.length < 128) {
    bytes.add(encoded.length);
  } else {
    bytes.add(0x80 | (encoded.length >> 8));
    bytes.add(encoded.length & 0xFF);
  }
  bytes.addAll(encoded);
}

/// Reads a length-prefixed UTF-8 string from [data] starting at [offset].
/// Returns the string and the new offset.
///
/// Decodes the same one/two-byte length scheme as `_writeString`, then UTF-8
/// decodes the payload. The returned offset points immediately after the
/// string.
///
/// The input is trusted: malformed data can throw `RangeError` or
/// `FormatException`, which cache readers are expected to catch.
(String, int) _readString(List<int> data, int offset) {
  final lengthByte = data[offset];
  int stringLength;
  int newOffset;

  if (lengthByte < 128) {
    stringLength = lengthByte;
    newOffset = offset + 1;
  } else {
    stringLength = ((lengthByte & 0x7F) << 8) | data[offset + 1];
    newOffset = offset + 2;
  }

  final bytes = data.sublist(newOffset, newOffset + stringLength);
  return (utf8.decode(bytes), newOffset + stringLength);
}