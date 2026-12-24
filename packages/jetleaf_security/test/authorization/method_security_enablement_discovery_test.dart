import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:test/test.dart';

import './method_security_test_support.dart';

/// Composed annotation carrying `@EnableMethodSecurity` for the meta-annotation
/// discovery tests.
final class AdminMethodSecurity extends ReflectableAnnotation
    with EqualsAndHashCode {
  const AdminMethodSecurity();

  @override
  Type get annotationType => AdminMethodSecurity;

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}

void main() {
  group('EnablementAwareMethodSecurityMetadataSource entry discovery', () {
    test('reads a directly declared EnableMethodSecurity', () {
      final entry = registerSyntheticClass<SyntheticOwnerA>(
        annotations: const [EnableMethodSecurity(securedEnabled: true)],
      );
      final source = EnablementAwareMethodSecurityMetadataSource();

      source.setEntryApplication(entry);

      expect(source.obtainSecuredEnabled(), isTrue);
      expect(source.obtainJsr250Enabled(), isFalse);
    });

    test('reads an EnableMethodSecurity inherited from a supertype', () {
      registerSyntheticClass<SyntheticOwnerB>(
        annotations: const [EnableMethodSecurity(jsr250Enabled: true)],
      );
      final entry = registerSyntheticClass<SyntheticOwnerC>(
        superClass: syntheticLink('SyntheticOwnerB', SyntheticOwnerB),
      );
      final source = EnablementAwareMethodSecurityMetadataSource();

      source.setEntryApplication(entry);

      expect(source.obtainJsr250Enabled(), isTrue);
      expect(source.obtainSecuredEnabled(), isFalse);
    });

    test('reads an EnableMethodSecurity reached through a meta-annotation', () {
      registerSyntheticClass<AdminMethodSecurity>(
        annotations: const [
          EnableMethodSecurity(securedEnabled: true, jsr250Enabled: true),
        ],
      );
      final entry = registerSyntheticClass<SyntheticOwnerD>(
        annotations: const [AdminMethodSecurity()],
      );
      final source = EnablementAwareMethodSecurityMetadataSource();

      source.setEntryApplication(entry);

      expect(source.obtainSecuredEnabled(), isTrue);
      expect(source.obtainJsr250Enabled(), isTrue);
      expect(source.obtainPrePostEnabled(), isTrue);
    });

    test('keeps the defaults when the entry declares nothing', () {
      final entry = registerSyntheticClass<SyntheticOwnerE>();
      final source = EnablementAwareMethodSecurityMetadataSource();

      source.setEntryApplication(entry);

      expect(source.obtainEnablement(), const EnableMethodSecurity());
    });

    test('a later setEntryApplication replaces the previous enablement', () {
      final first = registerSyntheticClass<SyntheticOwnerF>(
        annotations: const [EnableMethodSecurity(securedEnabled: true)],
      );
      final second = registerSyntheticClass<SyntheticOwnerA>(
        annotations: const [EnableMethodSecurity(jsr250Enabled: true)],
      );
      final source = EnablementAwareMethodSecurityMetadataSource();

      source.setEntryApplication(first);
      expect(source.obtainSecuredEnabled(), isTrue);

      source.setEntryApplication(second);
      expect(source.obtainSecuredEnabled(), isFalse);
      expect(source.obtainJsr250Enabled(), isTrue);
    });
  });
}
