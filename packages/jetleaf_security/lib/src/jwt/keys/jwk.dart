import 'dart:convert';

import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode, IllegalArgumentException;

import '../algorithms/jws_algorithms.dart';
import '../crypto/jwt_base64_url.dart';

/// {@template jwk}
/// A parsed JSON Web Key with strict algorithm, use, and key-type filtering.
///
/// A [Jwk] is an untrusted data structure until [canVerify] has been consulted.
/// The verifier only uses a key when its declared `use` permits signature
/// verification, its optional `alg` matches the token algorithm, its `kty` is
/// in the expected family, and every parameter that family requires is present
/// and decodable.
///
/// - **Immutable:** the source map is wrapped with [Map.unmodifiable].
/// - **Integer members:** `n`, `e`, `d`, `p`, `q`, `x`, and `y` are decoded from
///   their unsigned big-endian base64url representation on access.
/// - **Fail-closed:** missing, empty, or wrongly typed members yield `null`,
///   which makes [canVerify] return `false` rather than throwing.
///
/// ### See also
/// - [JwkSetSource] — supplies keys by `kid` from a JWKS document.
/// - [JwsAlgorithms] — the algorithm families used for filtering.
///
/// ### Example
/// ```dart
/// final jwk = Jwk.fromJson({
///   'kty': 'RSA',
///   'kid': 'key-1',
///   'use': 'sig',
///   'alg': 'RS256',
///   'n': modulusBase64Url,
///   'e': 'AQAB',
/// });
/// print(jwk.canVerify(JwsAlgorithms.RS256)); // true
/// ```
/// {@endtemplate}
final class Jwk with EqualsAndHashCode {
  /// The raw JWK members, exposed as an unmodifiable map.
  final Map<String, Object?> values;

  /// {@macro jwk}
  Jwk(Map<String, Object?> values)
      : values = Map.unmodifiable(values);

  /// {@template jwk.from_json}
  /// Parses a JWK from a decoded JSON object.
  ///
  /// ### Parameters
  /// - [json] — the decoded member map from a JWKS `keys` array.
  ///
  /// ### Returns
  /// A [Jwk] view over [json]. No validation happens here; call [canVerify]
  /// before using the key.
  /// {@endtemplate}
  factory Jwk.fromJson(Map<String, Object?> json) => Jwk(json);

