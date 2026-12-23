import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/password_encoder.dart';

/// {@template sha256_password_encoder}
/// [PasswordEncoder] that stores an unsalted SHA-256 digest as lowercase hex.
///
/// This is a legacy-compatible encoder for data written by older systems that
/// hashed passwords with a single SHA-256 pass. It is not suitable for new
/// passwords: the lack of a salt lets identical passwords share a hash and
/// precomputed tables work directly. Prefer `Argon2idPasswordEncoder` for new
/// credentials and use this only to verify and then upgrade old rows.
///
/// Hashes are 64 hexadecimal characters, matching the common
/// `{sha256}<hex>` storage convention once the prefix is removed by
/// `DelegatingPasswordEncoder`.
///
/// ### Example
/// ```dart
/// final encoder = Sha256PasswordEncoder();
/// final hash = encoder.encode('secret'); // 64 hex characters
/// assert(encoder.matches('secret', hash));
/// ```
///
/// ### See also
/// - [PasswordEncoder] — the contract being implemented.
/// - `Md5PasswordEncoder` and `LdapShaPasswordEncoder` for other legacy formats.
/// {@endtemplate}
final class Sha256PasswordEncoder implements PasswordEncoder {
  /// {@macro sha256_password_encoder}
  const Sha256PasswordEncoder();

  @override
  String encode(String rawPassword) =>
      sha256.convert(utf8.encode(rawPassword)).toString();

  @override
  bool matches(String rawPassword, String encodedPassword) {
    final actual = utf8.encode(encode(rawPassword));
    final expected = utf8.encode(encodedPassword);
    return constantTimeEquals(actual, expected);
  }

  @override
  Future<String> encodeAsync(String rawPassword) async => encode(rawPassword);

  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) async =>
      matches(rawPassword, encodedPassword);

  @override
  bool upgradeEncoding(String encodedPassword) => false;
}
