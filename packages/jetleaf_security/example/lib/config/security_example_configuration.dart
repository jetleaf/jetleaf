import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

/// Declares the security Pods the example runner consumes.
///
/// Every Pod is a default an application could replace: the password encoder,
/// the user store, the DAO provider and its manager, the JWT service, the ACL
/// service and the session registry.
@Configuration()
final class SecurityExampleConfiguration {
  /// Creates the configuration.
  const SecurityExampleConfiguration();

  /// Password encoder with `{id}`-prefixed, upgradeable hashes.
  @Pod()
  PasswordEncoder passwordEncoder() => PasswordEncoderFactories.createDelegatingPasswordEncoder();

  /// In-memory users, with a pre-hashed password for `alice`.
  @Pod()
  UserDetailsService userDetailsService(PasswordEncoder encoder) => InMemoryUserDetailsManager([
    SecurityUser(
      username: 'alice',
      password: encoder.encode('s3cret'),
      authorities: {SimpleGrantedAuthority('ROLE_USER')},
    ),
    SecurityUser(
      username: 'admin',
      password: encoder.encode('admin-pass'),
      authorities: {SimpleGrantedAuthority('ROLE_ADMIN')},
    ),
  ]);

  /// Provider that validates username/password tokens against the user store.
  @Pod()
  DaoAuthenticationProvider daoAuthenticationProvider(
    UserDetailsService userDetailsService,
    PasswordEncoder passwordEncoder,
  ) =>
      DaoAuthenticationProvider(
        userDetailsService: userDetailsService,
        passwordEncoder: passwordEncoder,
      );

  /// Manager that drives the DAO provider.
  @Pod()
  ProviderManager authenticationManager(DaoAuthenticationProvider provider) => ProviderManager([provider]);

  /// HMAC-signed JWT service used to issue and verify access tokens.
  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
    secret: 'change-me-in-a-real-application-please',
    issuer: 'https://example.jetleaf.dev',
    audience: 'security-example',
  );

  /// ACL storage and read/write operations.
  @Pod()
  AclService aclService() => InMemoryAclService();

  /// Tracks sessions per principal.
  @Pod()
  SessionRegistry sessionRegistry() => InMemorySessionRegistry();
}