  /// {@template jwk.from_pem}
  /// Imports a public key from a PEM-encoded `SubjectPublicKeyInfo`.
  ///
  /// `PUBLIC KEY` blocks for RSA, EC, and Ed25519 are supported. The DER
  /// structure is parsed into the equivalent JWK members so a PEM file and a
  /// JWKS document can feed the same verification path. Only uncompressed EC
  /// points are accepted.
  ///
  /// ### Parameters
  /// - [pem] — the PEM text, including its `-----BEGIN/END-----` lines.
  ///
  /// ### Returns
  /// A [Jwk] carrying `kty` and the public members (`n`/`e`, `crv`/`x`/`y`, or
  /// `crv`/`x` for `OKP`).
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the PEM is malformed or the algorithm is
  /// not RSA, EC, or Ed25519.
  /// {@endtemplate}
  factory Jwk.fromPem(String pem) {
    final body = pem
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('-----'))
        .join();
    final List<int> der;
    try {
      der = base64.decode(body);
    } catch (error) {
      throw IllegalArgumentException('pem: Invalid PEM encoding: $error');
    }
    return Jwk._fromSubjectPublicKeyInfo(der);
  }

  /// Reads [name] as a string, or `null` when it is absent or another type.
  ///
  /// A wrongly typed member must not throw a `TypeError` out of a filter that
  /// promises to fail closed.
  String? _string(String name) {
    final value = values[name];
    return value is String ? value : null;
  }

  /// Key type (`oct`, `RSA`, `EC`, or `OKP`), or `null` when absent.
  String? obtainKty() => _string('kty');

  /// Intended use. Only `sig` (or an absent `use`) may verify signatures.
  String? obtainUse() => _string('use');

  /// Algorithm restriction declared by the key, if any.
  String? obtainAlg() => _string('alg');

  /// Key identifier used to match a token's `kid` header.
  String? obtainKid() => _string('kid');

  /// Curve name, if present.
  ///
  /// For `EC` keys this is `P-256`, `P-384`, `P-521`, or `secp256k1`; for
  /// `OKP` keys it is the Edwards or Montgomery curve name such as `Ed25519`.
  String? obtainCrv() => _string('crv');

  /// The X.509 certificate chain (`x5c`) as unmodifiable base64 DER strings.
  ///
  /// Returns `null` when absent or not a list of strings. The chain is exposed
  /// for callers that pin certificates; this type does not validate it.
  List<String>? obtainX5c() {
    final value = values['x5c'];
    if (value is! List) return null;
    final chain = value.whereType<String>().toList();
    return chain.isEmpty ? null : List.unmodifiable(chain);
  }

  /// The base64url SHA-1 thumbprint of the X.509 certificate (`x5t`).
  String? obtainX5t() => _string('x5t');

  /// The base64url SHA-256 thumbprint of the X.509 certificate (`x5t#S256`).
  String? obtainX5tS256() => _string('x5t#S256');

  /// The permitted operations (`key_ops`) as an unmodifiable list.
  ///
  /// Returns `null` when absent. When present, [canVerify] requires the list
  /// to contain `verify`.
  List<String>? obtainKeyOps() {
    final value = values['key_ops'];
    if (value is! List) return null;
    return List.unmodifiable(value.whereType<String>());
  }

  /// Whether this key carries the minimum decodable members for its `kty`.
  ///
  /// Unlike [canVerify] this does not consider an algorithm, so it is the
  /// right check for a cache that has not yet seen a token: a key that fails it
  /// could never verify anything and must not be stored as if it could.
  /// Malformed members make it return `false` rather than throw.
  bool isUsable() => switch (obtainKty()) {
    'oct' => obtainKBytes() != null,
    'RSA' => obtainN() != null && obtainE() != null,
    'EC' => obtainCrv() != null && obtainX() != null && obtainY() != null,
    'OKP' => obtainCrv() != null && obtainXBytes() != null,
    _ => false,
  };

  /// Decodes the unsigned big-endian integer member named [name].
  ///
  /// Returns `null` for a missing, empty, non-string, malformed, or
  /// non-minimal value so key filtering fails closed instead of throwing on
  /// malformed JWKS input.
  BigInt? _integer(String name) {
    final value = values[name];
    if (value is! String || value.isEmpty) return null;
    try {
      return JwtBase64Url.decodeInteger(value);
    } on IllegalArgumentException {
      return null;
    }
  }

  /// RSA modulus `n`.
  BigInt? obtainN() => _integer('n');

  /// RSA public exponent `e`.
  BigInt? obtainE() => _integer('e');

  /// RSA private exponent `d`.
  BigInt? obtainD() => _integer('d');

  /// RSA first prime `p`.
  BigInt? obtainP() => _integer('p');

  /// RSA second prime `q`.
  BigInt? obtainQ() => _integer('q');

  /// EC public x coordinate.
  BigInt? obtainX() => _integer('x');

  /// EC public y coordinate.
  BigInt? obtainY() => _integer('y');

  /// Raw public key material for an `OKP` key.
  ///
  /// Unlike [x], this is an opaque octet string, not an integer: an Ed25519
  /// public key is 32 raw bytes and may legitimately start with `0x00`. It
  /// returns `null` when `x` is missing or not canonical base64url.
  List<int>? obtainXBytes() {
    final value = values['x'];
    if (value is! String || value.isEmpty) return null;
    try {
      return JwtBase64Url.decode(value);
    } on IllegalArgumentException {
      return null;
    }
  }

  /// Raw symmetric secret for an `oct` key.
  ///
  /// Returns `null` when `k` is missing or not canonical base64url, so a
  /// malformed secret is rejected by filtering rather than throwing.
  List<int>? obtainKBytes() {
    final value = values['k'];
    if (value is! String || value.isEmpty) return null;
    try {
      return JwtBase64Url.decode(value);
    } on IllegalArgumentException {
      return null;
    }
  }

  /// {@template jwk.can_verify}
  /// Reports whether this key may be used to verify [algorithm].
  ///
  /// This is a security-critical gate and is fail-closed. A key is accepted
  /// only when all of the following hold:
  ///
  /// - `use` is absent or exactly `sig` — an encryption key is never reused
  ///   for signature verification.
  /// - `alg` is absent or exactly [algorithm] — a key cannot be repurposed for
  ///   an algorithm its issuer did not intend.
  /// - `key_ops` is absent or contains `verify`.
  /// - the family derived from [algorithm] matches `kty` and all required
  ///   parameters decode successfully: `k` for `oct`, `n` and `e` for `RSA`,
  ///   and `x`, `y` plus a curve matching [JwsAlgorithms.ecCurve] for `EC`.
  /// - [algorithm] is itself one of the supported JWA identifiers.
  ///
  /// ### Parameters
  /// - [algorithm] — the JWA identifier already checked against the decoder's
  ///   algorithm allowlist.
  ///
  /// ### Returns
  /// `true` only for a fully usable verification key; `false` otherwise.
  ///
  /// ### Example
  /// ```dart
  /// if (!jwk.canVerify('RS256')) {
  ///   throw BadCredentialsException('No suitable JWK found');
  /// }
  /// ```
  /// {@endtemplate}
  bool canVerify(String algorithm) {
    if (obtainUse() != null && obtainUse() != 'sig') return false;
    if (obtainAlg() != null && obtainAlg() != algorithm) return false;
    final operations = obtainKeyOps();
    if (operations != null && !operations.contains('verify')) return false;

    if (JwsAlgorithms.HMAC.contains(algorithm)) {
      return obtainKty() == 'oct' && obtainKBytes() != null;
    }
    if (JwsAlgorithms.RSA_ALL.contains(algorithm)) {
      return obtainKty() == 'RSA' && obtainN() != null && obtainE() != null;
    }
    if (JwsAlgorithms.EC.contains(algorithm)) {
      return obtainKty() == 'EC' &&
          obtainCrv() == JwsAlgorithms.ecCurve(algorithm) &&
          obtainX() != null &&
          obtainY() != null;
    }
    return false;
  }

  @override
  String toString() => 'Jwk(kty: ${obtainKty()}, kid: ${obtainKid()}, alg: ${obtainAlg()}, use: ${obtainUse()})';

  /// Contributes the runtime type and [values] to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, values];

  static const List<int> _RSA_ENCRYPTION_OID = [
    0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01,
  ];
  static const List<int> _EC_PUBLIC_KEY_OID = [
    0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01,
  ];
  static const List<int> _ED25519_OID = [0x2b, 0x65, 0x70];
  static const Map<String, List<int>> _CURVE_OIDS = {
    'P-256': [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07],
    'P-384': [0x2b, 0x81, 0x04, 0x00, 0x22],
    'P-521': [0x2b, 0x81, 0x04, 0x00, 0x23],
    'secp256k1': [0x2b, 0x81, 0x04, 0x00, 0x0a],
  };

  /// Parses a DER `SubjectPublicKeyInfo` into JWK members.
  static Jwk _fromSubjectPublicKeyInfo(List<int> der) {
    final spki = _DerReader(der).read(0x30);
    final spkiReader = _DerReader(spki.value);
    final algorithm = spkiReader.read(0x30);
    final bitString = spkiReader.read(0x03).value;
    if (bitString.isEmpty || bitString.first != 0) {
      throw IllegalArgumentException('SubjectPublicKeyInfo: Unsupported bit string');
    }
    final keyBytes = bitString.sublist(1);

    final algorithmReader = _DerReader(algorithm.value);
    final oid = algorithmReader.read(0x06).value;
    if (_sameBytes(oid, _RSA_ENCRYPTION_OID)) {
      final rsa = _DerReader(keyBytes).read(0x30);
      final rsaReader = _DerReader(rsa.value);
      final modulus = _unsignedInteger(rsaReader.read(0x02).value);
      final exponent = _unsignedInteger(rsaReader.read(0x02).value);
      return Jwk({
        'kty': 'RSA',
        'n': JwtBase64Url.encodeInteger(modulus),
        'e': JwtBase64Url.encodeInteger(exponent),
      });
    }
    if (_sameBytes(oid, _ED25519_OID)) {
      if (keyBytes.length != 32) {
        throw IllegalArgumentException('SubjectPublicKeyInfo: Ed25519 key must be 32 bytes');
      }
      return Jwk({
        'kty': 'OKP',
        'crv': 'Ed25519',
        'x': JwtBase64Url.encode(keyBytes),
      });
    }
    if (_sameBytes(oid, _EC_PUBLIC_KEY_OID)) {
      final curveOid = algorithmReader.read(0x06).value;
      String? crv;
      for (final entry in _CURVE_OIDS.entries) {
        if (_sameBytes(entry.value, curveOid)) {
          crv = entry.key;
          break;
        }
      }
      if (crv == null) {
        throw IllegalArgumentException('SubjectPublicKeyInfo: Unsupported curve');
      }
      if (keyBytes.isEmpty || keyBytes.first != 0x04) {
        throw IllegalArgumentException('SubjectPublicKeyInfo: Only uncompressed EC points are supported');
      }
      final length = (keyBytes.length - 1) ~/ 2;
      if (length == 0 || keyBytes.length != 1 + length * 2) {
        throw IllegalArgumentException('SubjectPublicKeyInfo: Invalid EC point');
      }
      return Jwk({
        'kty': 'EC',
        'crv': crv,
        'x': JwtBase64Url.encodeInteger(_unsignedInteger(keyBytes.sublist(1, 1 + length))),
        'y': JwtBase64Url.encodeInteger(_unsignedInteger(keyBytes.sublist(1 + length))),
      });
    }
    throw IllegalArgumentException('SubjectPublicKeyInfo: Unsupported key algorithm');
  }

  /// Reads a DER INTEGER as an unsigned [BigInt], dropping its sign octet.
  static BigInt _unsignedInteger(List<int> bytes) {
    var start = 0;
    while (start < bytes.length - 1 && bytes[start] == 0) {
      start++;
    }
    var value = BigInt.zero;
    for (var i = start; i < bytes.length; i++) {
      value = (value << 8) | BigInt.from(bytes[i]);
    }
    return value;
  }

  /// Compares two byte lists for equality.
  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// {@template jwk_set}
