import '../../core/identity/granted_authority.dart';
import '../../filter/authentication/anonymous_authentication_filter.dart';
import './authentication_configurer_orders.dart';
import '../core/security_configurer.dart';
import '../core/security_filter_chain_builder.dart';

/// Configures the anonymous principal for the chain.
///
/// An anonymous authentication keeps downstream code free of null checks while
/// remaining distinguishable from a real identity. The configurer replaces the
/// builder's default [AnonymousAuthenticationFilter] contributor so the filter
/// can be disabled or customized.
///
/// ### Contract and invariants
/// - Anonymous support is enabled by default.
/// - [disable] removes the filter entirely; combined with
///   `anyRequest().authenticated()` an unauthenticated request then fails at
///   the authorization gate because no principal exists.
/// - The key identifies the synthetic token to the trust resolver.
///
/// ### Example
/// ```dart
/// HttpSecurity()..anonymous((anonymous) => anonymous.disable());
/// ```
///
/// ### See also
/// - [AnonymousAuthenticationFilter]
/// - `AnonymousAuthenticationToken`
class AnonymousConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
  bool _enabled = true;
  String _key = 'jetleafAnonymousAuthenticationToken';
  Object _principal = 'anonymousUser';
  Set<GrantedAuthority>? _authorities;

  @override
  int get order => AuthenticationConfigurerOrders.anonymous;

  @override
  void configure(SecurityFilterChainBuilder object) {
    object.contributeFilter(
      AnonymousAuthenticationFilter,
      () => _enabled
          ? AnonymousAuthenticationFilter(
              key: _key,
              principal: _principal,
              authorities: _authorities,
            )
          : null,
    );
  }

  /// Disables anonymous authentication.
  void disable() {
    _enabled = false;
  }

  /// Enables anonymous authentication.
  void enable() {
    _enabled = true;
  }

  /// Sets the token key used by the trust resolver.
  ///
  /// ### Parameters
  /// - [key]: the anonymous token key.
  void key(String key) {
    _key = key;
  }

  /// Sets the anonymous principal name.
  ///
  /// ### Parameters
  /// - [principal]: the principal installed on the token.
  void principal(Object principal) {
    _principal = principal;
  }

  /// Sets the anonymous authorities.
  ///
  /// ### Parameters
  /// - [authorities]: the authorities; `null` keeps the filter default of
  ///   `ROLE_ANONYMOUS`.
  void authorities(Set<GrantedAuthority> authorities) {
    _authorities = authorities;
  }
}
