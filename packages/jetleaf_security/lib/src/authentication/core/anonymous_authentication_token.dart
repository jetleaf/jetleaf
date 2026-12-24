import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';
import './authentication_provider.dart';

/// {@template anonymous_authentication_token}
/// An [Authentication] token representing a principal that has not supplied any
/// credentials.
///
/// The token exists so that downstream code always has an [Authentication]
/// object to inspect, even for public endpoints. Its authorities are limited to
/// a single anonymous role, and it is considered "authenticated" only in the
/// narrow sense that the anonymous state has been established — it is never
/// treated as a fully trusted identity by trust-resolving code.
///
/// ### Contract and invariants
/// - The default principal is the literal `'anonymousUser'`.
/// - The default authority set is `ROLE_ANONYMOUS`; a supplied set replaces it.
/// - The authority set is unmodifiable, so callers cannot widen an anonymous
///   identity's privileges after construction.
/// - The token starts out authenticated, but the [updateAuthenticated] method is
///   revoke-only: passing `true` throws an [IllegalArgumentException], while
///   passing `false` permanently revokes trust.
/// - Credentials are always an empty string and cannot be erased any further.
/// - [keyHash] binds the token to the key configured on an
///   [AnonymousAuthenticationProvider], so a token forged outside the filter
///   is rejected by the provider instead of being trusted for its authorities.
///
/// ### Example
/// ```dart
/// final anonymous = AnonymousAuthenticationToken();
/// print(anonymous.name);            // anonymousUser
/// print(anonymous.isAuthenticated()); // true
///
/// final custom = AnonymousAuthenticationToken(
///   principal: 'guest',
///   authorities: {const SimpleGrantedAuthority('ROLE_GUEST')},
/// );
/// print(custom.name); // guest
/// ```
/// {@endtemplate}
class AnonymousAuthenticationToken with EqualsAndHashCode implements Authentication {
  /// The default key hashed into [keyHash] when no key is supplied.
  static const String DEFAULT_KEY = 'jetleafAnonymousAuthenticationToken';

  final Object? principal;
  @override
  Object? obtainPrincipal() => principal;

  @override
  Object? obtainCredentials() => '';

  final Set<GrantedAuthority> authorities;
  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  final Object? details;
  @override
  Object? obtainDetails() => details;

  /// Hash of the key that identifies the anonymous token issuer.
  ///
  /// An [AnonymousAuthenticationProvider] compares this value with the hash of
  /// its configured key before accepting the token. Equality includes the hash,
  /// so tokens issued with different keys are never interchangeable.
  final int keyHash;

  /// {@template anonymous_authentication_token._is_authenticated}
  /// Backing field for the token's authentication flag.
  ///
  /// It begins as `true` because the anonymous identity is a valid established
  /// state; only an explicit revocation can flip it to `false`.
  /// {@endtemplate}
  bool _isAuthenticated = true;

  @override
  bool isAuthenticated() => _isAuthenticated;

  @override
  void updateAuthenticated(bool value) {
    checkAuthenticationRevocation(value);
    _isAuthenticated = false;
  }

  /// {@macro anonymous_authentication_token}
  ///
  /// ### Parameters
  /// - [principal]: the anonymous identity; defaults to `'anonymousUser'`.
  /// - [authorities]: the granted authorities; defaults to `ROLE_ANONYMOUS`.
  /// - [details]: optional request context. When it is a [String] and [key] is
  ///   omitted, it is treated as the key so an `AnonymousAuthenticationFilter`
  ///   configured with a custom key stays in sync with the provider.
  /// - [key]: the issuer key hashed into [keyHash]; defaults to
  ///   [DEFAULT_KEY].
  AnonymousAuthenticationToken({
    this.principal = 'anonymousUser',
    Set<GrantedAuthority>? authorities,
    this.details,
    String? key,
  })  : keyHash = (key ?? (details is String ? details : DEFAULT_KEY)).hashCode,
        authorities = Set.unmodifiable(authorities ?? {const SimpleGrantedAuthority('ROLE_ANONYMOUS')});

  @override
  String obtainName() => principal?.toString() ?? 'anonymousUser';

  @override
  void eraseCredentials() {}

  @override
  String toString() => 'AnonymousAuthenticationToken(principal: ${obtainName()})';

  /// Contributes the stable token identity to equality and hashing.
  ///
  /// The constant [obtainCredentials] value is excluded as a secret placeholder and
  /// the mutable authentication flag is excluded so revoking trust cannot
  /// change the hash of an object already stored in a set or map.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    principal,
    authorities,
    keyHash,
    details,
  ];
}

/// {@template anonymous_authentication_provider}
/// [AuthenticationProvider] that accepts only anonymous tokens issued with the
/// configured [key].
///
/// An [AnonymousAuthenticationToken] reports `isAuthenticated() == true`, so
/// without a check any code could construct one with elevated authorities and
/// have it treated as an established identity. The provider closes that hole by
/// comparing the token's [AnonymousAuthenticationToken.keyHash] with the hash of
/// [key]; a mismatch is a credential failure, not a silent pass.
///
/// ### Contract and invariants
/// - [supports] accepts [AnonymousAuthenticationToken] and its subclasses.
/// - [authenticate] returns `null` for unsupported tokens.
/// - A key mismatch throws [BadCredentialsException].
/// - On success it returns a fresh token carrying the same principal,
///   authorities and details, re-keyed with [key].
///
/// ### Example
/// ```dart
/// final provider = AnonymousAuthenticationProvider(key: 'my-anonymous-key');
/// final token = AnonymousAuthenticationToken(key: 'my-anonymous-key');
/// final trusted = await provider.authenticate(token);
/// ```
///
/// ### See also
/// - [AnonymousAuthenticationToken] — the token this provider validates.
/// {@endtemplate}
final class AnonymousAuthenticationProvider implements AuthenticationProvider {
  /// The key an anonymous token must have been issued with.
  final String key;

  /// {@macro anonymous_authentication_provider}
  const AnonymousAuthenticationProvider({this.key = AnonymousAuthenticationToken.DEFAULT_KEY});

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! AnonymousAuthenticationToken) {
      return null;
    }
    if (authentication.keyHash != key.hashCode) {
      throw BadCredentialsException('Provided anonymous authentication token key does not match');
    }
    return AnonymousAuthenticationToken(
      principal: authentication.principal,
      authorities: authentication.authorities,
      details: authentication.details,
      key: key,
    );
  }

  @override
  bool supports(Authentication authentication) => authentication is AnonymousAuthenticationToken;
}