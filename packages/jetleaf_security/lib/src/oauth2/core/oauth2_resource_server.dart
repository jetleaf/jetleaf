import '../../authentication/core/authentication_provider.dart';
import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';
import '../../jwt/keys/jwk_set_source.dart';
import '../../jwt/algorithms/jws_algorithms.dart';
import '../../jwt/token/jwt_authentication_token.dart';
import '../../jwt/token/jwt_claims_set.dart';
import '../../jwt/codec/jwt_decoder.dart';
import '../../jwt/token/jwt_validator.dart';

/// {@template oauth2_resource_server}
/// OAuth2 resource-server support for bearer JWT verification.
///
/// The server delegates all cryptographic work to a [JwtDecoder] — typically
/// one backed by a remote JWKS endpoint — and converts the verified `scope`,
/// `scp`, and `roles` claims into [GrantedAuthority] instances. The decoder's
/// algorithm allowlist, key filtering, signature check, and claim validation
/// all run before any authority is produced.
///
/// - **Fail-closed:** an empty bearer token is rejected, a failed decode throws
///   an [AuthenticationException], and unsupported authentication objects are
///   ignored by returning `null`.
/// - **Scope mapping:** space- or list-valued scopes receive
///   [scopeAuthorityPrefix] (default `SCOPE_`); roles are taken verbatim.
/// - **No local signing:** this component only verifies tokens issued by an
///   authorization server.
///
/// ### See also
/// - [DartJwtDecoder] — the decoder used by the JWKS convenience factory.
/// - [JwtAuthenticationToken] — the authentication object produced here.
///
/// ### Example
/// ```dart
/// final server = OAuth2ResourceServer.withJwkSetUri(
///   Uri.parse('https://issuer.example.com/jwks'),
///   expectedIssuer: 'https://issuer.example.com',
///   expectedAudience: 'orders-api',
/// );
/// final authentication = await server.authenticateBearer(compactJwt);
/// ```
/// {@endtemplate}
class OAuth2ResourceServer implements AuthenticationProvider {
  /// Decoder used to verify incoming bearer tokens.
  final JwtDecoder jwtDecoder;

  /// Prefix applied to extracted scopes. Defaults to `'SCOPE_'`.
  final String scopeAuthorityPrefix;

  /// {@macro oauth2_resource_server}
  ///
  /// ### Parameters
  /// - [jwtDecoder] — verifies signatures and validates claims.
  /// - [scopeAuthorityPrefix] — prefix prepended to each scope-derived
  ///   authority.
  const OAuth2ResourceServer({
    required this.jwtDecoder,
    this.scopeAuthorityPrefix = 'SCOPE_',
  });

  /// {@template oauth2_resource_server.with_jwk_set_uri}
  /// Configures verification against a remote JWKS endpoint.
  ///
  /// Builds a [RemoteJwkSetSource] with the supplied cache lifetime, a
  /// [DartJwtDecoder] whose allowlist is explicitly the asymmetric families
  /// ([JwsAlgorithms.ASYMMETRIC]) so a public document can never be used as an
  /// HMAC secret, and a [JwtValidator] enforcing the optional issuer and
  /// audience plus expiry.
  ///
  /// ### Parameters
  /// - [jwksUri] — the authorization server's JWKS document URL.
  /// - [expectedIssuer] — exact issuer URI to require, or `null`.
  /// - [expectedAudience] — required audience, or `null`.
  /// - [requireIssuer] and [requireAudience] — when `true` (the default) a
  ///   token must carry `iss` and `aud` even if no expected value is set.
  /// - [cacheTtl] — how long fetched keys are cached.
  /// - [scopeAuthorityPrefix] — prefix for scope-derived authorities.
  ///
  /// ### Returns
  /// A configured [OAuth2ResourceServer].
  /// {@endtemplate}
  /// {@macro oauth2_resource_server}
  factory OAuth2ResourceServer.withJwkSetUri(
    Uri jwksUri, {
    String? expectedIssuer,
    String? expectedAudience,
    bool requireIssuer = true,
    bool requireAudience = true,
    Duration cacheTtl = const Duration(minutes: 15),
    String scopeAuthorityPrefix = 'SCOPE_',
  }) {
    final source = RemoteJwkSetSource(jwksUri, cacheTtl: cacheTtl);
    final decoder = DartJwtDecoder.withJwkSet(
      source,
      allowedAlgorithms: JwsAlgorithms.ASYMMETRIC,
      validator: JwtValidator(
        expectedIssuer: expectedIssuer,
        expectedAudience: expectedAudience,
        requireIssuer: requireIssuer,
        requireAudience: requireAudience,
      ),
    );
    return OAuth2ResourceServer(
      jwtDecoder: decoder,
      scopeAuthorityPrefix: scopeAuthorityPrefix,
    );
  }

