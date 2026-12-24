import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:pointycastle/api.dart';
import 'package:pointycastle/asymmetric/api.dart';
import 'package:pointycastle/asymmetric/rsa.dart';
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/gcm.dart';
import 'package:pointycastle/digests/sha256.dart';

import '../../core/shared/exceptions.dart';

/// {@template jwe_crypto}
/// In-house primitives for compact JWE: RSAES-OAEP, AES key wrap, and
/// AES-GCM.
///
/// Everything here is built on PointyCastle primitives plus the padding and
/// wrapping schemes from their specifications:
///
/// - **RSAES-OAEP** follows RFC 8017 with SHA-256 and MGF1-SHA-256. The
///   PointyCastle `OAEPEncoding` implements the older OAEP v2.0 layout that is
///   not interoperable with RFC 7518, so the EME-OAEP encoding is applied here
///   around the raw `RSAEngine` primitive instead.
/// - **AES key wrap** follows RFC 3394 around the AES block cipher.
/// - **AES-GCM** uses the PointyCastle GCM mode, which authenticates the
///   ciphertext and the additional data before returning any plaintext.
///
/// Decryption methods fail closed with [BadCredentialsException] on any
/// tampering, never returning partial plaintext.
/// {@endtemplate}
abstract final class JweCrypto {
  /// The RFC 3394 default initial value for AES key wrap.
  static const List<int> _KEY_WRAP_IV = [0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6];

  /// {@macro jwe_crypto}
  const JweCrypto._();

