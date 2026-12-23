import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'dart:convert';
import 'dart:typed_data';

/// {@template jwt_base64_url}
/// Unpadded base64url helpers for compact JWS serialization and JWK members.
///
/// Compact JWT segments and the integer fields of a JWK use the base64url
/// alphabet with all padding removed. This utility keeps that encoding in one
/// place and is implemented entirely with the Dart SDK.
///
/// - **Encoding:** [encode] strips `=` padding; [decode] accepts padded and
///   unpadded input only when it is canonical, rejecting inputs whose trailing
///   bits would re-encode differently.
/// - **Integers:** [encodeInteger] emits the minimal unsigned big-endian
///   representation; [decodeInteger] reads it back without sign handling and
///   rejects redundant leading zero octets.
///
/// ### Example
/// ```dart
/// final segment = JwtBase64Url.encode(utf8.encode('{"alg":"HS256"}'));
/// print(JwtBase64Url.decode(segment)); // the original UTF-8 bytes
/// ```
/// {@endtemplate}
abstract final class JwtBase64Url {
  /// {@macro jwt_base64_url}
  const JwtBase64Url._();

  /// {@template jwt_base64_url.encode}
  /// Encodes [bytes] as unpadded base64url.
  ///
  /// ### Parameters
  /// - [bytes] — raw bytes to encode.
  ///
  /// ### Returns
  /// A base64url string with all `=` padding removed.
  /// {@endtemplate}
  static String encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  /// {@template jwt_base64_url.decode}
  /// Decodes canonical padded or unpadded base64url into bytes.
  ///
  /// The input is validated rather than repaired: padding may only appear at
  /// the end, the length may not leave a single dangling character, and the
  /// trailing bits must be the canonical ones. Re-padding an input such as
  /// `AB` would silently decode to the same byte as `AA`, so the decoded bytes
  /// are re-encoded and compared with the input to reject non-canonical
  /// encodings. This prevents signature comparisons from accepting two
  /// different textual forms of the same token segment.
  ///
  /// ### Parameters
  /// - [input] — a base64url string; padding is optional but must be valid.
  ///
  /// ### Returns
  /// The decoded bytes as a [Uint8List].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [input] is not canonical base64url.
  /// {@endtemplate}
  static Uint8List decode(String input) {
    final firstPadding = input.indexOf('=');
    if (firstPadding != -1 &&
        input.substring(firstPadding).split('').any((char) => char != '=')) {
      throw IllegalArgumentException('input: Padding is only allowed at the end of base64url');
    }
    final unpadded = input.replaceAll(RegExp(r'=+$'), '');
    if (unpadded.length % 4 == 1) {
      throw IllegalArgumentException('input: Invalid base64url length');
    }
    final padded = unpadded.padRight((unpadded.length + 3) ~/ 4 * 4, '=');
    final Uint8List bytes;
    try {
      bytes = base64Url.decode(padded);
    } catch (error) {
      throw IllegalArgumentException('input: Invalid base64url: $error');
    }
    if (encode(bytes) != unpadded) {
      throw IllegalArgumentException('input: Non-canonical base64url');
    }
    return bytes;
  }

  /// {@template jwt_base64_url.encode_integer}
  /// Encodes a non-negative big-endian integer as unpadded base64url.
  ///
  /// The representation is minimal: leading zero bytes are omitted, and the
  /// value zero becomes the empty octet string (the minimum number of octets
  /// needed to represent it), not a single `0x00` byte.
  ///
  /// ### Parameters
  /// - [value] — an unsigned integer; negative values are invalid.
  ///
  /// ### Returns
  /// The JWK-compatible base64url representation of [value].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [value] is negative.
  /// {@endtemplate}
  static String encodeInteger(BigInt value) {
    if (value.sign < 0) throw IllegalArgumentException('value: Must be unsigned (got $value)');
    if (value == BigInt.zero) return encode(const []);
    var hex = value.toRadixString(16);
    if (hex.length.isOdd) hex = '0$hex';
    final bytes = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      bytes.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return encode(bytes);
  }

  /// {@template jwt_base64_url.decode_integer}
  /// Decodes a JWK base64url integer member into a [BigInt].
  ///
  /// JWK integer members must use the minimum number of octets, so a
  /// multi-byte value whose first octet is `0x00` is rejected as non-minimal
  /// unless [rejectLeadingZero] is `false`. This stops a key from being
  /// accepted under two different textual encodings.
  ///
  /// ### Parameters
  /// - [input] — unpadded or padded base64url bytes representing an unsigned
  ///   big-endian integer.
  /// - [rejectLeadingZero] — whether a redundant leading `0x00` octet is an
  ///   error; defaults to `true`.
  ///
  /// ### Returns
  /// The reconstructed non-negative integer.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [input] is not canonical base64url or,
  /// with [rejectLeadingZero], when it carries a redundant leading zero.
  /// {@endtemplate}
  static BigInt decodeInteger(String input, {bool rejectLeadingZero = true}) {
    final bytes = decode(input);
    if (rejectLeadingZero && bytes.length > 1 && bytes.first == 0) {
      throw IllegalArgumentException('input: Integer has a non-minimal leading zero octet');
    }
    return _bytesToInteger(bytes);
  }

  /// Folds big-endian bytes into an unsigned [BigInt], one byte at a time.
  static BigInt _bytesToInteger(List<int> bytes) {
    var value = BigInt.zero;
    for (final byte in bytes) {
      value = (value << 8) | BigInt.from(byte);
    }
    return value;
  }
}