import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/key_derivators/api.dart';
import 'package:pointycastle/key_derivators/pbkdf2.dart';
import 'package:pointycastle/macs/hmac.dart';

import '../core/password_encoder.dart';

/// {@template pbkdf2_hash_format}
/// Wire format used by [Pbkdf2PasswordEncoder] when writing new hashes.
///
/// Verification always accepts both formats, so a store can be migrated in
/// either direction without losing the ability to check old hashes.
/// {@endtemplate}
enum Pbkdf2HashFormat {
  /// `$pbkdf2-sha256$<iterations>$<salt_b64>$<hash_b64>`.
  ///
  /// The iteration count travels with the hash, which lets one encoder verify
  /// hashes produced with different costs. This is the default.
  modular,

  /// `<salt_hex><hash_hex>` with no separators or parameters.
  ///
  /// This is the format used by other PBKDF2 implementations in the wider
  /// ecosystem, so it is the option to choose when reading an existing store
  /// that was not written by this package. The iteration count and salt length
  /// are not stored; verification uses the values configured on the encoder.
  springHex,
}

/// {@template pbkdf2_password_encoder}
/// [PasswordEncoder] implementation using PBKDF2 with HMAC-SHA256.
///
/// By default produced strings have the form
/// `$pbkdf2-sha256$<iterations>$<salt_b64>$<hash_b64>`; [format] can select the
/// alternative `<salt_hex><hash_hex>` layout. The iteration count and salt are
/// stored alongside the hash in the default format, so each password can keep
/// the parameters it was created with.
///
/// - A fresh cryptographically random salt is generated for every [encode].
/// - [matches] bounds the iteration count, salt length and derived-key length
///   read from a stored hash before deriving, and compares results in constant
///   time.
/// - [secret] is an optional pepper appended to the password before derivation.
///   It must come from configuration or a key store, never from the password
///   database.
/// - The asynchronous variants run on another isolate via [Isolate.run].
///
/// ### Example
/// ```dart
/// final encoder = Pbkdf2PasswordEncoder(iterations: 600000);
/// final hash = await encoder.encodeAsync('correct horse');
/// assert(encoder.matches('correct horse', hash));
/// ```
///
/// ### See also
/// - [PasswordEncoder] — the contract being implemented.
/// - [Pbkdf2HashFormat] — the available wire formats.
/// - [constantTimeEquals] — the comparison used during verification.
/// {@endtemplate}
class Pbkdf2PasswordEncoder implements PasswordEncoder {
  /// Number of PBKDF2 iterations. Defaults to 600000, the current OWASP
  /// recommendation for PBKDF2-HMAC-SHA256.
  final int iterations;

  /// Derived key length in bytes. Defaults to 32 (256 bits).
  final int hashLength;

  /// Salt length in bytes. Defaults to 16.
  final int saltLength;

  /// Upper bound accepted from a stored hash for iterations.
  final int maxIterations;

  /// Upper bound accepted from a stored hash for the derived-key length.
  ///
  /// Defaults to 1024 bytes. A stored hash that asks for a longer key is
  /// rejected before any derivation, so a hostile record cannot force an
  /// unbounded number of PBKDF2 blocks.
  final int maxHashLength;

  /// Upper bound accepted from a stored hash for the salt length.
  ///
  /// Defaults to 1024 bytes.
  final int maxSaltLength;

  /// Wire format used by [encode]. Defaults to [Pbkdf2HashFormat.modular].
  final Pbkdf2HashFormat format;

  /// Optional pepper appended to the password before derivation.
  ///
  /// `null` by default, which means no pepper. When set, the same value must be
  /// supplied to verify a hash that was created with it.
  final String? secret;

  final Random _random = Random.secure();

  /// {@macro pbkdf2_password_encoder}
  ///
  /// Throws [IllegalArgumentException] when a length is below its minimum,
  /// when a configured value exceeds its bound, or when [iterations] exceeds
  /// [maxIterations].
  Pbkdf2PasswordEncoder({
    this.iterations = 600000,
    this.hashLength = 32,
    this.saltLength = 16,
    this.maxIterations = 10000000,
    this.maxHashLength = 1024,
    this.maxSaltLength = 1024,
    this.format = Pbkdf2HashFormat.modular,
    this.secret,
  }) {
    if (iterations < 1) {
      throw IllegalArgumentException('iterations: Must be at least 1 (got $iterations)');
    }
    if (hashLength < 16) {
      throw IllegalArgumentException('hashLength: Must be at least 16 (got $hashLength)');
    }
    if (saltLength < 8) {
      throw IllegalArgumentException('saltLength: Must be at least 8 (got $saltLength)');
    }
    if (maxHashLength < hashLength) {
      throw IllegalArgumentException('maxHashLength: Must be at least hashLength (got $maxHashLength)');
    }
    if (maxSaltLength < saltLength) {
      throw IllegalArgumentException('maxSaltLength: Must be at least saltLength (got $maxSaltLength)');
    }
    if (iterations > maxIterations) {
      throw IllegalArgumentException('iterations: Exceeds maxIterations (got $iterations)');
    }
  }

