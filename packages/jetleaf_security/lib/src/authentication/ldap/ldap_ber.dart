import 'dart:convert';
import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './ldap_exception.dart';

/// {@template ldap_ber_element}
/// One decoded BER element from an LDAP message.
///
/// LDAP is encoded with a subset of BER: a tag byte, a definite length and the
/// content. When the constructed bit (`0x20`) is set, [children] holds the
/// recursively decoded elements; otherwise it is empty and [value] is the raw
/// primitive content.
///
/// ### Contract and invariants
/// - [tag] is the complete identifier octet, for example `0x30` for a
///   SEQUENCE, `0x61` for a bind response or `0x04` for an OCTET STRING.
/// - [value] is the content octets, without tag and length.
/// - [children] is unmodifiable.
/// - [obtainIntegerValue] and [obtainStringValue] are decoding helpers; they do not change
///   the stored bytes.
///
/// ### See Also
/// - [LdapBerReader] — produces elements.
/// - [LdapBerWriter] — produces the bytes they are decoded from.
/// {@endtemplate}
final class LdapBerElement with EqualsAndHashCode {
  /// Complete identifier octet.
  final int tag;

  /// Content octets.
  final Uint8List value;

  /// Decoded children for a constructed element.
  final List<LdapBerElement> children;

  /// {@macro ldap_ber_element}
  ///
  /// ### Parameters
  /// - [tag] — the identifier octet.
  /// - [value] — the content octets.
  /// - [children] — decoded children for constructed elements.
  LdapBerElement({
    required this.tag,
    required this.value,
    List<LdapBerElement> children = const [],
  }) : children = List.unmodifiable(children);

  /// Whether the constructed bit is set.
  bool isConstructed() => (tag & 0x20) != 0;

  /// Whether this element is a primitive encoding.
  bool isPrimitive() => !isConstructed();

  /// Decodes the content as a signed big-endian integer.
  ///
  /// ### Returns
  /// The integer value, or `0` for an empty content.
  int obtainIntegerValue() {
    if (value.isEmpty) return 0;
    var result = (value[0] & 0x80) != 0 ? -1 : 0;
    for (final byte in value) {
      result = (result << 8) | byte;
    }
    return result;
  }

  /// Decodes the content as UTF-8 text, replacing malformed bytes.
  String obtainStringValue() => utf8.decode(value, allowMalformed: true);

  /// Decodes the content as a boolean per BER (`0` is false, anything else is
  /// true).
  bool obtainBooleanValue() => value.any((byte) => byte != 0);

  @override
  List<Object?> equalizedProperties() => [runtimeType, tag, value, children];
}

/// {@template ldap_ber_reader}
/// Decodes BER elements from LDAP messages.
///
/// The reader walks one buffer and exposes [readElement] until [hasMore()] is
/// false. [frameLength] is a static helper for stream transports that must know
/// how many bytes a complete LDAP message needs before they can decode it.
///
/// ### Contract and invariants
/// - Every structural problem throws [LdapProtocolException]; no Dart core
///   error escapes.
/// - Reading does not modify the input bytes.
///
/// ### Example
/// ```dart
/// final element = LdapBerReader(messageBytes).readElement();
/// ```
///
/// ### See Also
/// - [LdapBerElement] — the decoded value.
/// {@endtemplate}
final class LdapBerReader {
  /// Largest message frame accepted by [frameLength], 16 MiB.
  ///
  /// LDAP requests and responses are small; refusing a larger declared length
  /// prevents a hostile peer from making the client allocate an unbounded
  /// buffer from a four-byte header.
  static const int MAX_FRAME_LENGTH = 16 * 1024 * 1024;

  final Uint8List _bytes;
  int _offset = 0;

  /// {@macro ldap_ber_reader}
  ///
  /// ### Parameters
  /// - [bytes] — the encoded message; copied so later mutation of the caller's
  ///   list cannot change the reader.
  LdapBerReader(List<int> bytes) : _bytes = Uint8List.fromList(bytes);

  /// Whether another complete element starts at the current position.
  bool hasMore() => _offset < _bytes.length;

