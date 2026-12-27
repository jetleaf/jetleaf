import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/annotation.dart';

/// Demonstrates the second, session-backed filter chain with Basic auth.
@RestController()
class SessionController {
  @GetMapping(path: '/session/profile')
  Future<Map<String, Object?>> profile() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {
      'name': authentication?.obtainName(),
      'authenticated': authentication?.isAuthenticated() ?? false,
      'authorities': authentication?.obtainAuthorities()
        .map((authority) => authority.obtainAuthority())
        .toList() ?? const [],
    };
  }
}