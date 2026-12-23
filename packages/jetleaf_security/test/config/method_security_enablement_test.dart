import 'package:jetleaf_core/lang.dart' show Class;
import 'package:jetleaf_core/pod.dart' show DefaultListablePodFactory, RootPodDefinition;
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/config.dart';
import 'package:test/test.dart';

import '../authorization/method_security_test_support.dart';

class EntryOwner {}

class ConfigOwner {}

class InheritedBase {}

class InheritedChild {}

class MetaOwner {}

class PlainOwner {}

class OtherConfigOwner {}

void main() {
  group('MethodSecurityEnablementPodFactoryPostProcessor policy', () {
    test('all switches disabled removes the metadata source and both interceptors', () {
      expect(
        MethodSecurityEnablementPodFactoryPostProcessor.disabledPodNames(
          prePostEnabled: false,
          securedEnabled: false,
          jsr250Enabled: false,
          filterEnabled: false,
          authorizeReturnObjectEnabled: false,
        ),
        {
          MethodSecurityAutoConfiguration.METADATA_SOURCE,
          MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR,
          MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR,
        },
      );
    });

    test('pre-post only keeps both interceptors', () {
      expect(
        MethodSecurityEnablementPodFactoryPostProcessor.disabledPodNames(
          prePostEnabled: true,
          securedEnabled: false,
          jsr250Enabled: false,
          filterEnabled: false,
          authorizeReturnObjectEnabled: false,
        ),
        isEmpty,
      );
    });

    test('secured only keeps the before interceptor', () {
      expect(
        MethodSecurityEnablementPodFactoryPostProcessor.disabledPodNames(
          prePostEnabled: false,
          securedEnabled: true,
          jsr250Enabled: false,
          filterEnabled: false,
          authorizeReturnObjectEnabled: false,
        ),
        {MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR},
      );
    });

    test('jsr250 only keeps the before interceptor', () {
      expect(
        MethodSecurityEnablementPodFactoryPostProcessor.disabledPodNames(
          prePostEnabled: false,
          securedEnabled: false,
          jsr250Enabled: true,
          filterEnabled: false,
          authorizeReturnObjectEnabled: false,
        ),
        {MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR},
      );
    });

    test('return-object authorization alone keeps the after interceptor', () {
      expect(
        MethodSecurityEnablementPodFactoryPostProcessor.disabledPodNames(
          prePostEnabled: false,
          securedEnabled: false,
          jsr250Enabled: false,
          filterEnabled: false,
          authorizeReturnObjectEnabled: true,
        ),
        {MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR},
      );
    });

    test('filtering alone keeps nothing because it also requires pre-post', () {
      expect(
        MethodSecurityEnablementPodFactoryPostProcessor.disabledPodNames(
          prePostEnabled: false,
          securedEnabled: false,
          jsr250Enabled: false,
          filterEnabled: true,
          authorizeReturnObjectEnabled: false,
        ),
        {
          MethodSecurityAutoConfiguration.METADATA_SOURCE,
          MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR,
          MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR,
        },
      );
    });
  });

  group('MethodSecurityEnablementPodFactoryPostProcessor discovery', () {
    Future<DefaultListablePodFactory> methodSecurityFactory() async {
      final factory = DefaultListablePodFactory();
      for (final name in const [
        MethodSecurityAutoConfiguration.METADATA_SOURCE,
        MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR,
        MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR,
      ]) {
        await factory.registerDefinition(
          name,
          RootPodDefinition(type: Class<Object>())..name = name,
        );
      }
      return factory;
    }

    Future<DefaultListablePodFactory> registerConfig(
      DefaultListablePodFactory factory,
      String name,
      Class<Object> type,
    ) async {
      await factory.registerDefinition(
        name,
        RootPodDefinition(type: type)..name = name,
      );
      return factory;
    }

    test('no declaration removes every method-security Pod', () async {
      final factory = await methodSecurityFactory();
      final processor = MethodSecurityEnablementPodFactoryPostProcessor();

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.METADATA_SOURCE), isFalse);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR), isFalse);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR), isFalse);
    });

    test('a direct declaration on the entry application is honoured', () async {
      final factory = await methodSecurityFactory();
      final entry = registerSyntheticClass<EntryOwner>(
        annotations: const [
          EnableMethodSecurity(
            prePostEnabled: false,
            securedEnabled: true,
            authorizeReturnObjectEnabled: false,
          ),
        ],
      );
      final processor = MethodSecurityEnablementPodFactoryPostProcessor()
        ..setEntryApplication(entry);

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.METADATA_SOURCE), isTrue);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR), isTrue);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR), isFalse);
    });

    test('a declaration on a registered configuration class is honoured', () async {
      final factory = await methodSecurityFactory();
      final config = registerSyntheticClass<ConfigOwner>(
        annotations: const [
          EnableMethodSecurity(
            prePostEnabled: false,
            securedEnabled: false,
            jsr250Enabled: false,
            filterEnabled: false,
            authorizeReturnObjectEnabled: false,
          ),
        ],
      );
      await registerConfig(factory, 'appConfig', config);
      final processor = MethodSecurityEnablementPodFactoryPostProcessor();

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.METADATA_SOURCE), isFalse);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR), isFalse);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR), isFalse);
    });

    test('a declaration inherited from a superclass is honoured', () async {
      registerSyntheticClass<InheritedBase>(
        annotations: const [
          EnableMethodSecurity(
            prePostEnabled: false,
            securedEnabled: true,
            authorizeReturnObjectEnabled: false,
          ),
        ],
      );
      final entry = registerSyntheticClass<InheritedChild>(
        superClass: syntheticLink('InheritedBase', InheritedBase),
      );
      final factory = await methodSecurityFactory();
      final processor = MethodSecurityEnablementPodFactoryPostProcessor()
        ..setEntryApplication(entry);

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR), isTrue);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR), isFalse);
    });

    test('a declaration reached through a meta-annotation is honoured', () async {
      registerSyntheticClass<AdminOnly>(
        annotations: const [
          EnableMethodSecurity(
            prePostEnabled: false,
            securedEnabled: false,
            jsr250Enabled: false,
            filterEnabled: false,
            authorizeReturnObjectEnabled: false,
          ),
        ],
      );
      final entry = registerSyntheticClass<MetaOwner>(
        annotations: const [AdminOnly()],
      );
      final factory = await methodSecurityFactory();
      final processor = MethodSecurityEnablementPodFactoryPostProcessor()
        ..setEntryApplication(entry);

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.METADATA_SOURCE), isFalse);
    });

    test('the entry application wins over a configuration class', () async {
      final entry = registerSyntheticClass<EntryOwner>(
        annotations: const [
          EnableMethodSecurity(
            prePostEnabled: false,
            securedEnabled: true,
            authorizeReturnObjectEnabled: false,
          ),
        ],
      );
      final otherConfig = registerSyntheticClass<OtherConfigOwner>(
        annotations: const [
          EnableMethodSecurity(
            prePostEnabled: false,
            securedEnabled: false,
            jsr250Enabled: false,
            filterEnabled: false,
            authorizeReturnObjectEnabled: false,
          ),
        ],
      );
      final factory = await methodSecurityFactory();
      await registerConfig(factory, 'otherConfig', otherConfig);
      final processor = MethodSecurityEnablementPodFactoryPostProcessor()
        ..setEntryApplication(entry);

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR), isTrue);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR), isFalse);
    });

    test('a declaration on any registered type is honoured', () async {
      final plain = registerSyntheticClass<PlainOwner>(
        annotations: const [
          EnableMethodSecurity(
            prePostEnabled: false,
            securedEnabled: true,
            authorizeReturnObjectEnabled: false,
          ),
        ],
      );
      final factory = await methodSecurityFactory();
      await registerConfig(factory, 'plain', plain);
      final processor = MethodSecurityEnablementPodFactoryPostProcessor();

      await processor.postProcessFactory(factory);

      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.METADATA_SOURCE), isTrue);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR), isTrue);
      expect(factory.containsDefinition(MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR), isFalse);
    });
  });
}
