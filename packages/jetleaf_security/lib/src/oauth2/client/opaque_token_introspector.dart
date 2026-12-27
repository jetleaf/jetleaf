import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart'
    show EqualsAndHashCode, IllegalArgumentException;

import '../../authentication/core/authentication_provider.dart';
import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';
import './oauth2_authorization_exception.dart';
import './oauth2_client_registration.dart';

/// {@template oauth2_token_introspection}
/// The parsed answer of an RFC 7662 introspection endpoint.
///
/// [active] is the only reliable verdict: an inactive token may omit every
/// other field, so a caller must reject it before reading them. The registered
/// members ([scopes], [clientId], [username], [subject], [audience],
/// [issuer], [tokenType] and the time claims) are exposed typed, and the full
/// [claims] map keeps vendor extensions available.
///
/// ### See also
/// - [OpaqueTokenIntrospector] — produces instances.
///
/// ### Example
/// ```dart
/// final introspection = await introspector.introspect(token);
/// if (!introspection.active) {
///   throw BadCredentialsException('Token is not active');
/// }
/// ```
/// {@endtemplate}
final class OAuth2TokenIntrospection with EqualsAndHashCode {
  /// Whether the authorization server considers the token active.
  final bool active;

  /// Granted scopes, parsed from `scope`.
  final Set<String> scopes;

  /// Client the token was issued to.
  final String? clientId;

  /// Resource owner name, when the token is user-bound.
  final String? username;

  /// Token type, for example `Bearer`.
  final String? tokenType;

  /// Expiry instant from `exp`, or `null`.
  final DateTime? expiresAt;

  /// Issue instant from `iat`, or `null`.
  final DateTime? issuedAt;

  /// Not-before instant from `nbf`, or `null`.
  final DateTime? notBefore;

  /// Subject from `sub`, or `null`.
  final String? subject;

  /// Audience values from `aud`, normalized to a list.
  final List<String> audience;

  /// Issuer from `iss`, or `null`.
  final String? issuer;

  /// Token identifier from `jti`, or `null`.
  final String? tokenId;

  /// The complete decoded response, stored unmodifiable.
  final Map<String, Object?> claims;

  /// {@macro oauth2_token_introspection}
  ///
  /// ### Parameters
  /// - [active] — the server verdict; defaults to `false` so an omitted field
  ///   never activates a token.
  /// - [scopes] and [audience] — stored unmodifiable.
  /// - [claims] — the raw response; stored unmodifiable.
  OAuth2TokenIntrospection({
    this.active = false,
    Set<String> scopes = const {},
    this.clientId,
    this.username,
    this.tokenType,
    this.expiresAt,
    this.issuedAt,
    this.notBefore,
    this.subject,
    List<String> audience = const [],
    this.issuer,
    this.tokenId,
    Map<String, Object?> claims = const {},
  })  : scopes = Set.unmodifiable(scopes),
        audience = List.unmodifiable(audience),
        claims = Map.unmodifiable(claims);

  /// {@template oauth2_token_introspection.from_json}
  /// Parses an introspection response.
  ///
  /// `active` defaults to `false` when absent or not a boolean. `scope` accepts
  /// a space-delimited string or a list of strings; `aud` accepts a string or a
  /// list. Time claims accept numbers or numeric strings. Wrongly typed
  /// optional members are treated as absent rather than throwing, while the
  /// full body is retained in [claims].
  ///
  /// ### Parameters
  /// - [json] — the decoded response body.
  ///
  /// ### Returns
  /// The parsed introspection; check [active] before trusting anything else.
  /// {@endtemplate}
  factory OAuth2TokenIntrospection.fromJson(Map<String, Object?> json) {
    return OAuth2TokenIntrospection(
      active: json['active'] == true,
      scopes: _parseScopes(json['scope']),
      clientId: _string(json['client_id']),
      username: _string(json['username']),
      tokenType: _string(json['token_type']),
      expiresAt: _time(json['exp']),
      issuedAt: _time(json['iat']),
      notBefore: _time(json['nbf']),
      subject: _string(json['sub']),
      audience: _audience(json['aud']),
      issuer: _string(json['iss']),
      tokenId: _string(json['jti']),
      claims: json,
    );
  }

