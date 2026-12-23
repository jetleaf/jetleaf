import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import '../core/password_encoder.dart';

/// {@template delegating_password_encoder}
/// Encodes with a default [PasswordEncoder] and prefixes stored hashes with an
/// `{id}` so verification can select the algorithm that created them.
///
/// The prefix makes stored hashes self-describing, which allows algorithms and
/// cost parameters to change over time without re-encoding every password at
/// once. New hashes always use [defaultId]; verification dispatches to the
/// encoder registered for the id found in the stored hash.
///
/// - The encoder map is copied into an unmodifiable view at construction.
/// - [defaultId] must be present in [encoders].
/// - An unprefixed hash is rejected unless [defaultPasswordEncoderForMatches]
///   is configured. Accepting it silently with the default encoder would let a
///   legacy hash be checked with the wrong algorithm and lock its owner out.
///
/// ### Example
/// ```dart
/// final encoder = DelegatingPasswordEncoder('argon2id', {
///   'argon2id': Argon2idPasswordEncoder(),
///   'bcrypt': BCryptPasswordEncoder(),
/// });
/// final hash = encoder.encode('secret');
/// print(hash.startsWith('{argon2id}')); // true
/// ```
///
/// ### See also
/// - [PasswordEncoder] — the interface implemented by each delegate.
/// - [constantTimeEquals] — the comparison primitive used by delegates.
/// {@endtemplate}
final class DelegatingPasswordEncoder implements PasswordEncoder {
  /// Id used when encoding new passwords.
  final String defaultId;

  /// Available encoders keyed by id.
  final Map<String, PasswordEncoder> encoders;

  /// Encoder used only for stored hashes that carry no `{id}` prefix.
  ///
  /// `null` by default, which makes [matches] and [matchesAsync] throw for an
  /// unprefixed hash. Set it explicitly when legacy, unprefixed rows must keep
  /// working during a migration.
  final PasswordEncoder? defaultPasswordEncoderForMatches;

  /// Whether an unprefixed hash may be checked with the default encoder.
  ///
  /// Retained for source compatibility. When `true` and
  /// [defaultPasswordEncoderForMatches] is not supplied, the encoder registered
  /// under [defaultId] is used as the fallback. Defaults to `false`.
  final bool allowUnprefixedHashes;

  /// {@macro delegating_password_encoder}
  ///
  /// The [encoders] map must contain [defaultId]; otherwise construction fails.
  DelegatingPasswordEncoder(
    this.defaultId,
    Map<String, PasswordEncoder> encoders, {
    PasswordEncoder? defaultPasswordEncoderForMatches,
    this.allowUnprefixedHashes = false,
  })  : encoders = Map.unmodifiable(encoders),
        defaultPasswordEncoderForMatches = defaultPasswordEncoderForMatches ??
            (allowUnprefixedHashes ? encoders[defaultId] : null) {
    if (!this.encoders.containsKey(defaultId)) {
      throw IllegalArgumentException('defaultId: The default encoder id must be present in encoders (got $defaultId)');
    }
  }

  @override
  String encode(String rawPassword) =>
      '{$defaultId}${encoders[defaultId]!.encode(rawPassword)}';

  @override
  bool matches(String rawPassword, String encodedPassword) {
    final id = _extractId(encodedPassword);
    if (id == null) {
      return _fallbackForMatches().matches(rawPassword, encodedPassword);
    }

    final encoder = encoders[id];
    if (encoder == null) {
      throw IllegalArgumentException('There is no PasswordEncoder mapped for the id "$id"');
    }
    return encoder.matches(rawPassword, _stripPrefix(encodedPassword, id));
  }

  @override
  Future<String> encodeAsync(String rawPassword) async => '{$defaultId}${await encoders[defaultId]!.encodeAsync(rawPassword)}';

  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) async {
    final id = _extractId(encodedPassword);
    if (id == null) {
      return _fallbackForMatches().matchesAsync(rawPassword, encodedPassword);
    }

    final encoder = encoders[id];
    if (encoder == null) {
      throw IllegalArgumentException('There is no PasswordEncoder mapped for the id "$id"');
    }
    return encoder.matchesAsync(rawPassword, _stripPrefix(encodedPassword, id));
  }

  @override
  bool upgradeEncoding(String encodedPassword) {
    final id = _extractId(encodedPassword);
    if (id == null) return true;
    final encoder = encoders[id];
    if (encoder == null) {
      throw IllegalArgumentException('There is no PasswordEncoder mapped for the id "$id"');
    }
    return id != defaultId || encoder.upgradeEncoding(_stripPrefix(encodedPassword, id));
  }

  /// {@template delegating_password_encoder_fallback_for_matches}
  /// Resolves the encoder used for a hash without an `{id}` prefix.
  ///
  /// ### Returns
  /// [defaultPasswordEncoderForMatches] when configured, otherwise the default
  /// encoder when [allowUnprefixedHashes] is `true`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when no fallback is configured, so an
  /// unprefixed hash can never be silently checked with a guessed algorithm.
  /// {@endtemplate}
  /// {@macro delegating_password_encoder}
  PasswordEncoder _fallbackForMatches() {
    final fallback = defaultPasswordEncoderForMatches;
    if (fallback == null) {
      throw IllegalArgumentException('There is no PasswordEncoder mapped for the id "null"');
    }
    return fallback;
  }

  /// {@template delegating_password_encoder_extract_id}
  /// Reads the `{id}` prefix from a stored hash.
  ///
  /// ### Parameters
  /// - [encoded]: the stored hash.
  ///
  /// ### Returns
  /// The id between the braces, or `null` when the hash is unprefixed or the
  /// closing brace is missing.
  /// {@endtemplate}
  /// {@macro delegating_password_encoder}
  static String? _extractId(String encoded) {
    if (!encoded.startsWith('{')) return null;
    final end = encoded.indexOf('}');
    if (end < 0) return null;
    return encoded.substring(1, end);
  }

  /// {@template delegating_password_encoder_strip_prefix}
  /// Removes the `{id}` prefix so the remaining text can be passed to a
  /// specific delegate.
  ///
  /// ### Parameters
  /// - [encoded]: the stored hash.
  /// - [id]: the prefix id previously extracted from [encoded].
  ///
  /// ### Returns
  /// The hash text without its prefix.
  /// {@endtemplate}
  /// {@macro delegating_password_encoder}
  static String _stripPrefix(String encoded, String id) => encoded.substring(id.length + 2);
}