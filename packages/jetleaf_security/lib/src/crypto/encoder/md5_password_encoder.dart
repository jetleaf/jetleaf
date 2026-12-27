import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/password_encoder.dart';

/// {@template md5_password_encoder}
/// [PasswordEncoder] that stores an unsalted MD5 digest as lowercase hex.
///
/// MD5 is cryptographically broken for collision resistance and is far too
/// fast for password hashing. This encoder exists only to verify legacy rows and
/// let them be upgraded; it must not protect new credentials. Prefer
/// `Argon2idPasswordEncoder`.
///
/// Hashes are 32 hexadecimal characters, matching the common `{md5}<hex>`
/// storage convention once the prefix is removed by `DelegatingPasswordEncoder`.
///
/// ### Example
/// ```dart
/// final encoder = Md5PasswordEncoder();
/// final hash = encoder.encode('secret'); // 32 hex characters
/// assert(encoder.matches('secret', hash));
/// ```
///
/// ### See also
/// - [PasswordEncoder] — the contract being implemented.
/// - `Sha256PasswordEncoder` and `LdapShaPasswordEncoder` for other legacy formats.
/// {@endtemplate}
final class Md5PasswordEncoder implements PasswordEncoder {
  /// {@macro md5_password_encoder}
  const Md5PasswordEncoder();

  @override
  String encode(String rawPassword) =>
      md5.convert(utf8.encode(rawPassword)).toString();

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
