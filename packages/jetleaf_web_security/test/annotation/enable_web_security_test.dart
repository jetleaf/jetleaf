import 'package:jetleaf_core/lang.dart' show ReflectableAnnotation;
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_web_security/annotation.dart';
import 'package:test/test.dart';

void main() {
  group('Enablement annotations', () {
    test('enable annotations are reflectable', () {
      expect(const EnableWebSecurity(), isA<ReflectableAnnotation>());
      expect(const EnableMethodSecurity(), isA<ReflectableAnnotation>());
      expect(const EnableMethodSecurity().annotationType, EnableMethodSecurity);
    });
  });
}
