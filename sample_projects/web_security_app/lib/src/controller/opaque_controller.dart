import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_security/core.dart';

/// Opaque-token protected API endpoints.
@RestController()
class OpaqueController {
  /// Returns the authenticated principal from an opaque token.
  @GetMapping(path: '/opaque/me')
  Future<Map<String, Object?>> me() async => _describe('opaque-me');

  /// Public endpoint inside the opaque chain.
  @GetMapping(path: '/opaque/public/ping')
  Future<Map<String, Object?>> publicPing() async => _describe('opaque-public');

  /// Admin endpoint inside the opaque chain.
  @GetMapping(path: '/opaque/admin/ping')
  Future<Map<String, Object?>> admin() async => _describe('opaque-admin');

  Map<String, Object?> _describe(String endpoint) {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {
      'endpoint': endpoint,
      'name': authentication?.obtainName(),
      'authenticated': authentication?.isAuthenticated() ?? false,
      'authorities': authentication
              ?.obtainAuthorities()
              .map((authority) => authority.obtainAuthority())
              .toList() ??
          const <String>[],
    };
  }
}
