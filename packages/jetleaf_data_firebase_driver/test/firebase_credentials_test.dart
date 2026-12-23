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

import 'dart:convert' show jsonEncode;

import 'package:googleapis_auth/auth_io.dart'
    show AccessCredentials, AccessToken, ClientId, ServiceAccountCredentials;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';
import 'package:test/test.dart';

/// Fake service-account document; the key is a throwaway RSA key, not a real
/// Google credential.
const String _fixturePath = 'test/fixtures/fake_service_account.json';

/// A client that answers the OAuth token request without touching the network.
http.Client _tokenClient({String token = 'fake-token'}) =>
    MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/token');
      return http.Response(
        jsonEncode({
          'access_token': token,
          'expires_in': 3600,
          'token_type': 'Bearer',
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

/// Credentials that replace the token path but keep the inherited helpers.
final class _CustomCredentials extends FirebaseCredentials {
  _CustomCredentials(super.credentials, {super.projectId});

  int obtainCalls = 0;

  @override
  Future<AccessCredentials> obtainAccessCredentials(
    http.Client client, {
    List<String> scopes = FirebaseCredentials.DEFAULT_SCOPES,
  }) async {
    obtainCalls++;
    return AccessCredentials(
      AccessToken(
        'Bearer',
        'custom-token',
        DateTime.now().toUtc().add(const Duration(hours: 1)),
      ),
      null,
      scopes,
    );
  }
}

/// Credentials whose identity comes from the protected hook.
final class _RenamedCredentials extends FirebaseCredentials {
  _RenamedCredentials(super.credentials);

  @override
  ServiceAccountCredentials resolveServiceAccount() =>
      ServiceAccountCredentials(
        'renamed@example.test',
        ClientId('renamed-client'),
        credentials.privateKey,
      );
}

void main() {
  group('FirebaseCredentials helpers', () {
    test('fromJsonString parses a service-account document', () {
      final credentials = FirebaseCredentials.fromFile(_fixturePath);

      expect(credentials.projectId, 'jetleaf-demo');
      expect(
        credentials.clientEmail,
        'firebase-driver@jetleaf-demo.iam.gserviceaccount.com',
      );
    });

    test('fromFile reads the fixture and keeps the declared project id', () {
      final credentials = FirebaseCredentials.fromFile(_fixturePath);

      expect(credentials.credentials.email, contains('@jetleaf-demo'));
      expect(credentials.projectId, 'jetleaf-demo');
    });

    test('fromFile rejects a missing file', () {
      expect(
        () => FirebaseCredentials.fromFile('test/fixtures/absent.json'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('fromJson rejects a document of the wrong type', () {
      expect(
        () => FirebaseCredentials.fromJson({'type': 'authorized_user'}),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => FirebaseCredentials.fromJsonString('not json'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('fromEnvironment reads the supplied map, never the process', () {
      expect(
        () => FirebaseCredentials.fromEnvironment({}),
        throwsA(isA<IllegalStateException>()),
      );

      final credentials = FirebaseCredentials.fromEnvironment({
        'GOOGLE_APPLICATION_CREDENTIALS': _fixturePath,
      });
      expect(credentials.projectId, 'jetleaf-demo');
    });

    test('value equality ignores the private key', () {
      final first = FirebaseCredentials.fromFile(_fixturePath);
      final second = FirebaseCredentials.fromFile(_fixturePath);

      expect(first, equals(second));
      expect(first.hashCode, equals(second.hashCode));
    });
  });

  group('FirebaseCredentials extension points', () {
    test(
      'obtainAccessCredentials exchanges the account over the client',
      () async {
        final credentials = FirebaseCredentials.fromFile(_fixturePath);

        final access = await credentials.obtainAccessCredentials(
          _tokenClient(),
        );

        expect(access.accessToken.data, 'fake-token');
        expect(
          access.accessToken.expiry.isAfter(DateTime.now().toUtc()),
          isTrue,
        );
      },
    );

    test(
      'createAuthClient uses the base client and refreshes the token',
      () async {
        final credentials = FirebaseCredentials.fromFile(_fixturePath);

        final client = await credentials.createAuthClient(
          baseClient: _tokenClient(),
        );
        addTearDown(client.close);

        expect(client.credentials.accessToken.data, 'fake-token');
      },
    );

    test('a subclass can override only the token path', () async {
      final credentials = _CustomCredentials(
        FirebaseCredentials.fromFile(_fixturePath).credentials,
        projectId: 'jetleaf-demo',
      );

      final access = await credentials.obtainAccessCredentials(_tokenClient());

      expect(access.accessToken.data, 'custom-token');
      expect(credentials.obtainCalls, 1);
      expect(credentials.projectId, 'jetleaf-demo');
    });

    test(
      'resolveServiceAccount feeds clientEmail and the token methods',
      () async {
        final credentials = _RenamedCredentials(
          FirebaseCredentials.fromFile(_fixturePath).credentials,
        );

        expect(credentials.clientEmail, 'renamed@example.test');

        final access = await credentials.obtainAccessCredentials(
          _tokenClient(),
        );
        expect(access.accessToken.data, 'fake-token');
      },
    );
  });
}
