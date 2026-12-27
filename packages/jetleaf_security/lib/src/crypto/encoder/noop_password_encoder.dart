import 'dart:convert';

import '../core/password_encoder.dart';

/// {@template noop_password_encoder}
/// [PasswordEncoder] that stores the password verbatim.
///
/// This encoder performs no hashing. It exists for two reasons only:
///
/// - to verify legacy stores that were written before hashing was introduced,
///   so they can be migrated to a real algorithm;
/// - to satisfy tests and development fixtures that do not need real hashing.
///
/// It must never be used to protect real credentials. A stored value is the
/// password itself, so any read of the database is a full credential leak.
/// [matches] still compares in constant time to avoid adding a timing oracle on
/// top of an already insecure format.
///
/// ### Example
/// ```dart
/// final encoder = const NoOpPasswordEncoder();
/// assert(encoder.matches('secret', encoder.encode('secret')));
/// ```
///
/// ### See also
/// - [PasswordEncoder] — the contract being implemented.
/// - `DelegatingPasswordEncoder` — usually selects this encoder by the `noop`
///   id for legacy rows.
/// {@endtemplate}
final class NoOpPasswordEncoder implements PasswordEncoder {
  /// {@macro noop_password_encoder}
  const NoOpPasswordEncoder();

  @override
  String encode(String rawPassword) => rawPassword;

  @override
  bool matches(String rawPassword, String encodedPassword) =>
      constantTimeEquals(utf8.encode(rawPassword), utf8.encode(encodedPassword));

  @override
  Future<String> encodeAsync(String rawPassword) async => encode(rawPassword);

  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) async =>
      matches(rawPassword, encodedPassword);

  @override
  bool upgradeEncoding(String encodedPassword) => false;
}
