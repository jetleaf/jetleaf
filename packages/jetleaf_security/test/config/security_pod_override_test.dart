import 'package:jetleaf_core/lang.dart' show Class;
import 'package:jetleaf_core/pod.dart' show DefaultListablePodFactory, RootPodDefinition;
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

void main() {
  group('SecurityPodOverridePostProcessor', () {
    Future<DefaultListablePodFactory> factoryWith({
      required bool userPod,
    }) async {
      final factory = DefaultListablePodFactory();
      await factory.registerDefinition(
        'defaultRepository',
        RootPodDefinition(
          type: Class<AuthenticationTrustResolver>(),
          instanceSupplier: (_) async => const AuthenticationTrustResolverImpl(),
        )..name = 'defaultRepository',
      );
      if (userPod) {
        await factory.registerDefinition(
          'userRepository',
          RootPodDefinition(
            type: Class<AuthenticationTrustResolver>(),
            instanceSupplier: (_) async => const AuthenticationTrustResolverImpl(),
          )..name = 'userRepository',
        );
      }
      return factory;
    }

    test('removes the default when the application defines the same contract', () async {
      final factory = await factoryWith(userPod: true);
      final processor = SecurityPodOverridePostProcessor([
        PodOverride(
          defaultPodName: 'defaultRepository',
          type: Class<AuthenticationTrustResolver>(),
        ),
      ]);

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition('defaultRepository'), isFalse);
      expect(factory.containsDefinition('userRepository'), isTrue);
    });

    test('keeps the default when no application Pod exists', () async {
      final factory = await factoryWith(userPod: false);
      final processor = SecurityPodOverridePostProcessor([
        PodOverride(
          defaultPodName: 'defaultRepository',
          type: Class<AuthenticationTrustResolver>(),
        ),
      ]);

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition('defaultRepository'), isTrue);
    });

    test('a missing default is not an error', () async {
      final factory = await factoryWith(userPod: true);
      final processor = SecurityPodOverridePostProcessor([
        PodOverride(
          defaultPodName: 'absent',
          type: Class<AuthenticationTrustResolver>(),
        ),
      ]);

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition('userRepository'), isTrue);
    });
  });
}
