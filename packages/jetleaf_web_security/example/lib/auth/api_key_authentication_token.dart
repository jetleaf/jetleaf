import 'package:jetleaf_security/core.dart';

/// A custom credential type used to demonstrate provider extensibility.
///
/// Clients send it as an `X-Api-Key` header; [ApiKeyAuthenticationProvider]
/// verifies it and returns an authenticated instance.
final class ApiKeyAuthenticationToken implements Authentication {
  ApiKeyAuthenticationToken.unauthenticated(this.credentials, {this.details})
      : principal = null,
        authorities = const {},
        _isAuthenticated = false;

  ApiKeyAuthenticationToken.authenticated({
    required this.principal,
    required this.authorities,
    this.details,
  })  : credentials = null,
        _isAuthenticated = true;

  final Object? principal;
  @override
  Object? obtainPrincipal() => principal;

  Object? credentials;
  @override
  Object? obtainCredentials() => credentials;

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

  @override
  String obtainName() => principal?.toString() ?? 'api-key-client';

  @override
  void eraseCredentials() => credentials = null;
}