  /// {@template ldap_ber_reader.read_element}
  /// Decodes the next element and advances the reader.
  ///
  /// ### Returns
  /// The decoded element with children when it is constructed.
  ///
  /// ### Throws
  /// [LdapProtocolException] when the remaining bytes are not a complete
  /// element.
  /// {@endtemplate}
  LdapBerElement readElement() {
    if (!hasMore()) {
      throw LdapProtocolException('Unexpected end of BER data');
    }
    final tag = _bytes[_offset++];
    final length = _readLength();
    if (_offset + length > _bytes.length) {
      throw LdapProtocolException(
        'BER element declares $length content bytes but only '
        '${_bytes.length - _offset} remain',
      );
    }
    final value = Uint8List.sublistView(_bytes, _offset, _offset + length);
    _offset += length;
    return LdapBerElement(
      tag: tag,
      value: value,
      children: (tag & 0x20) != 0 ? _readChildren(value) : const [],
    );
  }

  /// Decodes the content of a constructed element into children.
  static List<LdapBerElement> _readChildren(Uint8List content) {
    final reader = LdapBerReader(content);
    final children = <LdapBerElement>[];
    while (reader.hasMore()) {
      children.add(reader.readElement());
    }
    return children;
  }

  /// Reads a definite length, rejecting the indefinite form.
  int _readLength() {
    if (!hasMore()) {
      throw LdapProtocolException('BER element is missing its length');
    }
    final first = _bytes[_offset++];
    if (first & 0x80 == 0) {
      return first;
    }
    final count = first & 0x7F;
    if (count == 0) {
      throw LdapProtocolException(
        'Indefinite BER lengths are not valid in LDAP',
      );
    }
    if (count > 4) {
      throw LdapProtocolException(
        'BER length uses $count bytes, more than the supported 4',
      );
    }
    var length = 0;
    for (var i = 0; i < count; i++) {
      if (!hasMore()) {
        throw LdapProtocolException('BER length is truncated');
      }
      length = (length << 8) | _bytes[_offset++];
    }
    return length;
  }

  /// {@template ldap_ber_reader.frame_length}
  /// Returns the total byte length of the message starting at [buffer], or
  /// `null` while the header is incomplete.
  ///
  /// A stream transport accumulates bytes and calls this until it returns a
  /// length it can satisfy. The value includes the tag and length octets.
  ///
  /// ### Parameters
  /// - [buffer] — bytes received so far, starting at a message boundary.
  ///
  /// ### Returns
  /// The complete frame length, or `null` when more bytes are needed.
  ///
  /// ### Throws
  /// [LdapProtocolException] for an indefinite length or a frame larger than
  /// [MAX_FRAME_LENGTH].
  /// {@endtemplate}
  static int? frameLength(List<int> buffer) {
    if (buffer.length < 2) return null;
    final first = buffer[1];
    if (first & 0x80 == 0) {
      final total = 2 + first;
      _checkFrame(total);
      return total;
    }
    final count = first & 0x7F;
    if (count == 0) {
      throw LdapProtocolException(
        'Indefinite BER lengths are not valid in LDAP',
      );
    }
    if (count > 4) {
      throw LdapProtocolException(
        'BER length uses $count bytes, more than the supported 4',
      );
    }
    if (buffer.length < 2 + count) return null;
    var length = 0;
    for (var i = 0; i < count; i++) {
      length = (length << 8) | buffer[2 + i];
    }
    final total = 2 + count + length;
    _checkFrame(total);
    return total;
  }

  static void _checkFrame(int total) {
    if (total > MAX_FRAME_LENGTH) {
      throw LdapProtocolException(
        'LDAP frame of $total bytes exceeds the $MAX_FRAME_LENGTH byte limit',
      );
    }
  }
}

