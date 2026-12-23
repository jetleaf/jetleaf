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

import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/property.dart' as property;
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';
import 'package:test/test.dart';

/// Builds an [Environment] backed only by [values].
///
/// The two system property sources [GlobalEnvironment] adds by default are
/// removed, so the process environment of the test machine cannot change the
/// result.
Environment _environmentWith(Map<String, Object> values) {
  final environment = GlobalEnvironment();
  environment.getPropertySources()
    ..remove(GlobalEnvironment.SYSTEM_ENVIRONMENT_PROPERTY_SOURCE_NAME)
    ..remove(GlobalEnvironment.SYSTEM_PROPERTIES_PROPERTY_SOURCE_NAME)
    ..addFirst(property.MapPropertySource('test', values));
  return environment;
}

void main() {
  group('FirebaseDriverConfig.from', () {
    test('reads known variables', () {
      final config = FirebaseDriverConfig.from(_environmentWith({
        'FIREBASE_PROJECT_ID': ' demo ',
        'FIREBASE_DATABASE_URL': 'https://demo-default-rtdb.firebaseio.com',
        'GOOGLE_APPLICATION_CREDENTIALS': '/tmp/key.json',
        'FIRESTORE_EMULATOR_HOST': 'localhost:8080',
        'FIREBASE_DATABASE_EMULATOR_HOST': 'localhost:9000',
      }));

      expect(config.getProjectId(), 'demo');
      expect(
        config.getDatabaseUrl(),
        'https://demo-default-rtdb.firebaseio.com',
      );
      expect(config.getCredentialsPath(), '/tmp/key.json');
      expect(config.getFirestoreEmulatorHost(), 'localhost:8080');
      expect(config.getDatabaseEmulatorHost(), 'localhost:9000');
    });

    test('reads the canonical firebase.* properties first', () {
      final config = FirebaseDriverConfig.from(_environmentWith({
        'firebase.project-id': 'canonical',
        'FIREBASE_PROJECT_ID': 'legacy',
        'firebase.database-url': 'https://canonical.firebaseio.com',
      }));

      expect(config.getProjectId(), 'canonical');
      expect(config.getDatabaseUrl(), 'https://canonical.firebaseio.com');
    });

    test('treats blank values as absent', () {
      final config = FirebaseDriverConfig.from(_environmentWith({
        'FIREBASE_PROJECT_ID': '   ',
        'FIREBASE_DATABASE_URL': '',
      }));

      expect(config.hasProjectId(), isFalse);
      expect(config.hasDatabaseUrl(), isFalse);
    });

    test('reads nothing from an empty environment', () {
      final config = FirebaseDriverConfig.from(_environmentWith({}));

      expect(config.hasProjectId(), isFalse);
      expect(config.hasCredentialsPath(), isFalse);
      expect(config.getFirestoreEmulatorUri(), isNull);
    });
  });

  group('FirebaseDriverEndpoints', () {
    test('uses the cloud Firestore endpoint by default', () {
      const config = FirebaseConfig(projectId: 'demo');

      expect(config.usesFirestoreEmulator, isFalse);
      expect(
        config.firestoreRootUrl,
        Uri.parse('https://firestore.googleapis.com/'),
      );
      expect(
        config.documentsParent(),
        'projects/demo/databases/(default)/documents',
      );
      expect(
        config.documentsParent('analytics'),
        'projects/demo/databases/analytics/documents',
      );
    });

    test('uses the Firestore emulator with a trailing slash', () {
      const config = FirebaseConfig(
        projectId: 'demo',
        firestoreEmulatorHost: 'localhost:8080',
      );

      expect(config.usesFirestoreEmulator, isTrue);
      expect(config.firestoreRootUrl.toString(), 'http://localhost:8080/');
    });

    test('derives the Realtime host from the project id', () {
      const config = FirebaseConfig(projectId: 'demo');

      expect(config.realtimeHost, 'demo-default-rtdb.firebaseio.com');
      expect(config.realtimeNamespace, 'demo-default-rtdb');
      expect(
        config.realtimeRestBaseUri.toString(),
        'https://demo-default-rtdb.firebaseio.com',
      );
      expect(
        config.realtimeWebSocketUri.toString(),
        'wss://demo-default-rtdb.firebaseio.com',
      );
    });

    test('prefers the configured database URL', () {
      const config = FirebaseConfig(
        projectId: 'demo',
        databaseUrl: 'https://europe-west1-demo.firebaseio.com',
      );

      expect(config.realtimeHost, 'europe-west1-demo.firebaseio.com');
      expect(config.realtimeNamespace, 'europe-west1-demo');
    });

    test('uses the Realtime emulator when configured', () {
      const config = FirebaseConfig(
        projectId: 'demo',
        databaseEmulatorHost: 'localhost:9000',
      );

      expect(config.usesDatabaseEmulator, isTrue);
      expect(config.realtimeRestBaseUri.toString(), 'http://localhost:9000');
      expect(config.realtimeWebSocketUri.toString(), 'ws://localhost:9000');
    });

    test('validateFirestore rejects a missing project id', () {
      expect(
        () => const FirebaseConfig().validateFirestore(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const FirebaseConfig(projectId: 'demo').validateFirestore(),
        returnsNormally,
      );
    });

    test('validateRealtime accepts a project id or a URL', () {
      expect(
        () => const FirebaseConfig().validateRealtime(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const FirebaseConfig(projectId: 'demo').validateRealtime(),
        returnsNormally,
      );
      expect(
        () => const FirebaseConfig(
          databaseUrl: 'https://demo.firebaseio.com',
        ).validateRealtime(),
        returnsNormally,
      );
    });

    test('validateRealtime rejects a non-http URL', () {
      expect(
        () => const FirebaseConfig(
          databaseUrl: 'ftp://demo.firebaseio.com',
        ).validateRealtime(),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
