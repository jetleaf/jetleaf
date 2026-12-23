// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';
import 'package:test/test.dart';

/// Fake service-account document; the key is a throwaway RSA key.
const String _fixturePath = 'test/fixtures/fake_service_account.json';

/// Credentials a user pod could return instead of the driver's default.
final class _CustomCredentials extends FirebaseCredentials {
  _CustomCredentials(super.credentials, {super.projectId});

  @override
  String get clientEmail => 'custom@example.test';
}

/// Class handle for the credentials supertype without relying on generated
/// artifacts.
Class<FirebaseCredentials> _credentialsClass() =>
    Class<FirebaseCredentials>(null, 'jetleaf_data_firebase_driver');

/// Annotation declaration equivalent to the one the AOT registry produces for
/// `@ConditionalOnMissingPod(values: [FirebaseCredentials])` on the pod method.
Annotation _missingCredentialsAnnotation() {
  const instance = ConditionalOnMissingPod(values: [FirebaseCredentials]);
  final link = StandardLinkDeclaration(
    name: 'ConditionalOnMissingPod',
    type: ConditionalOnMissingPod,
    pointerType: ConditionalOnMissingPod,
    qualifiedName:
        'package:jetleaf_core/src/core/annotations/conditional.dart.'
        'ConditionalOnMissingPod',
    isPublic: true,
    isSynthetic: true,
  );
  final declaration = StandardAnnotationDeclaration(
    linkDeclaration: link,
    instance: instance,
    isPublic: true,
    isSynthetic: true,
    name: 'ConditionalOnMissingPod',
    type: ConditionalOnMissingPod,
    fields: const {},
    userProvidedValues: const {},
  );
  return Annotation.declared(declaration, ProtectionDomain.current());
}

void main() {
  group('FirebaseCredentials pod', () {
    test('is created from FirebaseConfig when no user pod exists', () {
      final configuration = FirebaseDriverAutoConfiguration();
      final credentials = configuration.firebaseCredentials(
        const FirebaseConfig(
          projectId: 'jetleaf-demo',
          credentialsPath: _fixturePath,
        ),
      );

      expect(credentials, isA<FirebaseCredentials>());
      expect(credentials.projectId, 'jetleaf-demo');
      expect(credentials.clientEmail, contains('@jetleaf-demo'));
    });

    test('rejects a configuration without a credentials path', () {
      final configuration = FirebaseDriverAutoConfiguration();

      expect(
        () => configuration.firebaseCredentials(
          const FirebaseConfig(projectId: 'jetleaf-demo'),
        ),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('a user pod of a subclass wins and disables the default', () async {
      final factory = DefaultListablePodFactory();
      final environment = ApplicationEnvironment();
      final condition = const OnPodCondition();
      final annotation = _missingCredentialsAnnotation();
      final context = ConditionalContext(environment, factory);

      // No credentials pod: the condition lets the default through.
      expect(
        await condition.matches(
          context,
          annotation,
          FirebaseDriverAutoConfiguration.CLASS,
        ),
        isTrue,
      );

      // The generated registry normally supplies this hierarchy metadata;
      // registering it here keeps the test free of build artifacts.
      MaterializedLibrary.registerTypeHierarchy(
        _CustomCredentials,
        'package:jetleaf_data_firebase_driver/_CustomCredentials',
        superClass: FirebaseCredentials,
      );
      final customClass = Class<_CustomCredentials>(
        null,
        'jetleaf_data_firebase_driver',
      );
      final custom = _CustomCredentials(
        FirebaseCredentials.fromFile(_fixturePath).credentials,
        projectId: 'custom-project',
      );
      final definition = RootPodDefinition(
        type: customClass,
        instanceSupplier: (_) => custom,
      )..name = 'firebaseCredentials';
      await factory.registerDefinition('firebaseCredentials', definition);

      // The container resolves the user's subclass as FirebaseCredentials...
      expect(await factory.containsType(_credentialsClass()), isTrue);
      expect(
        await factory.getPod<FirebaseCredentials>('firebaseCredentials'),
        same(custom),
      );

      // ...and the default pod backs off.
      expect(
        await condition.matches(
          context,
          annotation,
          FirebaseDriverAutoConfiguration.CLASS,
        ),
        isFalse,
      );
    });
  });

  group('FirebaseDriverAutoConfiguration', () {
    test('owns its pod names', () {
      expect(
        FirebaseDriverAutoConfiguration.CREDENTIALS_POD_NAME,
        'jetleaf.data.firebaseCredentials',
      );
      expect(
        FirebaseDriverAutoConfiguration.FIRESTORE_TRANSPORT_POD_NAME,
        'jetleaf.data.firestoreTransport',
      );
      expect(
        FirebaseDriverAutoConfiguration.REALTIME_TRANSPORT_POD_NAME,
        'jetleaf.data.realtimeTransport',
      );
    });

    test('passes the credentials pod to both transports', () {
      final configuration = FirebaseDriverAutoConfiguration();
      final credentials = FirebaseCredentials.fromFile(_fixturePath);
      final config = const FirebaseConfig(projectId: 'jetleaf-demo');

      final firestore = configuration.firestoreRestTransport(
        config,
        credentials,
      );
      final realtime = configuration.realtimeRestTransport(config, credentials);
      addTearDown(firestore.close);
      addTearDown(realtime.close);

      expect(firestore.config, config);
      expect(realtime.config, config);
      expect(realtime.credentials, same(credentials));
    });
  });
}