/// An immutable JSON Web Key Set: the `keys` array of a JWKS document.
///
/// A set may contain several keys with the same `kid` (during rotation, or
/// when one identifier is reused for different algorithms). [keysForKid]
/// therefore returns every candidate, and a decoder must try them all rather
/// than selecting one arbitrarily.
///
/// ### See Also
/// - [Jwk] — one key of the set.
/// - `JwkSource` — supplies sets to a decoder.
/// {@endtemplate}
final class JwkSet with EqualsAndHashCode {
  /// The keys in document order, exposed as an unmodifiable list.
  final List<Jwk> keys;

  /// {@macro jwk_set}
  JwkSet(Iterable<Jwk> keys) : keys = List.unmodifiable(keys);

  /// {@template jwk_set.from_json}
  /// Parses the `keys` array of a decoded JWKS object.
  ///
  /// Non-object entries are ignored. No algorithm filtering happens here;
  /// callers apply [Jwk.canVerify()] per token algorithm.
  ///
  /// ### Parameters
  /// - [json] — a decoded JWKS document.
  ///
  /// ### Returns
  /// A set with every object entry, possibly empty.
  /// {@endtemplate}
  factory JwkSet.fromJson(Map<String, Object?> json) {
    final raw = json['keys'];
    if (raw is! List) return JwkSet(const []);
    return JwkSet(
      raw.whereType<Map>().map(
            (entry) => Jwk.fromJson(
              entry.map((key, value) => MapEntry(key.toString(), value)),
            ),
          ),
    );
  }

