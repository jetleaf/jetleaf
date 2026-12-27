import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import '../../core/identity/authentication.dart';
import '../../core/identity/granted_authority.dart';
import '../../core/user/user_details.dart';

/// {@template username_password_authentication_token}
/// An [Authentication] implementation for presenting a username and password.
///
/// A token begins life untrusted and carries the raw credentials supplied by a
/// client. Only the [UsernamePasswordAuthenticationToken.authenticated]
/// constructor grants trust by populating authorities; the
/// [updateAuthenticated] method is revoke-only and throws when asked to grant
/// trust.
///
/// ### Contract and invariants
/// - [UsernamePasswordAuthenticationToken.unauthenticated] produces a token
///   with an empty authority set and `isAuthenticated() == false`.
/// - [UsernamePasswordAuthenticationToken.authenticated] produces a token with
///   an unmodifiable authority set and `isAuthenticated() == true`.
/// - Calling [updateAuthenticated] with `true` throws an [IllegalArgumentException];
///   calling it with `false` revokes trust permanently.
/// - [eraseCredentials] clears the stored password but leaves the principal and
///   authorities intact.
/// - [obtainName] prefers [UserDetails.obtainUsername] when the principal is a
///   [UserDetails], falling back to the principal's string representation.
///
/// ### Example
/// ```dart
/// final attempt = UsernamePasswordAuthenticationToken.unauthenticated(
///   principal: 'alice',
///   credentials: 's3cret',
/// );
/// print(attempt.isAuthenticated()); // false
///
/// final trusted = UsernamePasswordAuthenticationToken.authenticated(
///   principal: attempt.principal,
///   authorities: {const SimpleGrantedAuthority('ROLE_USER')},
/// );
/// print(trusted.isAuthenticated()); // true
/// ```
/// {@endtemplate}
class UsernamePasswordAuthenticationToken with EqualsAndHashCode implements Authentication {
  /// The identity being authenticated, typically a username or [UserDetails].
  final Object? principal;
  @override
  Object? obtainPrincipal() => principal;

  /// The password or other secret proving the principal's identity.
  Object? credentials;
  @override
  Object? obtainCredentials() => credentials;

  /// The authorities granted to the principal.
  final Set<GrantedAuthority> authorities;
  @override
  Set<GrantedAuthority> obtainAuthorities() => authorities;

  /// Optional request-specific details such as an IP address or session id.
  final Object? details;
  @override
  Object? obtainDetails() => details;

  /// {@template username_password_authentication_token._is_authenticated}
  /// Backing field for the token's authentication flag.
  ///
  /// Only a named constructor may set it to `true`; the setter can only clear
  /// it by delegating to [checkAuthenticationRevocation].
  /// {@endtemplate}
  bool _isAuthenticated;

  @override
  bool isAuthenticated() => _isAuthenticated;

  @override
  void updateAuthenticated(bool value) {
    checkAuthenticationRevocation(value);
    _isAuthenticated = false;
  }

  /// Creates an unauthenticated token with [principal] and [credentials].
  ///
  /// The token carries no authorities until an authentication provider verifies
  /// the credentials and produces an authenticated token.
  ///
  /// ### Parameters
  /// - [principal] — the claimed identity, such as a username.
  /// - [credentials] — the raw secret to verify.
  /// - [details] — optional contextual information about the request.
  ///
  /// ### Returns
  /// A token whose [isAuthenticated] returns `false` and whose authorities are empty.
  /// {@macro username_password_authentication_token}
  UsernamePasswordAuthenticationToken.unauthenticated({
    required this.principal,
    required this.credentials,
    this.details,
  })  : authorities = const {}, _isAuthenticated = false;

  /// Creates an authenticated token with granted [authorities].
  ///
  /// Use this constructor only after credentials have been verified. The
  /// supplied credential value is typically `null` so the raw password does not
  /// outlive verification.
  ///
  /// ### Parameters
  /// - [principal] — the verified identity, often the loaded [UserDetails].
  /// - [credentials] — optional credential value; pass `null` to avoid retaining
  ///   the raw password.
  /// - [authorities] — the granted authorities, copied into an unmodifiable set.
  /// - [details] — optional contextual information about the request.
  ///
  /// ### Returns
  /// A token whose [isAuthenticated] returns `true`.
  /// {@macro username_password_authentication_token}
  UsernamePasswordAuthenticationToken.authenticated({
    required this.principal,
    this.credentials,
    Set<GrantedAuthority> authorities = const {},
    this.details,
  })  : authorities = Set.unmodifiable(authorities), _isAuthenticated = true;

  /// Returns the principal's username, or its string representation.
  ///
  /// ### Returns
  /// [UserDetails.obtainUsername] when [principal] is a [UserDetails]; otherwise the
  /// principal's [Object.toString] result, or an empty string when there is no
  /// principal.
  @override
  String obtainName() {
    final p = principal;
    if (p is UserDetails) {
      return p.obtainUsername();
    }

    return p?.toString() ?? '';
  }

  /// Clears the stored credentials.
  ///
  /// The principal, authorities, details, and authentication state are left
  /// untouched. Calling this method more than once is harmless.
  @override
  void eraseCredentials() {
    credentials = null;
  }

  @override
  String toString() => 'UsernamePasswordAuthenticationToken(principal: ${obtainName()}, authenticated: $isAuthenticated, authorities: $authorities)';

  /// Contributes the stable token identity to equality and hashing.
  ///
  /// [credentials] is excluded because it is a mutable secret, and
  /// the authentication flag is excluded because it is mutable: revoking trust must
  /// not change the hash of a token already stored in a set or map.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    principal,
    authorities,
    details,
  ];
}