  /// Whether [authentication] is a [JwtAuthenticationToken].
  @override
  bool supports(Authentication authentication) =>
      authentication is JwtAuthenticationToken;

  /// {@template oauth2_resource_server.authenticate}
  /// Delegates to [authenticateBearer] for JWT bearer requests. Unsupported
  /// requests or tokens with no credentials return `null` so another provider
  /// can be tried.
  /// {@endtemplate}
  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! JwtAuthenticationToken) return null;
    final token = authentication.token;
    if (token == null || token.isEmpty) return null;
    return authenticateBearer(token, details: authentication.details);
  }

  /// {@template oauth2_resource_server.authenticate_bearer}
  /// Verifies a raw bearer [token] and returns an authenticated principal.
  ///
  /// This is a security-critical entry point: the token is passed to
  /// [jwtDecoder], which rejects malformed tokens, unallowed algorithms,
  /// unsuitable keys, invalid signatures, and claim-policy violations before
  /// authorities are extracted. An empty token fails immediately.
  ///
  /// ### Parameters
  /// - [token] — the compact JWT from the `Authorization: Bearer` header.
  /// - [details] — optional request context preserved on the result.
  ///
  /// ### Returns
  /// An authenticated [JwtAuthenticationToken] with the verified claims as its
  /// principal source and the mapped authorities.
  ///
  /// ### Throws
  /// [BadCredentialsException] for an empty token; [AuthenticationException]
  /// for any verification or validation failure.
  ///
  /// ### Example
  /// ```dart
  /// final result = await server.authenticateBearer(
  ///   bearerToken,
  ///   details: requestContext,
  /// );
  /// ```
  /// {@endtemplate}
  Future<JwtAuthenticationToken> authenticateBearer(String token, {
    Object? details,
  }) async {
    if (token.isEmpty) {
      throw BadCredentialsException('Bearer token must not be empty');
    }
    final claims = await jwtDecoder.decode(token);
    final authorities = extractAuthorities(claims);
    return JwtAuthenticationToken.authenticated(
      claims: claims,
      principal: claims.claims,
      token: token,
      authorities: authorities,
      details: details,
    );
  }

  /// {@template oauth2_resource_server.extract_authorities}
  /// Extracts authorities from the `scope`, `scp`, and `roles` claims.
  ///
  /// `scope` is preferred over `scp`, but an empty or unusable `scope` never
  /// shadows a populated `scp`: the first claim that yields at least one value
  /// wins. Each scope value may be a whitespace-separated string or a list of
  /// strings; non-string list entries are ignored. Every scope is prefixed with
  /// [scopeAuthorityPrefix]. `roles` must be a list and entries are added
  /// verbatim. Only pass verified claims to this method.
  ///
  /// ### Parameters
  /// - [claims] — verified claims from the bearer token.
  ///
  /// ### Returns
  /// The mapped authorities, possibly empty.
  /// {@endtemplate}
  Set<GrantedAuthority> extractAuthorities(JwtClaimsSet claims) {
    final authorities = <GrantedAuthority>{};

    for (final scope in _scopeValues(claims)) {
      authorities.add(SimpleGrantedAuthority('$scopeAuthorityPrefix$scope'));
    }

    final roles = claims.claims['roles'];
    if (roles is List) {
      for (final r in roles) {
        authorities.add(SimpleGrantedAuthority(r.toString()));
      }
    }

    return authorities;
  }

  /// Returns the scope entries from `scope`, falling back to `scp`.
  ///
  /// An empty string, an empty list, or a list with no string entries is
  /// treated as absent so the next claim can supply the scopes.
  List<String> _scopeValues(JwtClaimsSet claims) {
    for (final name in const ['scope', 'scp']) {
      final raw = claims.claims[name];
      final values = <String>[];
      if (raw is String) {
        values.addAll(
          raw.split(RegExp(r'\s+')).where((value) => value.isNotEmpty),
        );
      } else if (raw is List) {
        for (final entry in raw) {
          if (entry is String && entry.isNotEmpty) values.add(entry);
        }
      }
      if (values.isNotEmpty) return values;
    }
    return const [];
  }
}