  /// All keys whose `kid` equals [kid], or every key when [kid] is `null`.
  ///
  /// ### Parameters
  /// - [kid] — the token header's key identifier, or `null`.
  ///
  /// ### Returns
  /// An unmodifiable list of candidates, possibly empty.
  List<Jwk> keysForKid(String? kid) {
    if (kid == null) return keys;
    return List.unmodifiable(keys.where((key) => key.obtainKid() == kid));
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, keys];
}

/// Minimal DER reader for the `SubjectPublicKeyInfo` structure.
final class _DerReader {
  final List<int> _bytes;
  int _offset = 0;

  _DerReader(this._bytes);

  int _readByte() {
    if (_offset >= _bytes.length) {
      throw IllegalArgumentException('SubjectPublicKeyInfo: Truncated DER');
    }
    return _bytes[_offset++];
  }

  _DerValue read(int expectedTag) {
    final tag = _readByte();
    if (tag != expectedTag) {
      throw IllegalArgumentException('SubjectPublicKeyInfo: Unexpected DER tag');
    }
    var length = _readByte();
    if (length & 0x80 != 0) {
      final octets = length & 0x7f;
      if (octets == 0 || octets > 4) {
        throw IllegalArgumentException('SubjectPublicKeyInfo: Unsupported DER length');
      }
      length = 0;
      for (var i = 0; i < octets; i++) {
        length = (length << 8) | _readByte();
      }
    }
    if (_offset + length > _bytes.length) {
      throw IllegalArgumentException('SubjectPublicKeyInfo: Truncated DER value');
    }
    final value = _bytes.sublist(_offset, _offset + length);
    _offset += length;
    return _DerValue(tag, value);
  }
}

/// One tag-length-value record read by [_DerReader].
final class _DerValue {
  final int tag;
  final List<int> value;

  const _DerValue(this.tag, this.value);
}