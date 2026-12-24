import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './oauth2_authorization_exception.dart';
import './oauth2_authorized_client.dart';

/// {@template oauth2_token_response}
/// A successful token-endpoint response.
///
/// The fields mirror RFC 6749 section 5.1: [accessToken] and [tokenType] are
/// required by the server, while [expiresIn], [refreshToken], [scopes] and the
/// OIDC [idToken] are optional. [issuedAt] is recorded locally so [expiresAt]
/// can be computed without trusting a server clock.
///
/// Instances are normally produced by [OAuth2TokenResponse.fromJson], which
/// validates the shapes and translates a protocol error into an
/// [OAuth2AuthorizationException]. The access token, refresh token and ID
/// token are credentials and are excluded from equality and hashing.
///
/// ### See also
/// - [OAuth2AccessToken] and [OAuth2RefreshToken] — the persisted forms.
/// {@endtemplate}
final class OAuth2TokenResponse with EqualsAndHashCode {
  /// The issued access token.
  final String accessToken;

  /// Token type, normally `Bearer`.
  final String tokenType;

  /// Lifetime advertised by the server, or `null` when omitted.
  final Duration? expiresIn;

  /// A refresh token, when the server issued or rotated one.
  final String? refreshToken;

  /// Scopes granted, parsed from the space-delimited `scope` value.
  final Set<String> scopes;

  /// The OIDC ID token, when the request included the `openid` scope.
  final String? idToken;

  /// Instant the response was received, in UTC.
  final DateTime issuedAt;

  /// {@macro oauth2_token_response}
  ///
  /// ### Parameters
  /// - [accessToken] and [tokenType] — required values.
  /// - [expiresIn], [refreshToken], [idToken] — optional values.
  /// - [scopes] — granted scopes; stored unmodifiable.
  /// - [issuedAt] — receive instant; defaults to now in UTC.
  OAuth2TokenResponse({
    required this.accessToken,
    this.tokenType = 'Bearer',
    this.expiresIn,
    this.refreshToken,
    Set<String> scopes = const {},
    this.idToken,
    DateTime? issuedAt,
  })  : scopes = Set.unmodifiable(scopes),
        issuedAt = issuedAt ?? DateTime.now().toUtc();

  /// {@template oauth2_token_response.from_json}
  /// Parses and validates a token-endpoint JSON object.
  ///
  /// `access_token` must be a non-empty string; `token_type` defaults to
  /// `Bearer` but a present value must be a non-empty string; `expires_in`
  /// accepts a number or a numeric string and must be non-negative;
  /// `refresh_token` and `id_token` must be non-empty strings when present;
  /// `scope` accepts a space-delimited string or a list of strings.
  ///
  /// When the object carries an OAuth2 `error`, the parse fails with that
  /// error's code, description and URI instead of an access-token error.
  ///
  /// ### Parameters
  /// - [json] — the decoded response body.
  /// - [issuedAt] — receive instant; defaults to now in UTC.
  ///
  /// ### Returns
  /// A validated response.
  ///
  /// ### Throws
  /// [OAuth2AuthorizationException] for a protocol error or any malformed
  /// required field.
  /// {@endtemplate}
  factory OAuth2TokenResponse.fromJson(
    Map<String, Object?> json, {
    DateTime? issuedAt,
  }) {
    final error = json['error'];
    if (error is String && error.isNotEmpty) {
      final description = json['error_description'];
      final errorUri = json['error_uri'];
      throw OAuth2AuthorizationException(
        error,
        description: description is String ? description : null,
        errorUri: errorUri is String ? Uri.tryParse(errorUri) : null,
      );
    }

    final rawAccessToken = json['access_token'];
    if (rawAccessToken is! String || rawAccessToken.isEmpty) {
      throw OAuth2AuthorizationException(
        'invalid_response',
        description: 'Token response is missing a non-empty access_token',
      );
    }

    final rawTokenType = json['token_type'];
    if (rawTokenType != null &&
        (rawTokenType is! String || rawTokenType.isEmpty)) {
      throw OAuth2AuthorizationException(
        'invalid_response',
        description: 'Token response has an invalid token_type',
      );
    }

    final rawRefreshToken = json['refresh_token'];
    if (rawRefreshToken != null &&
        (rawRefreshToken is! String || rawRefreshToken.isEmpty)) {
      throw OAuth2AuthorizationException(
        'invalid_response',
        description: 'Token response has an invalid refresh_token',
      );
    }

    final rawIdToken = json['id_token'];
    if (rawIdToken != null && (rawIdToken is! String || rawIdToken.isEmpty)) {
      throw OAuth2AuthorizationException(
        'invalid_response',
        description: 'Token response has an invalid id_token',
      );
    }

    return OAuth2TokenResponse(
      accessToken: rawAccessToken,
      tokenType: rawTokenType is String ? rawTokenType : 'Bearer',
      expiresIn: _parseExpiresIn(json['expires_in']),
      refreshToken: rawRefreshToken is String ? rawRefreshToken : null,
      scopes: _parseScopes(json['scope']),
      idToken: rawIdToken is String ? rawIdToken : null,
      issuedAt: issuedAt,
    );
  }

  /// Expiry instant computed from [issuedAt] and [expiresIn], or `null`.
  DateTime? obtainExpiresAt() {
    final lifetime = expiresIn;
    return lifetime == null ? null : issuedAt.add(lifetime);
  }

  /// Converts the access-token fields into an [OAuth2AccessToken].
  ///
  /// ### Returns
  /// A token carrying the same value, type, scopes, issue time and expiry.
  OAuth2AccessToken toAccessToken() => OAuth2AccessToken(
        tokenValue: accessToken,
        tokenType: tokenType,
        issuedAt: issuedAt,
        expiresAt: obtainExpiresAt(),
        scopes: scopes,
      );

  /// Converts [refreshToken] into an [OAuth2RefreshToken].
  ///
  /// ### Returns
  /// The refresh token, or `null` when the server did not supply one.
  OAuth2RefreshToken? toRefreshToken() {
    final value = refreshToken;
    return value == null ? null : OAuth2RefreshToken(tokenValue: value);
  }

  /// Contributes the non-secret metadata to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        tokenType,
        expiresIn,
        scopes,
        issuedAt,
      ];

  /// Parses `expires_in` as a non-negative duration.
  static Duration? _parseExpiresIn(Object? raw) {
    if (raw == null) return null;
    final int? seconds;
    if (raw is int) {
      seconds = raw;
    } else if (raw is num) {
      seconds = raw.round();
    } else if (raw is String) {
      seconds = int.tryParse(raw);
    } else {
      seconds = null;
    }
    if (seconds == null || seconds < 0) {
      throw OAuth2AuthorizationException(
        'invalid_response',
        description: 'Token response has an invalid expires_in',
      );
    }
    return Duration(seconds: seconds);
  }

  /// Parses `scope` from a space-delimited string or a list of strings.
  static Set<String> _parseScopes(Object? raw) {
    if (raw == null) return const {};
    if (raw is String) {
      return raw
          .split(RegExp(r'\s+'))
          .where((scope) => scope.isNotEmpty)
          .toSet();
    }
    if (raw is List) {
      final scopes = <String>{};
      for (final entry in raw) {
        if (entry is! String) {
          throw OAuth2AuthorizationException(
            'invalid_response',
            description: 'Token response scope list must contain strings',
          );
        }
        if (entry.isNotEmpty) scopes.add(entry);
      }
      return scopes;
    }
    throw OAuth2AuthorizationException(
      'invalid_response',
      description: 'Token response has an invalid scope',
    );
  }
}
