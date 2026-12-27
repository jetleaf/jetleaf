import 'dart:convert';

import './cas_assertion.dart';
import './cas_exception.dart';

/// {@template cas_response_parser}
/// Turns a CAS ticket-validation response body into a [CasAssertion].
///
/// The CAS 2.0 and 3.0 protocols define an XML response. This package has no
/// XML dependency, so parsing is an explicit seam: `DefaultCasTicketValidator`
/// performs the HTTP exchange and delegates the body to an implementation of
/// this contract. The bundled [JsonCasResponseParser] handles the JSON form
/// that CAS servers can emit; a deployment whose server only speaks XML must
/// provide a parser backed by an XML library.
///
/// ### Contract and invariants
/// - A successful response yields a [CasAssertion].
/// - A server-reported failure throws [CasAuthenticationException] with the
///   server code.
/// - A malformed or unrecognised body throws [CasAuthenticationException]
///   with code `invalid_response`.
/// - Never returns `null`.
///
/// ### See Also
/// - [JsonCasResponseParser] — the default JSON implementation.
/// {@endtemplate}
abstract interface class CasResponseParser {
  /// {@template cas_response_parser.parse}
  /// Parses [body] into a [CasAssertion].
  ///
  /// ### Parameters
  /// - [body] — the raw response body.
  ///
  /// ### Returns
  /// The validated assertion.
  ///
  /// ### Throws
  /// [CasAuthenticationException] for a failure or malformed response.
  /// {@endtemplate}
  CasAssertion parse(String body);
}

/// {@template json_cas_response_parser}
/// [CasResponseParser] for CAS servers configured to answer with JSON.
///
/// Both the enveloped shape (`{"serviceResponse": {...}}`) and the flat shape
/// (`{"authenticationSuccess": {...}}`) are accepted. In a success object it
/// reads `user`, `attributes`, `proxyGrantingTicket` and `proxies`; in a failure
/// object it reads `code` and `description`. Attribute values may be a string,
/// a list or a scalar, and are normalized to a list of strings.
///
/// ### Notes
/// This parser does not read XML. CAS 2.0 servers that always answer with the
/// XML `<cas:serviceResponse>` document need a user-supplied
/// [CasResponseParser]; that gap is intentional rather than hidden behind a
/// fragile regular expression.
///
/// ### See Also
/// - [CasResponseParser] — the contract.
/// {@endtemplate}
final class JsonCasResponseParser implements CasResponseParser {
  /// {@macro json_cas_response_parser}
  const JsonCasResponseParser();

  @override
  CasAssertion parse(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException catch (error) {
      throw CasAuthenticationException(
        'invalid_response',
        description: 'CAS response is not valid JSON',
        cause: error,
      );
    }
    if (decoded is! Map) {
      throw CasAuthenticationException(
        'invalid_response',
        description: 'CAS response is not a JSON object',
      );
    }

    final json = _stringKeyed(decoded);
    final response = json['serviceResponse'] is Map
        ? _stringKeyed(json['serviceResponse'] as Map)
        : json;

    final success = response['authenticationSuccess'];
    if (success is Map) {
      return _success(_stringKeyed(success));
    }
    final failure = response['authenticationFailure'];
    if (failure is Map) {
      final failureJson = _stringKeyed(failure);
      throw CasAuthenticationException(
        failureJson['code']?.toString() ?? 'invalid_ticket',
        description: failureJson['description']?.toString(),
      );
    }
    throw CasAuthenticationException(
      'invalid_response',
      description: 'CAS response contains neither success nor failure',
    );
  }

  /// Builds an assertion from the `authenticationSuccess` object.
  static CasAssertion _success(Map<String, Object?> json) {
    final user = json['user'];
    if (user is! String || user.isEmpty) {
      throw CasAuthenticationException(
        'invalid_response',
        description: 'CAS success response has no user',
      );
    }
    final rawAttributes = json['attributes'];
    final attributes = <String, List<String>>{};
    if (rawAttributes is Map) {
      for (final entry in rawAttributes.entries) {
        final values = _attributeValues(entry.value);
        if (values.isNotEmpty) {
          attributes[entry.key.toString()] = values;
        }
      }
    }
    final proxies = json['proxies'];
    return CasAssertion(
      principal: CasPrincipal(name: user, attributes: attributes),
      proxyGrantingTicket: json['proxyGrantingTicket']?.toString(),
      proxies: proxies is List
          ? proxies.whereType<String>().toList()
          : const [],
    );
  }

  /// Normalizes one CAS attribute value to a non-empty list of strings.
  static List<String> _attributeValues(Object? raw) {
    if (raw == null) return const [];
    if (raw is List) {
      return raw
          .where((value) => value != null)
          .map((value) => value.toString())
          .toList();
    }
    return [raw.toString()];
  }

  /// Copies a decoded map with string keys.
  static Map<String, Object?> _stringKeyed(Map<dynamic, dynamic> map) =>
      map.map((key, value) => MapEntry(key.toString(), value));
}