  /// Returns [length] bytes from the platform secure random source.
  static Uint8List randomBytes(int length) {
    final source = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => source.nextInt(256)),
    );
  }

  /// Computes SHA-256 over [data].
  static Uint8List _sha256(List<int> data) =>
      SHA256Digest().process(Uint8List.fromList(data));

  /// MGF1 mask generation with SHA-256 (RFC 8017 B.2.1).
  static Uint8List _mgf1(List<int> seed, int length) {
    final output = Uint8List(length);
    final digest = SHA256Digest();
    var counter = 0;
    var offset = 0;
    while (offset < length) {
      digest.reset();
      digest.update(Uint8List.fromList(seed), 0, seed.length);
      digest.update(Uint8List.fromList([
        (counter >> 24) & 0xff,
        (counter >> 16) & 0xff,
        (counter >> 8) & 0xff,
        counter & 0xff,
      ]), 0, 4);
      final block = Uint8List(digest.digestSize);
      digest.doFinal(block, 0);
      final take = (length - offset) < block.length ? length - offset : block.length;
      output.setRange(offset, offset + take, block);
      offset += take;
      counter++;
    }
    return output;
  }

  /// XORs [left] with [right] into a new buffer.
  static Uint8List _xor(List<int> left, List<int> right) {
    final output = Uint8List(left.length);
    for (var i = 0; i < left.length; i++) {
      output[i] = left[i] ^ right[i];
    }
    return output;
  }

  /// Compares two byte lists without an early exit.
  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  /// Bytes needed to represent the modulus [n].
  static int _modulusLength(BigInt n) => (n.bitLength + 7) ~/ 8;

  /// Rejects an RSA modulus smaller than 2048 bits.
  static void _checkRsaModulus(BigInt n) {
    if (n.bitLength < 2048) {
      throw IllegalArgumentException('n: RSA modulus must be at least 2048 bits');
    }
  }

  /// Left-pads [value] with zero bytes to exactly [length].
  static Uint8List _leftPad(List<int> value, int length) {
    if (value.length >= length) return Uint8List.fromList(value);
    final output = Uint8List(length);
    output.setRange(length - value.length, length, value);
    return output;
  }

  /// EME-OAEP encodes [message] for a modulus of [modulusLength] bytes.
  static Uint8List _oaepEncode(List<int> message, int modulusLength) {
    const hashLength = 32;
    final maxMessage = modulusLength - 2 * hashLength - 2;
    if (message.length > maxMessage) {
      throw IllegalArgumentException('message: Too long for the RSA-OAEP-256 key');
    }
    final labelHash = _sha256(const []);
    final padding = Uint8List(maxMessage - message.length);
    final dataBlock = Uint8List.fromList([
      ...labelHash,
      ...padding,
      0x01,
      ...message,
    ]);
    final seed = randomBytes(hashLength);
    final dataMask = _mgf1(seed, modulusLength - hashLength - 1);
    final maskedData = _xor(dataBlock, dataMask);
    final seedMask = _mgf1(maskedData, hashLength);
    final maskedSeed = _xor(seed, seedMask);
    return Uint8List.fromList([0x00, ...maskedSeed, ...maskedData]);
  }

  /// EME-OAEP decodes [encoded], throwing a generic credentials failure on any
  /// structural or padding error.
  static Uint8List _oaepDecode(List<int> encoded) {
    const hashLength = 32;
    if (encoded.length < 2 * hashLength + 2 || encoded.first != 0) {
      throw BadCredentialsException('Invalid JWE encrypted key');
    }
    final maskedSeed = encoded.sublist(1, 1 + hashLength);
    final maskedData = encoded.sublist(1 + hashLength);
    final seedMask = _mgf1(maskedData, hashLength);
    final seed = _xor(maskedSeed, seedMask);
    final dataMask = _mgf1(seed, maskedData.length);
    final dataBlock = _xor(maskedData, dataMask);

    final labelHash = _sha256(const []);
    var valid = _constantTimeEquals(dataBlock.sublist(0, hashLength), labelHash);
    var index = hashLength;
    while (index < dataBlock.length && dataBlock[index] == 0) {
      index++;
    }
    if (index >= dataBlock.length || dataBlock[index] != 0x01) {
      valid = false;
    }
    if (!valid) {
      throw BadCredentialsException('Invalid JWE encrypted key');
    }
    return Uint8List.fromList(dataBlock.sublist(index + 1));
  }

  /// {@template jwe_crypto.rsa_oaep_encrypt}
  /// Encrypts [message] with RSAES-OAEP-256 using the public key (`n`, `e`).
  ///
  /// ### Parameters
  /// - [n] and [e] — the RSA public modulus and exponent.
  /// - [message] — the content encryption key to protect.
  ///
  /// ### Returns
  /// The ciphertext, exactly as long as the modulus.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the modulus is smaller than 2048 bits or
  /// [message] is too long for the key.
  /// {@endtemplate}
  static Uint8List rsaOaepEncrypt({
    required BigInt n,
    required BigInt e,
    required List<int> message,
  }) {
    _checkRsaModulus(n);
    final modulusLength = _modulusLength(n);
    final encoded = _oaepEncode(message, modulusLength);
    final engine = RSAEngine()
      ..init(true, PublicKeyParameter<RSAPublicKey>(RSAPublicKey(n, e)));
    try {
      return Uint8List.fromList(engine.process(Uint8List.fromList(encoded)));
    } on IllegalArgumentException {
      rethrow;
    } catch (error) {
      throw IllegalArgumentException('message: RSA-OAEP encryption failed: $error');
    }
  }

  /// {@template jwe_crypto.rsa_oaep_decrypt}
  /// Decrypts [ciphertext] with RSAES-OAEP-256 using the private key.
  ///
  /// Every failure — a wrong key, a malformed ciphertext, or bad padding —
  /// produces the same [BadCredentialsException] so the error cannot be used as
  /// a padding oracle.
  ///
  /// ### Parameters
  /// - [n], [d], [p], [q] — the RSA private components.
  /// - [ciphertext] — the encrypted-key segment.
  ///
  /// ### Returns
  /// The recovered content encryption key bytes.
  ///
  /// ### Throws
  /// [BadCredentialsException] when decryption or padding validation fails.
  /// {@endtemplate}
  static Uint8List rsaOaepDecrypt({
    required BigInt n,
    required BigInt d,
    required BigInt p,
    required BigInt q,
    required List<int> ciphertext,
  }) {
    final modulusLength = _modulusLength(n);
    if (ciphertext.length != modulusLength) {
      throw BadCredentialsException('Invalid JWE encrypted key');
    }
    try {
      final engine = RSAEngine()
        ..init(false, PrivateKeyParameter<RSAPrivateKey>(RSAPrivateKey(n, d, p, q)));
      final decrypted = engine.process(Uint8List.fromList(ciphertext));
      return _oaepDecode(_leftPad(decrypted, modulusLength));
    } on BadCredentialsException {
      rethrow;
    } catch (_) {
      throw BadCredentialsException('Invalid JWE encrypted key');
    }
  }

  /// {@template jwe_crypto.aes_key_wrap}
  /// Wraps [key] with [kek] using AES key wrap (RFC 3394).
  ///
  /// ### Parameters
  /// - [kek] — a 16-, 24-, or 32-byte key-encryption key.
  /// - [key] — the key material, a multiple of 8 bytes and at least 16 bytes.
  ///
  /// ### Returns
  /// The wrapped key, 8 bytes longer than [key].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when either input has an invalid length.
  /// {@endtemplate}
  static Uint8List aesKeyWrap(List<int> kek, List<int> key) {
    _checkKeyWrapInputs(kek, key);
    final cipher = AESEngine()..init(true, KeyParameter(Uint8List.fromList(kek)));
    final blocks = key.length ~/ 8;
    final a = Uint8List.fromList(_KEY_WRAP_IV);
    final r = [
      for (var i = 0; i < blocks; i++)
        Uint8List.fromList(key.sublist(i * 8, i * 8 + 8)),
    ];
    final block = Uint8List(16);
    for (var j = 0; j < 6; j++) {
      for (var i = 0; i < blocks; i++) {
        block.setRange(0, 8, a);
        block.setRange(8, 16, r[i]);
        final b = cipher.process(block);
        var counter = blocks * j + i + 1;
        for (var x = 7; x >= 0; x--) {
          a[x] = b[x] ^ (counter & 0xff);
          counter >>= 8;
        }
        r[i] = Uint8List.fromList(b.sublist(8));
      }
    }
    return Uint8List.fromList([...a, for (final value in r) ...value]);
  }

  /// {@template jwe_crypto.aes_key_unwrap}
  /// Unwraps [wrappedKey] with [kek] using AES key unwrap (RFC 3394).
  ///
  /// The recovered initial value is compared in constant time against the
  /// RFC 3394 default so a wrong key is rejected without leaking how much of
  /// the value matched.
  ///
  /// ### Parameters
  /// - [kek] — a 16-, 24-, or 32-byte key-encryption key.
  /// - [wrappedKey] — the wrapped key, a multiple of 8 bytes and at least 24.
  ///
  /// ### Returns
  /// The unwrapped key.
  ///
  /// ### Throws
  /// [BadCredentialsException] when the integrity check fails, and
  /// [IllegalArgumentException] when an input has an invalid length.
  /// {@endtemplate}
  static Uint8List aesKeyUnwrap(List<int> kek, List<int> wrappedKey) {
    if (kek.length != 16 && kek.length != 24 && kek.length != 32) {
      throw IllegalArgumentException('kek: AES key wrap key must be 16, 24, or 32 bytes');
    }
    if (wrappedKey.length < 24 || wrappedKey.length % 8 != 0) {
      throw BadCredentialsException('Invalid JWE encrypted key');
    }
    final cipher = AESEngine()..init(false, KeyParameter(Uint8List.fromList(kek)));
    final blocks = wrappedKey.length ~/ 8 - 1;
    var a = Uint8List.fromList(wrappedKey.sublist(0, 8));
    final r = [
      for (var i = 0; i < blocks; i++)
        Uint8List.fromList(wrappedKey.sublist(8 + i * 8, 16 + i * 8)),
    ];
    final block = Uint8List(16);
    for (var j = 5; j >= 0; j--) {
      for (var i = blocks - 1; i >= 0; i--) {
        var counter = blocks * j + i + 1;
        for (var x = 7; x >= 0; x--) {
          block[x] = a[x] ^ (counter & 0xff);
          counter >>= 8;
        }
        block.setRange(8, 16, r[i]);
        final b = cipher.process(block);
        a = Uint8List.fromList(b.sublist(0, 8));
        r[i] = Uint8List.fromList(b.sublist(8));
      }
    }
    if (!_constantTimeEquals(a, _KEY_WRAP_IV)) {
      throw BadCredentialsException('Invalid JWE encrypted key');
    }
    return Uint8List.fromList([for (final value in r) ...value]);
  }

  /// Validates the lengths shared by [aesKeyWrap] inputs.
  static void _checkKeyWrapInputs(List<int> kek, List<int> key) {
    if (kek.length != 16 && kek.length != 24 && kek.length != 32) {
      throw IllegalArgumentException('kek: AES key wrap key must be 16, 24, or 32 bytes');
    }
    if (key.length < 16 || key.length % 8 != 0) {
      throw IllegalArgumentException('key: AES key wrap input must be a multiple of 8 bytes and at least 16');
    }
  }

  /// {@template jwe_crypto.encrypt_gcm}
  /// Encrypts [plaintext] with AES-GCM.
  ///
  /// ### Parameters
  /// - [cek] — the content encryption key; its length selects AES-128/192/256.
  /// - [iv] — the 96-bit initialization vector, unique per key.
  /// - [aad] — additional authenticated data, the ASCII protected header.
  /// - [plaintext] — the data to encrypt.
  ///
  /// ### Returns
  /// A record of the ciphertext and the 16-byte authentication tag.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [cek] or [iv] has an invalid length.
  /// {@endtemplate}
  static ({Uint8List ciphertext, Uint8List tag}) encryptGcm({
    required List<int> cek,
    required List<int> iv,
    required List<int> aad,
    required List<int> plaintext,
  }) {
    _checkGcmInputs(cek, iv);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(
          KeyParameter(Uint8List.fromList(cek)),
          128,
          Uint8List.fromList(iv),
          Uint8List.fromList(aad),
        ),
      );
    final output = cipher.process(Uint8List.fromList(plaintext));
    return (
      ciphertext: Uint8List.fromList(output.sublist(0, output.length - 16)),
      tag: Uint8List.fromList(output.sublist(output.length - 16)),
    );
  }

  /// {@template jwe_crypto.decrypt_gcm}
  /// Decrypts and authenticates AES-GCM output.
  ///
  /// The tag is checked by the GCM mode before any plaintext is returned; a
  /// mismatch throws the same [BadCredentialsException] as any other failure.
  ///
  /// ### Parameters
  /// - [cek] — the content encryption key.
  /// - [iv] — the initialization vector from the token.
  /// - [aad] — the ASCII protected header.
  /// - [ciphertext] and [tag] — the encrypted content and its tag.
  ///
  /// ### Returns
  /// The authenticated plaintext.
  ///
  /// ### Throws
  /// [BadCredentialsException] when authentication fails, and
  /// [IllegalArgumentException] when [cek] or [iv] has an invalid length.
  /// {@endtemplate}
  static Uint8List decryptGcm({
    required List<int> cek,
    required List<int> iv,
    required List<int> aad,
    required List<int> ciphertext,
    required List<int> tag,
  }) {
    _checkGcmInputs(cek, iv);
    if (tag.length != 16) {
      throw BadCredentialsException('Invalid JWE authentication tag');
    }
    try {
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(
            KeyParameter(Uint8List.fromList(cek)),
            128,
            Uint8List.fromList(iv),
            Uint8List.fromList(aad),
          ),
        );
      return Uint8List.fromList(
        cipher.process(Uint8List.fromList([...ciphertext, ...tag])),
      );
    } catch (_) {
      throw BadCredentialsException('Invalid JWE authentication tag');
    }
  }

  /// Validates the AES-GCM key and nonce lengths.
  static void _checkGcmInputs(List<int> cek, List<int> iv) {
    if (cek.length != 16 && cek.length != 24 && cek.length != 32) {
      throw IllegalArgumentException('cek: AES-GCM key must be 16, 24, or 32 bytes');
    }
    if (iv.length != 12) {
      throw IllegalArgumentException('iv: AES-GCM nonce must be 12 bytes');
    }
  }
}
