import 'package:jetleaf_security/core.dart';

/// {@template oauth2_user_authorities_mapper}
/// Strategy that turns the authorities derived from an OAuth2 login into the
/// final authorities of the authenticated user.
///
/// The callback filter derives a base set from the granted scopes
/// (`SCOPE_<scope>`) and hands it to the mapper. An application can then add
/// its own roles, translate provider groups, or drop scopes it does not want to
/// expose to authorization rules.
///
/// Implementations must return a new set and must not assume the input is
/// mutable.
///
/// ### See also
/// - [SimpleOAuth2UserAuthoritiesMapper] - the default.
/// {@endtemplate}
abstract interface class OAuth2UserAuthoritiesMapper {
  /// {@template oauth2_user_authorities_mapper.map_authorities}
  /// Maps the base [authorities] to the authorities of the authenticated user.
  ///
  /// ### Parameters
  /// - [authorities] - the unmodifiable set derived from the token response.
  ///
  /// ### Returns
  /// The authorities to attach to the `OAuth2AuthenticationToken`.
  /// {@endtemplate}
  Set<GrantedAuthority> mapAuthorities(Set<GrantedAuthority> authorities);
}

/// {@template simple_oauth2_user_authorities_mapper}
/// [OAuth2UserAuthoritiesMapper] that keeps the base authorities and adds a
/// fixed set.
///
/// With no [additionalAuthorities] it is the identity mapper, which is the
/// callback filter's default. Supplying roles here is the shortest way to give
/// every OAuth2 user a baseline authority such as `ROLE_USER`.
///
/// ### See also
/// - [OAuth2UserAuthoritiesMapper] - the contract.
/// {@endtemplate}
final class SimpleOAuth2UserAuthoritiesMapper implements OAuth2UserAuthoritiesMapper {
  /// Authorities added after the base set.
  final Set<GrantedAuthority> additionalAuthorities;

  /// {@macro simple_oauth2_user_authorities_mapper}
  ///
  /// ### Parameters
  /// - [additionalAuthorities] - authorities to add; stored unmodifiable and
  ///   defaults to none.
  SimpleOAuth2UserAuthoritiesMapper({
    Set<GrantedAuthority> additionalAuthorities = const {},
  }) : additionalAuthorities = Set.unmodifiable(additionalAuthorities);

  @override
  Set<GrantedAuthority> mapAuthorities(Set<GrantedAuthority> authorities) =>
      {...authorities, ...additionalAuthorities};
}
