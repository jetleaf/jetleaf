import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_security/core.dart';

/// Bearer-protected JSON API of the portal.
@RestController()
class ApiController {
  /// Returns the authenticated principal and its authorities.
  @GetMapping(path: '/api/me')
  Future<Map<String, Object?>> me() async => _describe('me');

  /// Public API endpoint.
  @GetMapping(path: '/api/public/ping')
  Future<Map<String, Object?>> publicPing() async => _describe('public');

  /// Requires `ROLE_ADMIN`.
  @GetMapping(path: '/api/admin/ping')
  Future<Map<String, Object?>> admin() async => _describe('admin');

  /// Requires one of `ROLE_ADMIN` or `ROLE_AUDITOR`.
  @GetMapping(path: '/api/reports/ping')
  Future<Map<String, Object?>> reports() async => _describe('reports');

  /// Requires `documents:read`.
  @GetMapping(path: '/api/authority/ping')
  Future<Map<String, Object?>> authority() async => _describe('authority');

  /// Requires one of two authorities.
  @GetMapping(path: '/api/any-authority/ping')
  Future<Map<String, Object?>> anyAuthority() async => _describe('any-authority');

  /// Requires a compound expression.
  @GetMapping(path: '/api/access/ping')
  Future<Map<String, Object?>> access() async => _describe('access');

  /// Always denied.
  @GetMapping(path: '/api/deny/ping')
  Future<Map<String, Object?>> deny() async => _describe('deny');

  /// Requires `ROLE_USER`, which an administrator holds through the hierarchy.
  @GetMapping(path: '/api/user-zone/ping')
  Future<Map<String, Object?>> userZone() async => _describe('user-zone');

  /// State-changing endpoint; the API chain has CSRF disabled, so a POST
  /// without a token must succeed.
  @PostMapping(path: '/api/documents')
  Future<Map<String, Object?>> create() async => _describe('create');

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
