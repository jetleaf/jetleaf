import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/key_derivators/api.dart';
import 'package:pointycastle/key_derivators/scrypt.dart';

import '../core/password_encoder.dart';

/// {@template scrypt_password_encoder}
/// [PasswordEncoder] implementation using scrypt (RFC 7914).
///
/// Produced and verified hashes use a PHC-style string:
/// `$scrypt$ln=<log2 N>,r=<block size>,p=<parallelism>$<salt>$<hash>`.
/// The cost parameters travel with the hash, so each password keeps the
/// settings it was created with.
///
/// - A fresh cryptographically random salt is generated for every [encode].
/// - Stored parameters and lengths are bounded before derivation. [maxCost],
///   [maxBlockSize], [maxParallelism] and [maxMemoryBytes] cap the work a
///   hostile stored hash can request.
/// - Verification uses a constant-time comparison through [constantTimeEquals].
/// - The asynchronous variants run on another isolate via [Isolate.run].
///
/// The defaults (`N = 2^17`, `r = 8`, `p = 1`) follow the OWASP scrypt
/// recommendation. They are deliberately expensive; pass lower values in tests.
///
/// ### Example
/// ```dart
/// final encoder = SCryptPasswordEncoder(cost: 1024);
/// final hash = await encoder.encodeAsync('correct horse');
/// assert(encoder.matches('correct horse', hash));
/// ```
///
/// ### See also
/// - [PasswordEncoder] — the contract being implemented.
/// - `Argon2idPasswordEncoder` and `Pbkdf2PasswordEncoder` for other
///   memory-hard options.
/// {@endtemplate}
class SCryptPasswordEncoder implements PasswordEncoder {
  /// CPU and memory cost `N`. Must be a power of two and at least `2`.
  ///
  /// Defaults to `2^17`, the OWASP recommendation with [blockSize] `8`.
  final int cost;

  /// Block size `r`. Defaults to `8`.
  final int blockSize;

  /// Parallelisation factor `p`. Defaults to `1`.
  final int parallelism;

  /// Salt length in bytes. Defaults to `16`.
  final int saltLength;

  /// Derived key length in bytes. Defaults to `32`.
  final int hashLength;

  /// Upper bound accepted from a stored hash for [cost]. Defaults to `2^20`.
  final int maxCost;

  /// Upper bound accepted from a stored hash for [blockSize]. Defaults to `32`.
  final int maxBlockSize;

  /// Upper bound accepted from a stored hash for [parallelism]. Defaults to
  /// `16`.
  final int maxParallelism;

  /// Upper bound on `128 * N * r` bytes for a stored hash. Defaults to 1 GiB.
  final int maxMemoryBytes;

  final Random _random = Random.secure();

  /// {@macro scrypt_password_encoder}
  ///
  /// Throws [IllegalArgumentException] when a parameter is below its minimum,
  /// [cost] is not a power of two, or the configured work exceeds the accepted
  /// maxima.
  SCryptPasswordEncoder({
    this.cost = 1 << 17,
    this.blockSize = 8,
    this.parallelism = 1,
    this.saltLength = 16,
    this.hashLength = 32,
    this.maxCost = 1 << 20,
    this.maxBlockSize = 32,
    this.maxParallelism = 16,
    this.maxMemoryBytes = 1 << 30,
  }) {
    if (cost < 2 || (cost & (cost - 1)) != 0) {
      throw IllegalArgumentException('cost: Must be a power of two and at least 2 (got $cost)');
    }
    if (blockSize < 1) {
      throw IllegalArgumentException('blockSize: Must be at least 1 (got $blockSize)');
    }
    if (parallelism < 1) {
      throw IllegalArgumentException('parallelism: Must be at least 1 (got $parallelism)');
    }
    if (saltLength < 8) {
      throw IllegalArgumentException('saltLength: Must be at least 8 bytes (got $saltLength)');
    }
    if (hashLength < 16) {
      throw IllegalArgumentException('hashLength: Must be at least 16 bytes (got $hashLength)');
    }
    if (cost > maxCost || blockSize > maxBlockSize || parallelism > maxParallelism) {
      throw IllegalArgumentException('Configured scrypt parameters exceed the accepted bounds');
    }
    if (memoryCost(cost, blockSize) > maxMemoryBytes) {
      throw IllegalArgumentException('Configured scrypt memory exceeds maxMemoryBytes');
    }
    if (!_fitsDerivator(cost, blockSize)) {
      throw IllegalArgumentException('Configured scrypt cost is too large for the block size');
    }
  }

  /// Memory required by scrypt for [cost] and [blockSize], in bytes.
  ///
  /// scrypt allocates `128 * N * r` bytes for its scratch buffer. The value is
  /// used to reject a stored hash before any allocation happens.
  ///
  /// ### Parameters
  /// - [cost]: the `N` parameter.
  /// - [blockSize]: the `r` parameter.
  ///
  /// ### Returns
  /// The number of bytes the derivation would allocate.
  static int memoryCost(int cost, int blockSize) => 128 * cost * blockSize;

  @override
  String encode(String rawPassword) {
    final salt = _randomBytes(saltLength);
    final hash = _derive(
      utf8.encode(rawPassword),
      salt,
      cost: cost,
      blockSize: blockSize,
      parallelism: parallelism,
      hashLength: hashLength,
    );
    return '\$scrypt\$ln=${_log2(cost)},r=$blockSize,p=$parallelism\$${_encodeNoPad(salt)}\$${_encodeNoPad(hash)}';
  }