  /// {@template oauth2_token_introspection.is_expired}
  /// Whether the token is expired at [now] plus [clockSkew].
  ///
  /// A token without [expiresAt] is never reported expired; an inactive token
  /// is rejected by [active] instead.
  ///
  /// ### Parameters
  /// - [now] — reference instant; defaults to now in UTC.
  /// - [clockSkew] — tolerance subtracted from [now].
  ///
  /// ### Returns
  /// `true` only when [expiresAt] is not after `now - clockSkew`.
  /// {@endtemplate}
  bool isExpired({DateTime? now, Duration clockSkew = Duration.zero}) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    return !expiry.isAfter((now ?? DateTime.now().toUtc()).subtract(clockSkew));
  }

  /// {@template oauth2_token_introspection.authorities}
  /// Maps scopes and roles to granted authorities.
  ///
  /// Every scope becomes `scopeAuthorityPrefix + scope`. A `roles` claim in
  /// [claims] is added verbatim, matching the resource-server convention.
  ///
  /// ### Parameters
  /// - [scopeAuthorityPrefix] — prefix for scope authorities; defaults to
  ///   `SCOPE_`.
  ///
  /// ### Returns
  /// The authorities, possibly empty.
  /// {@endtemplate}
  Set<GrantedAuthority> authorities({String scopeAuthorityPrefix = 'SCOPE_'}) {
    final authorities = <GrantedAuthority>{
      for (final scope in scopes)
        SimpleGrantedAuthority('$scopeAuthorityPrefix$scope'),
    };
    final roles = claims['roles'];
    if (roles is List) {
      for (final role in roles) {
        authorities.add(SimpleGrantedAuthority(role.toString()));
      }
    }
    return authorities;
  }

  /// Contributes every field to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        active,
        scopes,
        clientId,
        username,
        tokenType,
        expiresAt,
        issuedAt,
        notBefore,
        subject,
        audience,
        issuer,
        tokenId,
      ];

  static String? _string(Object? value) =>
      value is String && value.isNotEmpty ? value : null;

  static Set<String> _parseScopes(Object? raw) {
    if (raw is String) {
      return raw
          .split(RegExp(r'\s+'))
          .where((scope) => scope.isNotEmpty)
          .toSet();
    }
    if (raw is List) {
      return raw.whereType<String>().where((scope) => scope.isNotEmpty).toSet();
    }
    return const {};
  }

  static List<String> _audience(Object? raw) {
    if (raw is String) return [raw];
    if (raw is List) return raw.whereType<String>().toList();
    return const [];
  }

  static DateTime? _time(Object? raw) {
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
    if (seconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      seconds * 1000,
      isUtc: true,
    );
  }
}

/// {@template opaque_token_introspector}
/// Contract for asking an authorization server about an opaque bearer token.
///
/// An opaque token carries no readable claims, so every authorization decision
/// must be based on a server answer. Implementations return the parsed
/// [OAuth2TokenIntrospection]; the caller still has to reject `active == false`
/// and an expired token.
///
/// ### Contract and invariants
/// - Never treat a transport failure or a malformed reply as an active token.
/// - Do not log the raw token; it is a credential.
///
/// ### See also
/// - [DefaultOpaqueTokenIntrospector] — the HTTP implementation.
/// - [OpaqueTokenAuthenticationProvider] — turns the answer into an
///   [Authentication].
/// {@endtemplate}
abstract interface class OpaqueTokenIntrospector {
  /// {@template opaque_token_introspector.introspect}
  /// Introspects [token].
  ///
  /// ### Parameters
  /// - [token] — the opaque bearer token; must not be empty.
  ///
  /// ### Returns
  /// The server's answer, possibly inactive.
  ///
  /// ### Throws
  /// [BadCredentialsException] for an empty token;
  /// [OAuth2AuthorizationException] for a failed or malformed response.
  /// {@endtemplate}
  Future<OAuth2TokenIntrospection> introspect(String token);
}

