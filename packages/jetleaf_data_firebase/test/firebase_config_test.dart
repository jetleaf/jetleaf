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

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:test/test.dart';

void main() {
  group('FirebaseConfig', () {
    test('defaults are empty', () {
      const config = FirebaseConfig();

      expect(config.getProjectId(), isNull);
      expect(config.getDatabaseUrl(), isNull);
      expect(config.getCredentialsPath(), isNull);
      expect(config.getFirestoreEmulatorHost(), isNull);
      expect(config.getDatabaseEmulatorHost(), isNull);
      expect(config.hasProjectId(), isFalse);
      expect(config.hasDatabaseUrl(), isFalse);
      expect(config.hasCredentialsPath(), isFalse);
      expect(config.isConfigured(), isFalse);
      expect(config.getDatabaseUri(), isNull);
      expect(config.getFirestoreEmulatorUri(), isNull);
      expect(config.getDatabaseEmulatorUri(), isNull);
    });

    test('blank values are treated as absent by the predicates', () {
      const config = FirebaseConfig(projectId: '   ', databaseUrl: '');

      expect(config.hasProjectId(), isFalse);
      expect(config.hasDatabaseUrl(), isFalse);
      expect(config.isConfigured(), isFalse);
    });

    test('isConfigured requires both a project id and a database URL', () {
      const projectOnly = FirebaseConfig(projectId: 'demo');
      const full = FirebaseConfig(projectId: 'demo', databaseUrl: 'https://demo.firebaseio.com');

      expect(projectOnly.hasProjectId(), isTrue);
      expect(projectOnly.isConfigured(), isFalse);
      expect(full.isConfigured(), isTrue);
      expect(full.getDatabaseUri()?.host, 'demo.firebaseio.com');
    });

    test('valid emulator hosts become http URIs', () {
      const config = FirebaseConfig(
        firestoreEmulatorHost: 'localhost:8080',
        databaseEmulatorHost: '127.0.0.1:9000',
      );

      expect(config.getFirestoreEmulatorUri().toString(), 'http://localhost:8080');
      expect(config.getDatabaseEmulatorUri().toString(), 'http://127.0.0.1:9000');
    });

    test('invalid emulator hosts throw IllegalArgumentException, not FormatException', () {
      expect(
        () => const FirebaseConfig(firestoreEmulatorHost: 'localhost').getFirestoreEmulatorUri(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const FirebaseConfig(databaseEmulatorHost: 'nonsense:abc').getDatabaseEmulatorUri(),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('has value equality', () {
      const config = FirebaseConfig(projectId: 'demo', credentialsPath: '/tmp/key.json');

      expect(config, const FirebaseConfig(projectId: 'demo', credentialsPath: '/tmp/key.json'));
      expect(config, isNot(const FirebaseConfig(projectId: 'other')));
    });
  });
}