  @override
  bool matches(String rawPassword, String encodedPassword) {
    final parts = encodedPassword.split('\$');
    if (parts.length != 5 || parts[0].isNotEmpty || parts[1] != 'scrypt') {
      return false;
    }

    int? logCost;
    int? block;
    int? lanes;
    for (final param in parts[2].split(',')) {
      final kv = param.split('=');
      if (kv.length != 2) return false;
      final value = int.tryParse(kv[1]);
      if (value == null) return false;
      switch (kv[0]) {
        case 'ln':
          logCost = value;
        case 'r':
          block = value;
        case 'p':
          lanes = value;
        default:
          return false;
      }
    }
    if (logCost == null || block == null || lanes == null) {
      return false;
    }
    if (logCost < 1 || logCost > 30) {
      return false;
    }

    try {
      final salt = _decodeNoPad(parts[3]);
      final expected = _decodeNoPad(parts[4]);
      final cost = 1 << logCost;
      if (!_withinBounds(cost, block, lanes, salt.length, expected.length)) {
        return false;
      }
      final actual = _derive(
        utf8.encode(rawPassword),
        salt,
        cost: cost,
        blockSize: block,
        parallelism: lanes,
        hashLength: expected.length,
      );
      return constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String> encodeAsync(String rawPassword) => Isolate.run(() {
    return _copy().encode(rawPassword);
  });

  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) => Isolate.run(() {
    return _copy().matches(rawPassword, encodedPassword);
  });

  @override
  bool upgradeEncoding(String encodedPassword) => false;

  /// Creates an encoder with the same configuration, suitable for sending to
  /// another isolate.
  ///
  /// ### Returns
  /// A new [SCryptPasswordEncoder] carrying every configured value.
  SCryptPasswordEncoder _copy() => SCryptPasswordEncoder(
        cost: cost,
        blockSize: blockSize,
        parallelism: parallelism,
        saltLength: saltLength,
        hashLength: hashLength,
        maxCost: maxCost,
        maxBlockSize: maxBlockSize,
        maxParallelism: maxParallelism,
        maxMemoryBytes: maxMemoryBytes,
      );

  /// Checks stored parameters and lengths against the configured maxima.
  ///
  /// ### Parameters
  /// - [cost]: stored `N`.
  /// - [blockSize]: stored `r`.
  /// - [parallelism]: stored `p`.
  /// - [saltLength]: decoded salt length in bytes.
  /// - [hashLength]: decoded hash length in bytes.
  ///
  /// ### Returns
  /// `true` when every value is positive and within its bound, including the
  /// total memory.
  bool _withinBounds(int cost, int blockSize, int parallelism, int saltLength, int hashLength) =>
      cost >= 2 &&
      cost <= maxCost &&
      blockSize >= 1 &&
      blockSize <= maxBlockSize &&
      parallelism >= 1 &&
      parallelism <= maxParallelism &&
      memoryCost(cost, blockSize) <= maxMemoryBytes &&
      _fitsDerivator(cost, blockSize) &&
      saltLength >= 8 &&
      saltLength <= 1024 &&
      hashLength >= 1 &&
      hashLength <= 1024;

  /// Checks the cost against the 31-bit integer range used by the derivation.
  ///
  /// ### Parameters
  /// - [cost]: the `N` parameter.
  /// - [blockSize]: the `r` parameter.
  ///
  /// ### Returns
  /// `true` when `N` fits in the signed 31-bit arithmetic of the underlying
  /// implementation for this block size.
  static bool _fitsDerivator(int cost, int blockSize) =>
      cost <= 0x7fffffff ~/ 128 ~/ blockSize;

  /// Runs the scrypt derivation.
  ///
  /// ### Parameters
  /// - [passwordBytes]: the UTF-8 encoded password.
  /// - [salt]: the salt to mix into the derivation.
  /// - [cost]: the `N` parameter.
  /// - [blockSize]: the `r` parameter.
  /// - [parallelism]: the `p` parameter.
  /// - [hashLength]: desired output length in bytes.
  ///
  /// ### Returns
  /// The derived key bytes.
  Uint8List _derive(
    Uint8List passwordBytes,
    Uint8List salt, {
    required int cost,
    required int blockSize,
    required int parallelism,
    required int hashLength,
  }) {
    final derivator = Scrypt()
      ..init(ScryptParameters(cost, blockSize, parallelism, hashLength, salt));
    try {
      return derivator.process(passwordBytes);
    } catch (error) {
      throw IllegalArgumentException('Invalid scrypt parameters: $error');
    }
  }

  /// Returns the base-2 logarithm of a power of two.
  ///
  /// ### Parameters
  /// - [value]: a positive power of two.
  ///
  /// ### Returns
  /// `log2(value)`.
  static int _log2(int value) {
    var log = 0;
    var remaining = value;
    while (remaining > 1) {
      remaining >>= 1;
      log++;
    }
    return log;
  }

  /// Fills a new byte array from [Random.secure].
  ///
  /// ### Parameters
  /// - [length]: number of bytes to generate.
  ///
  /// ### Returns
  /// A cryptographically random byte array.
  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }

  /// Encodes bytes as unpadded base64.
  ///
  /// ### Parameters
  /// - [bytes]: the bytes to encode.
  ///
  /// ### Returns
  /// A base64 string with all `=` padding removed.
  static String _encodeNoPad(Uint8List bytes) => base64Encode(bytes).replaceAll('=', '');

  /// Decodes an unpadded base64 segment.
  ///
  /// ### Parameters
  /// - [input]: the base64 text without padding.
  ///
  /// ### Returns
  /// The decoded bytes.
  static Uint8List _decodeNoPad(String input) {
    final mod = input.length % 4;
    final padded = mod == 0 ? input : input + ('=' * (4 - mod));
    return base64Decode(padded);
  }
}
