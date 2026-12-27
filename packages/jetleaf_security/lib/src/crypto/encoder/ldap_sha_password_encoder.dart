import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/password_encoder.dart';

/// {@template ldap_sha_password_encoder}
/// [PasswordEncoder] compatible with the LDAP `{SHA}` scheme (RFC 2307).
///
/// The stored value is `{SHA}` followed by the base64 encoding of the SHA-1
/// digest of the UTF-8 password. The prefix is part of the LDAP wire format, so
/// [encode] always writes it and [matches] accepts values with or without it.
///
/// SHA-1 without a salt is not suitable for new passwords. Use this encoder to
/// verify directory-managed credentials or legacy rows, then upgrade them to
/// `Argon2idPasswordEncoder`.
///
/// ### Example
/// ```dart
/// final encoder = LdapShaPasswordEncoder();
/// final hash = encoder.encode('secret'); // {SHA}...
/// assert(encoder.matches('secret', hash));
/// ```
///
/// ### See also
/// - [PasswordEncoder] — the contract being implemented.
/// - `DelegatingPasswordEncoder` — dispatches the `ldap-sha` id to this encoder.
/// {@endtemplate}
final class LdapShaPasswordEncoder implements PasswordEncoder {
  /// Prefix required by the LDAP `{SHA}` scheme.
  static const String _PREFIX = '{SHA}';

  /// {@macro ldap_sha_password_encoder}
  const LdapShaPasswordEncoder();

  @override
  String encode(String rawPassword) =>
      '$_PREFIX${base64Encode(sha1.convert(utf8.encode(rawPassword)).bytes)}';

  @override
  bool matches(String rawPassword, String encodedPassword) {
    final stored = encodedPassword.startsWith(_PREFIX)
        ? encodedPassword.substring(_PREFIX.length)
        : encodedPassword;

    final List<int> expected;
    try {
      expected = base64Decode(stored);
    } on FormatException {
      return false;
    }

    final actual = sha1.convert(utf8.encode(rawPassword)).bytes;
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
