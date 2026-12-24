import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_web/http.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/authentication.dart';

/// Endpoints that are reachable without credentials.
@RestController()
class PublicController {
  /// Liveness probe used by the load balancer.
  @GetMapping(path: '/public/health')
  Future<Map<String, Object?>> health() async => {
    'status': 'UP',
    'service': 'secure-document-portal',
  };

  /// Echoes a query parameter, proving request binding still works behind the
  /// security chains.
  @GetMapping(path: '/public/echo')
  Future<Map<String, Object?>> echo(@RequestParam(value: 'message') String message) async => {
    'echo': message,
  };

  /// Describes the caller, including the anonymous principal.
  ///
  /// Anonymous requests still get a principal because the chain installs
  /// `AnonymousAuthenticationFilter`; the identity is `anonymousUser` and the
  /// token carries `ROLE_ANONYMOUS`.
  @GetMapping(path: '/public/whoami')
  Future<Map<String, Object?>> whoami() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {
      'name': authentication?.obtainName(),
      'principal': authentication?.obtainPrincipal()?.toString(),
      'authenticated': authentication?.isAuthenticated() ?? false,
      'anonymous': authentication is AnonymousAuthenticationToken,
      'authorities': authentication
              ?.obtainAuthorities()
              .map((authority) => authority.obtainAuthority())
              .toList() ??
          const <String>[],
    };
  }

  /// Returns an explicit status and headers through `ResponseBody`.
  @GetMapping(path: '/public/headers')
  Future<ResponseBody<Map<String, Object?>>> headers() async => ResponseBody(
    HttpStatus.ACCEPTED,
    const {'written': true},
    HttpHeaders()
      ..set('X-Portal-Owner', 'Jetleaf Records')
      ..set('X-Frame-Options', 'SAMEORIGIN'),
  );
}
