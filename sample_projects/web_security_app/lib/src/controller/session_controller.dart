import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_security/core.dart';

/// Endpoints used to observe the session-creation policies.
@RestController()
class SessionController {
  /// The `always` chain must create a session even for an anonymous request.
  @GetMapping(path: '/always/ping')
  Future<Map<String, Object?>> always() async => {'policy': 'always'};

  /// The rate-limited chains are session-free.
  @GetMapping(path: '/limited/trusted/ping')
  Future<Map<String, Object?>> trusted() async => {'limited': 'trusted'};

  /// The rate-limited chains are session-free.
  @GetMapping(path: '/limited/untrusted/ping')
  Future<Map<String, Object?>> untrusted() async => {'limited': 'untrusted'};

  /// Reports the identity of the session-rotation chain.
  @GetMapping(path: '/rotation/who')
  Future<Map<String, Object?>> rotation() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {'name': authentication?.obtainName()};
  }
}
