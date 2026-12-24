import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_security/core.dart';

/// Endpoints used by the OAuth2 login flow.
@RestController()
class OAuthController {
  /// Landing page after OAuth2 login.
  @GetMapping(path: '/oauth/home')
  Future<Map<String, Object?>> home() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {
      'page': 'oauth-home',
      'name': authentication?.obtainName(),
      'authenticated': authentication?.isAuthenticated() ?? false,
      'authorities': authentication
              ?.obtainAuthorities()
              .map((authority) => authority.obtainAuthority())
              .toList() ??
          const <String>[],
    };
  }

  /// Public endpoint inside the oauth chain.
  @GetMapping(path: '/oauth/public/ping')
  Future<Map<String, Object?>> publicPing() async => {'ok': true};
}
