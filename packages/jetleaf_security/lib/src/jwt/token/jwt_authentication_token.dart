import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';
import './jwt_claims_set.dart';

/// {@template jwt_authentication_token}
/// An [Authentication] representing either a bearer JWT awaiting verification
/// or an authenticated JWT principal carrying decoded [claims].
///
/// Trust is granted only by [JwtAuthenticationToken.authenticated]. The
/// unauthenticated constructor holds the raw compact token and no claims; a
/// provider verifies the signature and claims before issuing an authenticated
/// instance with the same token (or with the token omitted).
///
/// - **Revocation-only method:** `updateAuthenticated` cannot grant trust. Setting
///   it to `true` throws through [checkAuthenticationRevocation], and setting
///   it to `false` always revokes.
/// - **Authority safety:** authenticated instances take an unmodifiable copy of
///   the granted authorities.
/// - **Credential erasure:** [eraseCredentials] clears the raw token; decoded
///   claims and authorities remain available for authorization decisions.
///
/// ### See also
/// - `JwtTokenProvider` — creates and verifies these tokens.
/// - `OAuth2ResourceServer` — converts bearer JWT scopes into authorities.
///
/// ### Example
/// ```dart
/// final bearer = JwtAuthenticationToken.unauthenticated(compactJwt);
/// final verified = JwtAuthenticationToken.authenticated(
///   claims: claims,
///   principal: claims.obtainSubject(),
///   authorities: {SimpleGrantedAuthority('ROLE_USER')},
/// );
/// ```
/// {@endtemplate}
class JwtAuthenticationToken with EqualsAndHashCode implements Authentication {
  /// The raw compact JWT string, or `null` after [eraseCredentials].
  String? token;

  /// Decoded and verified claims; `null` until verification succeeds.
  final JwtClaimsSet? claims;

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

  /// {@template jwt_authentication_token.unauthenticated}
  /// Creates a bearer JWT request that has not been verified yet.
  ///
  /// ### Parameters
  /// - [token] — the raw compact JWT string from the request.
  /// - [details] — optional request context such as an IP address or session ID.
  ///
  /// ### Returns
  /// An instance with no principal, no claims, no authorities, and
  /// `isAuthenticated() == false`.
  /// {@endtemplate}
  /// {@macro jwt_authentication_token}
  JwtAuthenticationToken.unauthenticated(
    this.token, {
    this.details,
  })  : claims = null,
        principal = null,
        authorities = const {},
        _isAuthenticated = false;

  /// {@template jwt_authentication_token.authenticated}
  /// Creates a verified, authenticated JWT principal.
  ///
  /// Only this factory can grant trust; the [updateAuthenticated] method is
  /// revoke-only.
  ///
  /// ### Parameters
  /// - [claims] — the validated claims set from the verified token.
  /// - [principal] — the authenticated identity, typically the `sub` claim.
  /// - [token] — optional raw token kept for credential reporting; it is
  ///   cleared by [eraseCredentials].
  /// - [authorities] — granted authorities, copied into an unmodifiable set.
  /// - [details] — optional request context.
  ///
  /// ### Returns
  /// An instance with `isAuthenticated() == true`.
  /// {@endtemplate}
  /// {@macro jwt_authentication_token}
  JwtAuthenticationToken.authenticated({
    required this.claims,
    required this.principal,
    this.token,
    Set<GrantedAuthority> authorities = const {},
    this.details,
  })  : authorities = Set.unmodifiable(authorities),
        _isAuthenticated = true;

  /// The subject from [claims], the string form of [principal], or `''`.
  @override
  String obtainName() => claims?.obtainSubject() ?? principal?.toString() ?? '';

  /// {@template jwt_authentication_token.erase_credentials}
  /// Clears the raw JWT from memory after authentication completes.
  ///
  /// Verified [claims], [principal], and [authorities] are retained so
  /// authorization can still evaluate the request.
  /// {@endtemplate}
  @override
  void eraseCredentials() {
    token = null;
  }

  @override
  String toString() => 'JwtAuthenticationToken(subject: ${obtainName()}, authenticated: $isAuthenticated, authorities: $authorities)';

  /// Contributes the verified token identity to equality and hashing.
  ///
  /// [token] is excluded because it is a mutable secret.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    principal,
    claims,
    authorities,
    isAuthenticated(),
    details,
  ];
}

