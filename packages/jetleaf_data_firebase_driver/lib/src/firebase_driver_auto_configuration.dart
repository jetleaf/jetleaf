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

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_firebase/firebase.dart';

import './firebase_credentials.dart';
import './firebase_driver_config.dart';
import './firestore/firestore_rest_transport.dart';
import './realtime/realtime_rest_transport.dart';

/// {@template firebase_driver_auto_configuration}
/// Auto-configuration pod for the Firebase transport driver.
///
/// It wires the two transports the Firebase adapter needs - Firestore over the
/// Admin REST API and Realtime Database over REST plus WebSocket - from a
/// [FirebaseConfig] read from the environment. The package name is
/// registered with [DataPackageNames] on construction so the Data family can
/// resolve this driver's reflective types.
///
/// Every pod method is conditional rather than the class, so the class stays
/// visible to the AOT registry:
/// - [firebaseDriverConfig] only exists when `firebase.project-id` is set.
/// - [firebaseCredentials] additionally requires `firebase.credentials-path`
///   and backs off when the application defines any [FirebaseCredentials] pod,
///   including a subclass.
/// - The transport pods additionally require that configuration and back off
///   when the application defines its own transport, which is how an
///   application supplies an authenticated `http.Client`.
///
/// ### Example
/// ```yaml
/// # resource_configure.yaml of the application
/// jetleaf.enableautoconfiguration:
///   - package:jetleaf_data_firebase_driver/src/firebase_driver_auto_configuration.dart.FirebaseDriverAutoConfiguration
/// ```
///
/// ### See Also
/// - [FirebaseConfig]
/// - [FirestoreRestTransport]
/// - [RealtimeRestTransport]
/// {@endtemplate}
@AutoConfiguration()
@Named(FirebaseDriverAutoConfiguration.NAME)
final class FirebaseDriverAutoConfiguration {
  /// {@template firebase_driver_auto_configuration_package_name}
  /// The Dart package name of this driver, `jetleaf_data_firebase_driver`.
  ///
  /// It is registered under the `data_firebase_driver` key with
  /// [DataPackageNames] and used as the package of [CLASS].
  /// {@endtemplate}
  static const String PACKAGE_NAME = 'jetleaf_data_firebase_driver';

  /// {@template firebase_driver_auto_configuration_package_key}
  /// The key under which this driver registers its package name,
  /// `data_firebase_driver`.
  /// {@endtemplate}
  static const String PACKAGE_KEY = 'data_firebase_driver';

  /// {@template firebase_driver_auto_configuration_class}
  /// Reflective [Class] handle for [FirebaseDriverAutoConfiguration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor; the handle identifies
  /// this configuration in the runtime registry without reflection and is
  /// scoped to [PACKAGE_NAME].
  /// {@endtemplate}
  static final Class<FirebaseDriverAutoConfiguration> CLASS = Class<FirebaseDriverAutoConfiguration>(null, PACKAGE_NAME);

  /// {@template firebase_driver_auto_configuration_name}
  /// The pod name of this configuration, `jetleaf.data.firebase.configuration`.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.firebase.configuration';

  /// {@template firebase_driver_auto_configuration_config_pod_name}
  /// Pod name of the [FirebaseConfig], `jetleaf.data.firebaseConfig`.
  /// {@endtemplate}
  static const String CONFIG_POD_NAME = 'jetleaf.data.firebaseConfig';

  /// {@template firebase_driver_auto_configuration_credentials_pod_name}
  /// Pod name of the default credentials,
  /// `jetleaf.data.firebaseCredentials`.
  /// {@endtemplate}
  static const String CREDENTIALS_POD_NAME = 'jetleaf.data.firebaseCredentials';

  /// {@template firebase_driver_auto_configuration_firestore_pod_name}
  /// Pod name of the Firestore transport,
  /// `jetleaf.data.firestoreTransport`.
  /// {@endtemplate}
  static const String FIRESTORE_TRANSPORT_POD_NAME = 'jetleaf.data.firestoreTransport';

  /// {@template firebase_driver_auto_configuration_realtime_pod_name}
  /// Pod name of the Realtime Database transport,
  /// `jetleaf.data.realtimeTransport`.
  /// {@endtemplate}
  static const String REALTIME_TRANSPORT_POD_NAME = 'jetleaf.data.realtimeTransport';

  /// {@template firebase_driver_auto_configuration_constructor}
  /// Creates the Firebase driver auto-configuration.
  ///
  /// Construction registers [PACKAGE_NAME] under [PACKAGE_KEY] with
  /// [DataPackageNames]. Registration is idempotent, so being constructed more
  /// than once is harmless. No pod is created here; the container evaluates
  /// the pod methods afterwards.
  /// {@endtemplate}
  FirebaseDriverAutoConfiguration() {
    DataPackageNames.register(PACKAGE_KEY, PACKAGE_NAME);
  }

