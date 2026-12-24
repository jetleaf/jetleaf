import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_security/annotation.dart';

import 'package:security_app/_jetleaf/main.dart';
import 'package:security_app/src/config/security_app_configuration.dart';

Future<void> main() async {
  await registerGeneratedArtifacts();
  final clazz = Class<SecurityAppConfiguration>();
  print('qualified: ${clazz.getQualifiedName()}');
  print('synthetic: ${clazz.getClassDeclaration().getIsSynthetic()}');
  for (final ann in clazz.getAllAnnotations()) {
    print('annotation: ${ann.getDeclaration().getName()} values=${ann.getUserProvidedValues()}');
    try {
      final inst = ann.getInstance<Object?>();
      print('  instance: $inst');
    } catch (e) {
      print('  instance error: $e');
    }
  }
  final enable = clazz.getAnnotation<EnableMethodSecurity>();
  print('EnableMethodSecurity: $enable secured=${enable?.securedEnabled} jsr250=${enable?.jsr250Enabled}');
}
