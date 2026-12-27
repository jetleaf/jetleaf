import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_security/core.dart';

/// Administration console guarded by HTTP Basic.
@RestController()
class AdminController {
  /// Console page; only `ROLE_ADMIN` may reach it.
  @GetMapping(path: '/admin/console')
  Future<Map<String, Object?>> console() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {
      'console': 'open',
      'name': authentication?.obtainName(),
      'authorities': authentication
              ?.obtainAuthorities()
              .map((authority) => authority.obtainAuthority())
              .toList() ??
          const <String>[],
    };
  }
}