/// {@template jwt_granted_authorities_converter}
/// Derives [GrantedAuthority] values from a verified JWT.
///
/// This is the extension seam for applications whose roles or scopes live in
/// non-standard claims: implement it and hand the instance to
/// [JwtTokenProvider] instead of relying on the default.
///
/// ### See Also
/// - [DefaultJwtGrantedAuthoritiesConverter] — the built-in claim reader.
/// {@endtemplate}
abstract interface class JwtGrantedAuthoritiesConverter {
  /// {@template jwt_granted_authorities_converter.convert}
  /// Converts [claims] into authorities.
  ///
  /// ### Parameters
  /// - [claims] — a claims set whose signature was already verified.
  ///
  /// ### Returns
  /// The authorities, possibly empty. Callers must never infer authorization
  /// from an unverified claims set.
  /// {@endtemplate}
  Set<GrantedAuthority> convert(JwtClaimsSet claims);
}

/// {@template default_jwt_granted_authorities_converter}
/// The default [JwtGrantedAuthoritiesConverter].
///
/// Reads one claim ([claimName], `roles` by default). A list is mapped entry by
/// entry; a non-empty string is split on whitespace and commas. Every value is
/// prefixed with [authorityPrefix] (empty by default). Missing or unexpected
/// shapes produce an empty set.
///
/// ### Example
/// ```dart
/// const converter = DefaultJwtGrantedAuthoritiesConverter(
///   claimName: 'scope',
///   authorityPrefix: 'SCOPE_',
/// );
/// final authorities = converter.convert(claims);
/// ```
/// {@endtemplate}
final class DefaultJwtGrantedAuthoritiesConverter
    implements JwtGrantedAuthoritiesConverter {
  /// The claim holding roles or scopes.
  final String claimName;

  /// Prefix applied to every authority.
  final String authorityPrefix;

  /// {@macro default_jwt_granted_authorities_converter}
  const DefaultJwtGrantedAuthoritiesConverter({
    this.claimName = 'roles',
    this.authorityPrefix = '',
  });

  @override
  Set<GrantedAuthority> convert(JwtClaimsSet claims) {
    final raw = claims.claims[claimName];
    final values = <String>[];
    if (raw is List) {
      values.addAll(raw.map((value) => value.toString()));
    } else if (raw is String && raw.isNotEmpty) {
      values.addAll(raw.split(RegExp(r'[\s,]+')).where((value) => value.isNotEmpty));
    }
    return values
        .map((value) => SimpleGrantedAuthority('$authorityPrefix$value'))
        .toSet();
  }
}

/// {@template jwt_authentication_converter}
/// Builds an authenticated [JwtAuthenticationToken] from verified claims.
///
/// Separating conversion from verification lets an application choose the
/// principal shape and the authorities mapping without reimplementing the
/// decoder. The default uses the claims map as principal and delegates
/// authorities to a [JwtGrantedAuthoritiesConverter].
///
/// ### See Also
/// - [DefaultJwtAuthenticationConverter] — the built-in implementation.
/// {@endtemplate}
abstract interface class JwtAuthenticationConverter {
  /// {@template jwt_authentication_converter.convert}
  /// Converts [claims] into an authenticated token.
  ///
  /// ### Parameters
  /// - [claims] — verified claims.
  /// - [token] — the raw compact token, kept for credential reporting.
  /// - [details] — request context carried from the inbound authentication.
  ///
  /// ### Returns
  /// An authenticated [JwtAuthenticationToken].
  /// {@endtemplate}
  JwtAuthenticationToken convert(JwtClaimsSet claims, {String? token, Object? details});
}

/// {@template default_jwt_authentication_converter}
/// The default [JwtAuthenticationConverter].
///
/// Uses the claims map as principal so `principal.<claim>` paths resolve in
/// authorization expressions, and `name` still resolves to the subject. When
/// no [authoritiesConverter] is supplied it uses a default
/// [DefaultJwtGrantedAuthoritiesConverter].
/// {@endtemplate}
final class DefaultJwtAuthenticationConverter implements JwtAuthenticationConverter {
  /// The converter used for authorities, or `null` for the default.
  final JwtGrantedAuthoritiesConverter? authoritiesConverter;

  /// {@macro default_jwt_authentication_converter}
  const DefaultJwtAuthenticationConverter({this.authoritiesConverter});

  @override
  JwtAuthenticationToken convert(JwtClaimsSet claims, {String? token, Object? details}) {
    final converter = authoritiesConverter ?? const DefaultJwtGrantedAuthoritiesConverter();
    return JwtAuthenticationToken.authenticated(
      claims: claims,
      principal: claims.claims,
      token: token,
      authorities: converter.convert(claims),
      details: details,
    );
  }
}