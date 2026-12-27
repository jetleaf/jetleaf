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

import 'dart:io';

import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

/// Runs a small live check against a real Firebase project.
///
/// It reads the configuration from the environment, exits successfully with
/// guidance when the project id or credentials are missing (so it is safe to
/// run in CI), and otherwise reads one Firestore document and one Realtime
/// Database path through the driver transports.
Future<void> main() async {
  final config = FirebaseDriverConfig.from(GlobalEnvironment());
  if (!config.hasProjectId()) {
    _printGuidance('FIREBASE_PROJECT_ID is not set.');
    return;
  }
  if (!config.hasCredentialsPath()) {
    _printGuidance('GOOGLE_APPLICATION_CREDENTIALS is not set.');
    return;
  }

  final credentials = FirebaseCredentials.fromFile(config.getCredentialsPath()!);
  try {
    final authClient = await credentials.createAuthClient();
    try {
      final firestore = FirestoreRestTransport(config: config);
      try {
        final document = await firestore.getDocument('example', 'doc');
        if (document == null) {
          print('Firestore: example/doc does not exist yet.');
        } else {
          print('Firestore: example/doc = $document');
        }
      } finally {
        await firestore.close();
      }

      final realtime = RealtimeRestTransport(
        config: config,
        client: authClient,
        accessToken: () async => authClient.credentials.accessToken.data,
      );
      try {
        final value = await realtime.get('example');
        print('Realtime Database: example = $value');
      } finally {
        await realtime.close();
      }
    } finally {
      authClient.close();
    }
  } on Object catch (error) {
    stderr.writeln('Firebase example failed: $error');
    exitCode = 1;
  }
}

/// Prints what to set before the example can talk to Firebase.
void _printGuidance(String reason) {
  stdout.writeln('$reason Skipping the live example.');
  stdout.writeln('Set these variables to run it:');
  stdout.writeln('  FIREBASE_PROJECT_ID=your-project');
  stdout.writeln(
    '  GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json',
  );
  stdout.writeln(
    '  FIREBASE_DATABASE_URL=https://your-project-default-rtdb.firebaseio.com',
  );
  stdout.writeln('Optional emulator variables:');
  stdout.writeln('  FIRESTORE_EMULATOR_HOST=localhost:8080');
  stdout.writeln('  FIREBASE_DATABASE_EMULATOR_HOST=localhost:9000');
}
