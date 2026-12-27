import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';

import '../checks/acl_checks.dart';
import '../checks/application_flow_checks.dart';
import '../checks/authorization_checks.dart';
import '../checks/check.dart';
import '../checks/configurability_checks.dart';
import '../checks/context_and_token_checks.dart';
import '../checks/coverage_checks.dart';
import '../checks/jwt_checks.dart';
import '../checks/mechanism_checks.dart';
import '../checks/method_security_checks.dart';
import '../checks/oauth2_checks.dart';
import '../checks/password_encoder_checks.dart';
import '../checks/session_checks.dart';
import '../checks/user_and_provider_checks.dart';
import '../config/wiring_probe.dart';
import '../listener/security_audit_listener.dart';
import '../service/document_service.dart';

/// Runs every check family and aggregates the outcomes.
///
/// The runner owns the shared [CheckRunner] so the entry point and the test can
/// both read the final PASS/FAIL report from one place.
@Service()
class SecurityVerificationRunner {
  final List<CheckGroup> _groups;

  final ConfigurabilityChecks _configurability;

  final CheckRunner _runner = CheckRunner();

  SecurityVerificationRunner(
    DocumentService documentService,
    MethodSecurityMetadataSource methodSecurityMetadataSource,
    WiringProbe wiringProbe,
    SecurityAuditListener auditListener,
    AuthenticationEventPublisher eventPublisher,
  )   : _configurability = ConfigurabilityChecks(wiringProbe),
        _groups = [
          ContextAndTokenChecks(),
          AuthorizationChecks(),
          AclChecks(),
          JwtChecks(),
          OAuth2Checks(),
          PasswordEncoderChecks(),
          UserAndProviderChecks(),
          SessionChecks(),
          MechanismChecks(),
          MethodSecurityChecks(documentService, methodSecurityMetadataSource),
          CoverageChecks(),
          ApplicationFlowChecks(auditListener, eventPublisher),
          ConfigurabilityChecks(wiringProbe),
        ];

  /// Executes every group and returns whether all checks passed.
  Future<bool> runChecks() async {
    for (final group in _groups) {
      await group.run(_runner);
    }
    return _runner.hasPassed();
  }

  /// Executes only the wiring comparison, used by the second boot path.
  Future<bool> runConfigurabilityChecks() async {
    await _configurability.run(_runner);
    return _runner.hasPassed();
  }

  /// Every recorded result.
  List<CheckResult> obtainResults() => _runner.obtainResults();

  /// Number of checks that passed.
  int obtainPassedCount() => _runner.obtainPassedCount();

  /// Number of checks that failed.
  int obtainFailedCount() => _runner.obtainFailedCount();

  /// Whether every recorded check passed.
  bool hasPassed() => _runner.hasPassed();
}
