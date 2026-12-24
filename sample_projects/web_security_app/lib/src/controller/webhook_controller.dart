import 'package:jetleaf_web/annotation.dart';

/// Receives webhook deliveries.
@RestController()
class WebhookController {
  /// Path exempted from CSRF; a delivery without a token succeeds.
  @PostMapping(path: '/webhooks/github')
  Future<Map<String, Object?>> github() async => {'provider': 'github', 'received': true};

  /// Path that is not exempted; a POST without a token must be rejected.
  @PostMapping(path: '/webhooks/other')
  Future<Map<String, Object?>> other() async => {'provider': 'other', 'received': true};
}