  /// {@template pbkdf2_password_encoder_encode}
  /// Encodes a password into a PBKDF2 hash string.
  ///
  /// ### Parameters
  /// - [rawPassword]: the plaintext password to protect.
  ///
  /// ### Returns
  /// A string in the format selected by [format], containing a fresh salt and
  /// the derived hash.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  @override
  String encode(String rawPassword) {
    final salt = _randomBytes(saltLength);
    final hash = _derive(
      _passwordBytes(rawPassword),
      salt,
      iterations: iterations,
      hashLength: hashLength,
    );

    return switch (format) {
      Pbkdf2HashFormat.modular =>
        '\$pbkdf2-sha256\$$iterations\$${_encodeNoPad(salt)}\$${_encodeNoPad(hash)}',
      Pbkdf2HashFormat.springHex => '${_encodeHex(salt)}${_encodeHex(hash)}',
    };
  }

  /// {@template pbkdf2_password_encoder_matches}
  /// Verifies a plaintext password against a stored PBKDF2 hash.
  ///
  /// Both wire formats are accepted: a value starting with `$pbkdf2-sha256$`
  /// is parsed as the default format, anything else is parsed as
  /// [Pbkdf2HashFormat.springHex]. The stored iteration count, salt length and
  /// derived-key length are bounded by [maxIterations], [maxSaltLength] and
  /// [maxHashLength] before derivation.
  ///
  /// ### Parameters
  /// - [rawPassword]: the plaintext candidate.
  /// - [encodedPassword]: a previously stored hash string.
  ///
  /// ### Returns
  /// `false` for malformed input or parameters above the configured maxima;
  /// otherwise whether the candidate derives to the stored hash in constant
  /// time.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  @override
  bool matches(String rawPassword, String encodedPassword) {
    if (encodedPassword.startsWith('\$pbkdf2-sha256\$')) {
      return _matchesModular(rawPassword, encodedPassword);
    }
    return _matchesSpringHex(rawPassword, encodedPassword);
  }

  /// {@template pbkdf2_password_encoder_upgrade_encoding}
  /// Reports whether a stored hash uses fewer iterations than this encoder.
  ///
  /// ### Parameters
  /// - [encodedPassword]: the stored hash string.
  ///
  /// ### Returns
  /// `true` for malformed default-format hashes and hashes with a lower
  /// iteration count. Always `false` for the parameter-less
  /// [Pbkdf2HashFormat.springHex] format, because the stored iteration count
  /// cannot be recovered from the hash.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  @override
  bool upgradeEncoding(String encodedPassword) {
    final parts = encodedPassword.split('\$');
    if (parts.length != 5 || parts[1] != 'pbkdf2-sha256') {
      return false;
    }
    final iter = int.tryParse(parts[2]);
    return iter == null || iter < iterations;
  }

  /// {@template pbkdf2_password_encoder_encode_async}
  /// Encodes a password on a background isolate.
  ///
  /// ### Parameters
  /// - [rawPassword]: the plaintext password to protect.
  ///
  /// ### Returns
  /// The same hash format produced by [encode].
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  @override
  Future<String> encodeAsync(String rawPassword) => Isolate.run(() {
    return _copy().encode(rawPassword);
  });

