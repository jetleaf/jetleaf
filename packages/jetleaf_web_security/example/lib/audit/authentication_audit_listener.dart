import 'package:jetleaf_core/annotation.dart';

import 'package:jetleaf_security/authentication.dart';

/// Demonstrates that authentication events reach user `@EventListener` pods
/// through the application event bus.
@Component()
class AuthenticationAuditListener {
  /// Recent event descriptions, exposed by the public audit endpoint.
  static final List<String> EVENTS = [];

  @EventListener()
  void onSuccess(AuthenticationSuccessEvent event) {
    EVENTS.add('SUCCESS ${event.authentication.obtainName()}');
  }

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) {
    EVENTS.add('FAILURE ${event.authentication.obtainName()}: ${event.exception.message}');
  }
}