/// {@template ldap_ber_writer}
/// Encodes BER elements for LDAP requests.
///
/// The writer grows an internal buffer. Methods for the LDAP types (`integer`,
/// `octet string`, `enumerated`, `boolean`) and for nesting (`sequence`,
/// `set`, application- and context-specific tags) cover what an LDAP client
/// needs. A nested block is written by a callback that receives a fresh writer.
///
/// ### Contract and invariants
/// - Lengths use the short form below 128 bytes and the minimal long form above.
/// - Integer encoding is minimal two's complement.
/// - Every method appends; nothing is overwritten.
///
/// ### Example
/// ```dart
/// final writer = LdapBerWriter();
/// writer.writeSequence((message) {
///   message.writeInteger(1);
///   message.writeOctetString('dc=example,dc=com');
/// });
/// final bytes = writer.toBytes();
/// ```
///
/// ### See Also
/// - [LdapBerReader] — the decoder.
/// {@endtemplate}
final class LdapBerWriter {
  final BytesBuilder _bytes = BytesBuilder(copy: false);

  /// {@macro ldap_ber_writer}
  LdapBerWriter();

  /// Writes an OCTET STRING from [value].
  void writeOctetString(String value) =>
      writeOctetStringBytes(utf8.encode(value));

  /// Writes an OCTET STRING from raw [value] bytes.
  void writeOctetStringBytes(List<int> value) => _writeTagged(0x04, value);

  /// Writes a NULL.
  void writeNull() => _writeTagged(0x05, const []);

  /// Writes a BOOLEAN.
  void writeBoolean(bool value) => _writeTagged(0x01, [value ? 0xFF : 0x00]);

  /// Writes an INTEGER (tag `0x02`).
  void writeInteger(int value) => _writeTagged(0x02, _integerBytes(value));

  /// Writes an ENUMERATED (tag `0x0A`).
  void writeEnumerated(int value) => _writeTagged(0x0A, _integerBytes(value));

  /// Writes a SEQUENCE (tag `0x30`) whose content is produced by [body].
  void writeSequence(void Function(LdapBerWriter writer) body) =>
      _writeTagged(0x30, _capture(body));

  /// Writes a SET (tag `0x31`) whose content is produced by [body].
  void writeSet(void Function(LdapBerWriter writer) body) =>
      _writeTagged(0x31, _capture(body));

  /// Writes a constructed application-tagged element [number] whose content is
  /// produced by [body].
  void writeApplication(int number, void Function(LdapBerWriter writer) body) =>
      _writeTagged(0x60 | number, _capture(body));

  /// Writes a primitive application-tagged element [number].
  void writeApplicationPrimitive(int number, List<int> content) =>
      _writeTagged(0x40 | number, content);

  /// Writes a constructed context-specific element [number] whose content is
  /// produced by [body].
  void writeContext(int number, void Function(LdapBerWriter writer) body) =>
      _writeTagged(0xA0 | number, _capture(body));

  /// Writes a primitive context-specific element [number].
  void writeContextPrimitive(int number, List<int> content) =>
      _writeTagged(0x80 | number, content);

  /// Returns everything written so far.
  Uint8List toBytes() => _bytes.toBytes();

  /// Runs [body] on a child writer and returns its encoded bytes.
  static List<int> _capture(void Function(LdapBerWriter writer) body) {
    final child = LdapBerWriter();
    body(child);
    return child.toBytes();
  }

  /// Appends one complete tag-length-value element.
  void _writeTagged(int tag, List<int> content) {
    _bytes.addByte(tag);
    _writeLength(content.length);
    _bytes.add(content);
  }

  /// Appends a definite length in minimal form.
  void _writeLength(int length) {
    if (length < 0x80) {
      _bytes.addByte(length);
      return;
    }
    final octets = <int>[];
    var remaining = length;
    while (remaining > 0) {
      octets.insert(0, remaining & 0xFF);
      remaining >>= 8;
    }
    _bytes.addByte(0x80 | octets.length);
    _bytes.add(octets);
  }

  /// Encodes [value] as minimal two's complement.
  static List<int> _integerBytes(int value) {
    if (value == 0) return const [0];
    final octets = <int>[];
    var remaining = value;
    while (remaining != 0 && remaining != -1) {
      octets.insert(0, remaining & 0xFF);
      remaining >>= 8;
    }
    if (octets.isEmpty) {
      octets.add(value < 0 ? 0xFF : 0);
    }
    if (value > 0 && (octets.first & 0x80) != 0) {
      octets.insert(0, 0);
    } else if (value < 0 && (octets.first & 0x80) == 0) {
      octets.insert(0, 0xFF);
    }
    return octets;
  }
}
