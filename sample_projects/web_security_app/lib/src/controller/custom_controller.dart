import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_security/core.dart';

/// Endpoints used by custom-profile configurability checks.
@RestController()
class CustomController {
  @GetMapping(path: '/custom/public/ping')
  Future<Map<String, Object?>> publicPing() async => {'ok': true, 'area': 'custom-public'};

  @GetMapping(path: '/custom/secure/ping')
  Future<Map<String, Object?>> secure() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {'name': authentication?.obtainName(), 'authenticated': authentication?.isAuthenticated() ?? false};
  }

  @GetMapping(path: '/custom/admin/ping')
  Future<Map<String, Object?>> admin() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {'name': authentication?.obtainName(), 'admin': true};
  }
}