/// {@template default_opaque_token_introspector}
/// HTTP implementation of [OpaqueTokenIntrospector] for RFC 7662.
///
/// Sends `token` (and an optional `token_type_hint`) as a form-encoded POST to
/// [introspectionUri] with `Accept: application/json`. The client authenticates
/// with HTTP Basic when [clientSecret] is non-empty, and otherwise sends
/// `client_id` in the body. A non-2xx status or an unreadable body becomes an
/// [OAuth2AuthorizationException]; an inactive token is returned as
/// `active == false` rather than thrown, because the caller decides how to
/// report it.
///
/// ### See also
/// - [OpaqueTokenIntrospector] — the contract.
/// - [OAuth2ClientRegistration] — where the endpoint and credentials usually
///   come from.
/// {@endtemplate}
final class DefaultOpaqueTokenIntrospector implements OpaqueTokenIntrospector {
  /// Introspection endpoint.
  final Uri introspectionUri;

  /// Client identifier sent to the endpoint.
  final String clientId;

  /// Client secret; empty for a public client.
  final String clientSecret;

  final http.Client _httpClient;

  /// {@macro default_opaque_token_introspector}
  ///
  /// ### Parameters
  /// - [introspectionUri] and [clientId] — required endpoint identity.
  /// - [clientSecret] — secret; defaults to empty, which disables Basic auth.
  /// - [httpClient] — transport; defaults to a new [http.Client].
  DefaultOpaqueTokenIntrospector({
    required this.introspectionUri,
    required this.clientId,
    this.clientSecret = '',
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  /// Builds an introspector from [registration].
  ///
  /// ### Parameters
  /// - [registration] — supplies the introspection endpoint and credentials.
  /// - [httpClient] — optional transport.
  ///
  /// ### Returns
  /// A configured introspector.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the registration has no introspection
  /// endpoint.
  factory DefaultOpaqueTokenIntrospector.fromRegistration(
    OAuth2ClientRegistration registration, {
    http.Client? httpClient,
  }) {
    final uri = registration.provider.introspectionUri;
    if (uri == null) {
      throw IllegalArgumentException(
        'registration: Provider ${registration.provider.name} has no '
        'introspection endpoint',
      );
    }
    return DefaultOpaqueTokenIntrospector(
      introspectionUri: uri,
      clientId: registration.clientId,
      clientSecret: registration.clientSecret,
      httpClient: httpClient,
    );
  }

  @override
  Future<OAuth2TokenIntrospection> introspect(String token) async {
    if (token.isEmpty) {
      throw BadCredentialsException('Opaque token must not be empty');
    }

    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/x-www-form-urlencoded',
    };
    final body = <String, String>{'token': token};
    if (clientSecret.isNotEmpty) {
      headers['Authorization'] = 'Basic '
          '${base64.encode(utf8.encode('$clientId:$clientSecret'))}';
    } else {
      body['client_id'] = clientId;
    }

    final http.Response response;
    try {
      response = await _httpClient.post(
        introspectionUri,
        headers: headers,
        body: body,
      );
    } on Object catch (error) {
      throw OAuth2AuthorizationException(
        'network_error',
        description: 'Token introspection request failed',
        cause: error,
      );
    }

    final payload = _tryDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw OAuth2AuthorizationException(
        'invalid_token',
        description:
            'Introspection endpoint returned status ${response.statusCode}',
      );
    }
    if (payload == null) {
      throw OAuth2AuthorizationException(
        'invalid_token',
        description: 'Introspection endpoint returned an unreadable body',
      );
    }
    return OAuth2TokenIntrospection.fromJson(payload);
  }

