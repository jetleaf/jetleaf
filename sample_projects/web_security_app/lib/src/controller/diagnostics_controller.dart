import 'package:jetleaf_web/annotation.dart';

/// Endpoints used to observe headers and filter placement.
@RestController()
class DiagnosticsController {
  /// Plain body; the security header writers decorate the response.
  @GetMapping(path: '/headers/defaults')
  Future<Map<String, Object?>> defaults() async => {'headers': 'defaults'};

  /// Proves a custom filter can be placed before and after a built-in one.
  @GetMapping(path: '/filters/ping')
  Future<Map<String, Object?>> filters() async => {'filters': 'ping'};

  /// Used with the delegating entry point.
  @GetMapping(path: '/entrypoint/ping')
  Future<Map<String, Object?>> entrypoint() async => {'entrypoint': 'ping'};
}
