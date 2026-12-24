import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_security/core.dart';

/// Endpoints used by session-concurrency checks.
@RestController()
class ConcurrencyController {
  /// Returns the current authenticated name.
  @GetMapping(path: '/concurrency/who')
  Future<Map<String, Object?>> who() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {
      'name': authentication?.obtainName(),
      'authenticated': authentication?.isAuthenticated() ?? false,
    };
  }
}