  /// Decodes a JSON object, returning `null` when the body is not one.
  static Map<String, Object?>? _tryDecode(String body) {
    if (body.isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// {@template opaque_token_authentication_token}
/// An [Authentication] for a bearer token that must be introspected.
///
/// The unauthenticated form carries only the raw token; the authenticated form
/// carries the server's [introspection] as principal and the authorities
/// derived from it. Trust follows the same one-way rule as the other tokens in
/// the package: only [OpaqueTokenAuthenticationToken.authenticated] grants it,
/// and the `updateAuthenticated` method can only revoke.
///
/// ### See also
/// - [OpaqueTokenAuthenticationProvider] — verifies it.
/// - [OAuth2TokenIntrospection] — the server answer.
/// {@endtemplate}
class OpaqueTokenAuthenticationToken with EqualsAndHashCode
    implements Authentication {
  /// The raw opaque token, or `null` after [eraseCredentials].
  String? token;

  /// The introspection answer; `null` until verified.
  final OAuth2TokenIntrospection? introspection;

  final Object? principal;
  @override
  Object? obtainPrincipal() => principal;

  @override
  Object? obtainCredentials() => token;

  final Set<GrantedAuthority> authorities;
  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  final Object? details;
  @override
  Object? obtainDetails() => details;

  bool _isAuthenticated;

  @override
  bool isAuthenticated() => _isAuthenticated;

  @override
  void updateAuthenticated(bool value) {
    checkAuthenticationRevocation(value);
    _isAuthenticated = false;
  }

  /// Creates an unverified token request.
  ///
  /// ### Parameters
  /// - [token] — the raw bearer token.
  /// - [details] — optional request context.
  OpaqueTokenAuthenticationToken.unauthenticated(
    this.token, {
    this.details,
  })  : introspection = null,
        principal = null,
        authorities = const {},
        _isAuthenticated = false;

  /// Creates a verified token.
  ///
  /// ### Parameters
  /// - [introspection] — the active server answer.
  /// - [principal] — the authenticated identity; the introspection is used
  ///   when omitted.
  /// - [authorities] — granted authorities, copied unmodifiable.
  /// - [token] — optional raw token kept for credential reporting.
  /// - [details] — optional request context.
  OpaqueTokenAuthenticationToken.authenticated({
    required this.introspection,
    Object? principal,
    Set<GrantedAuthority> authorities = const {},
    this.token,
    this.details,
  })  : principal = principal ?? introspection,
        authorities = Set.unmodifiable(authorities),
        _isAuthenticated = true;

  /// The subject, username, client id or `'opaque'`.
  @override
  String obtainName() =>
      introspection?.subject ??
      introspection?.username ??
      introspection?.clientId ??
      'opaque';

  @override
  void eraseCredentials() {
    token = null;
  }

  /// Contributes the verified identity to equality and hashing.
  ///
  /// [token] is excluded because it is a mutable secret.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
        runtimeType,
        principal,
        introspection,
        authorities,
        isAuthenticated(),
        details,
      ];
}

/// {@template opaque_token_authentication_provider}
/// [AuthenticationProvider] that verifies [OpaqueTokenAuthenticationToken]s by
/// introspection.
///
/// This is the opaque-token counterpart of `OAuth2ResourceServer`: register it
/// in the same `ProviderManager` when the resource server accepts tokens that
/// are not JWTs. It supports only opaque-token authentications, so a JWT
/// request still reaches the JWT provider and vice versa.
///
/// - An inactive introspection is rejected with [BadCredentialsException];
///   an expired one is rejected the same way.
/// - Authorities come from the scopes and the `roles` claim through
///   [OAuth2TokenIntrospection.authorities].
///
/// ### See also
/// - [OpaqueTokenIntrospector] — the verification seam.
/// - [OAuth2TokenIntrospection] — the verified principal.
/// {@endtemplate}
final class OpaqueTokenAuthenticationProvider implements AuthenticationProvider {
  /// Introspector used to verify tokens.
  final OpaqueTokenIntrospector introspector;

  /// Prefix applied to scope authorities.
  final String scopeAuthorityPrefix;

  /// {@macro opaque_token_authentication_provider}
  ///
  /// ### Parameters
  /// - [introspector] — verifies tokens.
  /// - [scopeAuthorityPrefix] — prefix for scopes; defaults to `SCOPE_`.
  const OpaqueTokenAuthenticationProvider({
    required this.introspector,
    this.scopeAuthorityPrefix = 'SCOPE_',
  });

  @override
  bool supports(Authentication authentication) =>
      authentication is OpaqueTokenAuthenticationToken;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! OpaqueTokenAuthenticationToken) return null;
    final token = authentication.token;
    if (token == null || token.isEmpty) {
      throw BadCredentialsException('Opaque token must not be empty');
    }

    final introspection = await introspector.introspect(token);
    if (!introspection.active) {
      throw BadCredentialsException('Opaque token is not active');
    }
    if (introspection.isExpired()) {
      throw BadCredentialsException('Opaque token has expired');
    }

    return OpaqueTokenAuthenticationToken.authenticated(
      introspection: introspection,
      authorities:
          introspection.authorities(scopeAuthorityPrefix: scopeAuthorityPrefix),
      token: token,
      details: authentication.details,
    );
  }
}
