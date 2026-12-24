import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

/// Application component that reacts to authentication outcomes.
///
/// The framework's event publisher forwards outcomes onto the application event
/// bus, and this listener records the successful sign-ins. A real application
/// would write an audit log or update a dashboard here.
@Component()
class SecurityAuditListener {
  final List<AuthenticationSuccessEvent> signIns = [];

  /// Records a successful authentication delivered by the event bus.
  @EventListener()
  void onAuthenticationSuccess(AuthenticationSuccessEvent event) => signIns.add(event);
}