  /// {@template pbkdf2_password_encoder_matches_async}
  /// Verifies a password on a background isolate.
  ///
  /// The isolate runs with an exact copy of this encoder's configuration, so
  /// the result is always identical to [matches].
  ///
  /// ### Parameters
  /// - [rawPassword]: the plaintext candidate.
  /// - [encodedPassword]: a previously stored hash string.
  ///
  /// ### Returns
  /// Whether the candidate matches, computed by [matches] on the isolate.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) => Isolate.run(() {
    return _copy().matches(rawPassword, encodedPassword);
  });

  /// {@template pbkdf2_password_encoder_copy}
  /// Creates an encoder with the same configuration, suitable for sending to
  /// another isolate.
  ///
  /// ### Returns
  /// A new [Pbkdf2PasswordEncoder] carrying every configured value.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  Pbkdf2PasswordEncoder _copy() => Pbkdf2PasswordEncoder(
        iterations: iterations,
        hashLength: hashLength,
        saltLength: saltLength,
        maxIterations: maxIterations,
        maxHashLength: maxHashLength,
        maxSaltLength: maxSaltLength,
        format: format,
        secret: secret,
      );

  /// {@template pbkdf2_password_encoder_matches_modular}
  /// Verifies a hash in the `$pbkdf2-sha256$...` format.
  ///
  /// ### Parameters
  /// - [rawPassword]: the plaintext candidate.
  /// - [encodedPassword]: the stored hash.
  ///
  /// ### Returns
  /// `true` only when the parameters are within bounds and the derived bytes
  /// equal the stored bytes.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  bool _matchesModular(String rawPassword, String encodedPassword) {
    final parts = encodedPassword.split('\$');
    if (parts.length != 5 || parts[0].isNotEmpty || parts[1] != 'pbkdf2-sha256') {
      return false;
    }
    final iter = int.tryParse(parts[2]);
    if (iter == null || iter < 1 || iter > maxIterations) {
      return false;
    }
    if (parts[3].length > _maxBase64Length(maxSaltLength) ||
        parts[4].length > _maxBase64Length(maxHashLength)) {
      return false;
    }

    try {
      final salt = _decodeNoPad(parts[3]);
      final expected = _decodeNoPad(parts[4]);
      if (!_withinLengthBounds(salt.length, expected.length)) {
        return false;
      }
      final actual = _derive(
        _passwordBytes(rawPassword),
        salt,
        iterations: iter,
        hashLength: expected.length,
      );
      return constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  /// {@template pbkdf2_password_encoder_matches_spring_hex}
  /// Verifies a hash in the parameter-less hexadecimal format.
  ///
  /// The first [saltLength] bytes are read from the leading hex characters and
  /// the remaining hex characters are the expected derived key.
  ///
  /// ### Parameters
  /// - [rawPassword]: the plaintext candidate.
  /// - [encodedPassword]: the stored hash.
  ///
  /// ### Returns
  /// `true` only when the lengths are within bounds and the derived bytes
  /// equal the stored bytes.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  bool _matchesSpringHex(String rawPassword, String encodedPassword) {
    if (encodedPassword.length < (saltLength * 2) + 2) {
      return false;
    }
    if (encodedPassword.length > (maxSaltLength * 2) + (maxHashLength * 2)) {
      return false;
    }
    if (encodedPassword.length.isOdd) {
      return false;
    }

    try {
      final salt = _decodeHex(encodedPassword.substring(0, saltLength * 2));
      final expected = _decodeHex(encodedPassword.substring(saltLength * 2));
      if (!_withinLengthBounds(salt.length, expected.length)) {
        return false;
      }
      final actual = _derive(
        _passwordBytes(rawPassword),
        salt,
        iterations: iterations,
        hashLength: expected.length,
      );
      return constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  /// {@template pbkdf2_password_encoder_within_length_bounds}
  /// Checks decoded salt and hash lengths against the configured maxima.
  ///
  /// ### Parameters
  /// - [saltLength]: decoded salt length in bytes.
  /// - [hashLength]: decoded derived-key length in bytes.
  ///
  /// ### Returns
  /// `true` when the salt is non-empty and at most [maxSaltLength] and the hash
  /// is between 1 byte and [maxHashLength].
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  bool _withinLengthBounds(int saltLength, int hashLength) =>
      saltLength >= 1 &&
      saltLength <= maxSaltLength &&
      hashLength >= 1 &&
      hashLength <= maxHashLength;

  /// {@template pbkdf2_password_encoder_random_bytes}
  /// Fills a new byte array from [Random.secure].
  ///
  /// ### Parameters
  /// - [length]: number of bytes to generate.
  ///
  /// ### Returns
  /// A cryptographically random byte array.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }

  /// {@template pbkdf2_password_encoder_password_bytes}
  /// Encodes the password and appends [secret] when a pepper is configured.
  ///
  /// ### Parameters
  /// - [rawPassword]: the plaintext password.
  ///
  /// ### Returns
  /// The UTF-8 password bytes followed by the UTF-8 pepper bytes.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  Uint8List _passwordBytes(String rawPassword) {
    final raw = utf8.encode(rawPassword);
    final pepper = secret == null ? const <int>[] : utf8.encode(secret!);
    final bytes = Uint8List(raw.length + pepper.length);
    bytes.setRange(0, raw.length, raw);
    bytes.setRange(raw.length, bytes.length, pepper);
    return bytes;
  }

  /// {@template pbkdf2_password_encoder_derive}
  /// Derives key bytes with PBKDF2-HMAC-SHA256.
  ///
  /// ### Parameters
  /// - [passwordBytes]: the UTF-8 encoded password, with any pepper applied.
  /// - [salt]: the salt to mix into the derivation.
  /// - [iterations]: the number of PBKDF2 rounds.
  /// - [hashLength]: desired output length in bytes.
  ///
  /// ### Returns
  /// The derived key bytes.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  Uint8List _derive(
    Uint8List passwordBytes,
    Uint8List salt, {
    required int iterations,
    required int hashLength,
  }) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    derivator.init(Pbkdf2Parameters(salt, iterations, hashLength));
    return derivator.process(passwordBytes);
  }

  /// {@template pbkdf2_password_encoder_max_base64_length}
  /// Returns the longest unpadded base64 text that can encode [byteLength].
  ///
  /// ### Parameters
  /// - [byteLength]: the maximum decoded length.
  ///
  /// ### Returns
  /// The corresponding maximum text length, used to reject hostile values
  /// before decoding them.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  static int _maxBase64Length(int byteLength) => ((byteLength + 2) ~/ 3) * 4;

  /// {@template pbkdf2_password_encoder_encode_no_pad}
  /// Encodes bytes as unpadded base64 for the hash string format.
  ///
  /// ### Parameters
  /// - [bytes]: the bytes to encode.
  ///
  /// ### Returns
  /// A base64 string with all `=` padding characters removed.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  static String _encodeNoPad(Uint8List bytes) => base64Encode(bytes).replaceAll('=', '');

  /// {@template pbkdf2_password_encoder_decode_no_pad}
  /// Decodes an unpadded base64 segment from a hash string.
  ///
  /// ### Parameters
  /// - [input]: the base64 text without padding.
  ///
  /// ### Returns
  /// The decoded bytes.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  static Uint8List _decodeNoPad(String input) {
    final mod = input.length % 4;
    final padded = mod == 0 ? input : input + ('=' * (4 - mod));
    return base64Decode(padded);
  }

  /// {@template pbkdf2_password_encoder_encode_hex}
  /// Encodes bytes as lowercase hexadecimal text.
  ///
  /// ### Parameters
  /// - [bytes]: the bytes to encode.
  ///
  /// ### Returns
  /// Two hex characters per input byte.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  static String _encodeHex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// {@template pbkdf2_password_encoder_decode_hex}
  /// Decodes hexadecimal text into bytes.
  ///
  /// ### Parameters
  /// - [input]: the hex text, which must have an even length.
  ///
  /// ### Returns
  /// The decoded bytes.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the text has an odd length or contains a
  /// character outside `0-9`, `a-f` and `A-F`.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  static Uint8List _decodeHex(String input) {
    if (input.length.isOdd) {
      throw IllegalArgumentException('Hex input must have an even length');
    }
    final bytes = Uint8List(input.length ~/ 2);
    for (var i = 0; i < bytes.length; i++) {
      final high = _hexValue(input.codeUnitAt(i * 2));
      final low = _hexValue(input.codeUnitAt(i * 2 + 1));
      if (high < 0 || low < 0) {
        throw IllegalArgumentException('Invalid hex character');
      }
      bytes[i] = (high << 4) | low;
    }
    return bytes;
  }

  /// {@template pbkdf2_password_encoder_hex_value}
  /// Maps one hex character code to its value.
  ///
  /// ### Parameters
  /// - [code]: the character code.
  ///
  /// ### Returns
  /// The value between `0` and `15`, or `-1` when the character is not hex.
  /// {@endtemplate}
  /// {@macro pbkdf2_password_encoder}
  static int _hexValue(int code) {
    if (code >= 0x30 && code <= 0x39) return code - 0x30;
    if (code >= 0x61 && code <= 0x66) return code - 0x61 + 10;
    if (code >= 0x41 && code <= 0x46) return code - 0x41 + 10;
    return -1;
  }
}