  /// {@template firebase_driver_auto_configuration_config}
  /// Registers the [FirebaseConfig] read from the environment.
  ///
  /// It is conditional on the `firebase.project-id` property so applications
  /// that do not use Firebase never get a Firebase pod. The value comes from
  /// [FirebaseDriverConfig.from], which reads the `firebase.*` properties and
  /// falls back to the `FIREBASE_*` and `GOOGLE_APPLICATION_CREDENTIALS`
  /// variables.
  ///
  /// ### Parameters
  /// - [environment]: the environment the container resolves properties from.
  ///
  /// ### Returns
  /// The configuration built from [environment].
  ///
  /// ### See Also
  /// - [FirebaseDriverConfig.from]
  /// {@endtemplate}
  @Pod(value: CONFIG_POD_NAME)
  @ConditionalOnProperty(prefix: 'firebase', names: ['project-id'])
  FirebaseConfig firebaseConfig(Environment environment) => FirebaseDriverConfig.from(environment);

  /// {@template firebase_driver_auto_configuration_credentials}
  /// Registers the default [FirebaseCredentials] from the configured
  /// service-account file.
  ///
  /// It is registered when `firebase.credentials-path` is set, reads that path
  /// through [FirebaseConfig] and loads it with [FirebaseCredentials.fromFile].
  /// The Jetleaf [Environment] is the only source of settings; the process
  /// environment is never read directly. An application that only sets
  /// `GOOGLE_APPLICATION_CREDENTIALS` can define its own credentials pod, or
  /// let the Firestore transport fall back to the path in its configuration.
  ///
  /// ### Parameters
  /// - [config]: the registered Firebase configuration.
  ///
  /// ### Returns
  /// Credentials for the configured service account, carrying the project id.
  ///
  /// ### Throws
  /// [IllegalStateException] if the property condition passed but the
  /// configuration has no usable path, and [IllegalArgumentException] if the
  /// file cannot be read or is not a service-account document.
  ///
  /// ### Behavior
  /// Backs off when the application already defines a [FirebaseCredentials]
  /// pod, so a subclass (secret manager, emulator, application default
  /// credentials) replaces this default. The transports receive whichever pod
  /// wins.
  ///
  /// ### See Also
  /// - [FirebaseCredentials]
  /// - [FirebaseCredentials.fromFile]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CREDENTIALS_POD_NAME)
  @ConditionalOnMissingPod(values: [FirebaseCredentials])
  @ConditionalOnPod([FirebaseConfig])
  @ConditionalOnProperty(prefix: 'firebase', names: ['credentials-path'])
  FirebaseCredentials firebaseCredentials(FirebaseConfig config) {
    final path = config.getCredentialsPath()?.trim();
    if (path == null || path.isEmpty) {
      throw IllegalStateException(
        'No service-account credentials path is configured; set '
        '${FirebaseConfig.PREFIX}.credentials-path or '
        '${FirebaseDriverConfig.CREDENTIALS_PATH_KEY}, or define your own '
        'FirebaseCredentials pod.',
      );
    }
    return FirebaseCredentials.fromFile(path, projectId: config.getProjectId());
  }

  /// {@template firebase_driver_auto_configuration_firestore}
  /// Registers a [FirestoreRestTransport] when a configuration exists.
  ///
  /// The transport authenticates through the Firebase Admin SDK using the
  /// registered [FirebaseCredentials] pod, so an application that replaces
  /// that pod (with a subclass, for example) changes authentication for
  /// Firestore too. When no credentials pod exists, the transport falls back
  /// to the configured credentials path and then to application default
  /// credentials. Applications that need a custom Firestore client can define
  /// their own transport pod; this method then backs off because of
  /// `@ConditionalOnMissingPod`.
  ///
  /// ### Parameters
  /// - [config]: the registered Firebase configuration.
  /// - [credentials]: the registered credentials, or `null` when the
  ///   application did not configure a credentials path and no custom pod
  ///   exists.
  ///
  /// ### Returns
  /// A Firestore transport rooted at the configured endpoint.
  ///
  /// ### See Also
  /// - [FirebaseCredentials]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: FIRESTORE_TRANSPORT_POD_NAME)
  @ConditionalOnMissingPod(values: [FirestoreRestTransport])
  @ConditionalOnPod([FirebaseConfig])
  FirestoreRestTransport firestoreRestTransport(
    FirebaseConfig config,
    FirebaseCredentials? credentials,
  ) => FirestoreRestTransport(config: config, credentials: credentials);

  /// {@template firebase_driver_auto_configuration_realtime}
  /// Registers a [RealtimeRestTransport] when a configuration exists.
  ///
  /// Unlike the Firestore pod, it talks to the Realtime Database over REST and
  /// WebSocket, and backs off when
  /// the application defines its own transport with credentials.
  ///
  /// ### Parameters
  /// - [config]: the registered Firebase configuration.
  /// - [credentials]: the registered credentials, or `null` when the
  ///   application did not configure a credentials path and no custom pod
  ///   exists. When present, the transport mints its `auth` token through it.
  ///
  /// ### Returns
  /// A Realtime Database transport for the configured database.
  ///
  /// ### See Also
  /// - [FirebaseCredentials]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: REALTIME_TRANSPORT_POD_NAME)
  @ConditionalOnMissingPod(values: [RealtimeRestTransport])
  @ConditionalOnPod([FirebaseConfig])
  RealtimeRestTransport realtimeRestTransport(
    FirebaseConfig config,
    FirebaseCredentials? credentials,
  ) => RealtimeRestTransport(config: config, credentials: credentials);
}
