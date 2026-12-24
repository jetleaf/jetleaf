import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../core/identity/authentication_trust_resolver.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/user/user_details.dart';

/// Authentication produced from a remember-me cookie rather than an
/// interactive login.
///
/// The token is authenticated but carries the [RememberMeAuthentication]
/// marker, so [AuthenticationTrustResolver.isFullyAuthenticated] reports it as
/// not fully authenticated. Sensitive operations can therefore demand a fresh
/// password while ordinary pages accept the remembered identity.
///
/// ### Contract and invariants
/// - [key] identifies the remember-me configuration that produced the token; a
///   provider must reject a token with a different key.
/// - [obtainCredentials] is always `null`; a cookie is not a password and must not be
///   replayed as one.
/// - Trust can only be granted by the named constructor; the
///   [updateAuthenticated] method can revoke it but never grant it.
/// - [eraseCredentials] is a no-op because there are no credentials to erase.
///
/// ### Example
/// ```dart
/// final token = RememberMeAuthenticationToken.authenticated(
///   key: 'remember-me-key',
///   principal: user,
///   authorities: user.obtainAuthorities(),
/// );
/// print(token.isAuthenticated()); // true
/// ```
///
/// ### See also
/// - [RememberMeAuthentication]
/// - `RememberMeServices`
/// - `RememberMeAuthenticationFilter`
class RememberMeAuthenticationToken with EqualsAndHashCode implements RememberMeAuthentication {
  /// Configuration key that issued this token.
  final Object key;

  final Object? principal;
  @override
  Object? obtainPrincipal() => principal;

  final Set<GrantedAuthority> authorities;
  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  final Object? details;
  @override
  Object? obtainDetails() => details;

  /// Backing flag returned by [isAuthenticated].
  bool _isAuthenticated;

  /// Creates a trusted token from a verified remember-me cookie.
  ///
  /// ### Parameters
  /// - [key]: identifier of the issuing remember-me configuration.
  /// - [principal]: the loaded user identity.
  /// - [authorities]: the authorities granted to that identity.
  /// - [details]: optional request details.
  RememberMeAuthenticationToken.authenticated({
    required this.key,
    required this.principal,
    Set<GrantedAuthority> authorities = const {},
    this.details,
  })  : authorities = Set.unmodifiable(authorities),
        _isAuthenticated = true;

  @override
  Object? obtainCredentials() => null;

  @override
  bool isAuthenticated() => _isAuthenticated;

  @override
  void updateAuthenticated(bool value) {
    checkAuthenticationRevocation(value);
    _isAuthenticated = false;
  }

  @override
  void eraseCredentials() {}

  @override
  String obtainName() {
    final p = principal;
    if (p is UserDetails) return p.obtainUsername();
    return p?.toString() ?? '';
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, key, principal, authorities, details];
}
