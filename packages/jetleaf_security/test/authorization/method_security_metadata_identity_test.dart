import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:test/test.dart';

import './method_security_test_support.dart';

/// Controller carrying an administrative rule on [audit].
class AdminController {}

/// Controller carrying a different rule on the same-named [audit].
class OrganizationController {}

void main() {
  group('PrePostAnnotationSecurityMetadataSource identity', () {
    const source = PrePostAnnotationSecurityMetadataSource();

    test('same-named methods on different classes keep their own metadata', () {
      final adminAudit = registerSyntheticMethod<AdminController>(
        name: 'audit',
        methodAnnotations: const [Secured(['ROLE_ADMIN'])],
      );
      final organizationAudit = registerSyntheticMethod<OrganizationController>(
        name: 'audit',
        methodAnnotations: const [RolesAllowed(['USER'])],
      );

      // [Method] equality ignores the declaring class, so these two methods
      // compare equal. The metadata source must still distinguish them.
      expect(adminAudit, organizationAudit);

      expect(source.obtainAttributes(adminAudit), [const Secured(['ROLE_ADMIN'])]);
      expect(
        source.obtainAttributes(organizationAudit),
        [const RolesAllowed(['USER'])],
      );
    });
  });
}
