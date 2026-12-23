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
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import './firestore_dialect_contributor.dart';

/// {@template jetleaf_firebase_auto_configuration}
/// Auto-configuration for the Firebase adapter package.
///
/// It exists so the Firebase adapter participates in the Jetleaf 
/// auto-configuration lifecycle without forcing anything on applications that
/// do not use Firebase: the class carries only `@AutoConfiguration` and
/// `@Named`, no class-level condition, so the AOT pod writer keeps it in the
/// registry. Applications opt in by depending on this package.
///
/// Construction registers this package's name with [DataPackageNames] under
/// the `data_firebase` key. Registration is idempotent and is also done by
/// [FirestoreDialectContributor], so either path leaves the same mapping.
///
/// The concrete transport, connection factory and client wiring live in
/// `jetleaf_data_firebase_driver`, which depends on the interfaces this
/// package defines; there is no engine-to-engine dependency between the two.
///
/// ### See Also
/// - [FirestoreDialectContributor]
/// - [FirebaseConfig]
/// {@endtemplate}
@AutoConfiguration()
@Named(FirebaseAutoConfiguration.NAME)
final class FirebaseAutoConfiguration {
  /// {@template jetleaf_firebase_auto_configuration_class}
  /// Reflective [Class] handle for [FirebaseAutoConfiguration].
  ///
  /// It identifies the configuration type in the runtime registry without
  /// mirrors and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirebaseAutoConfiguration> CLASS = Class<FirebaseAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_firebase_auto_configuration_name}
  /// The pod name of this configuration:
  /// `"jetleaf.data.firebase.configuration"`.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.firebase.configuration';

  /// {@template jetleaf_firebase_auto_configuration_constructor}
  /// Creates the configuration and registers the Firebase package name.
  ///
  /// The constructor body runs
  /// `DataPackageNames.register('data_firebase', 'jetleaf_data_firebase')`.
  /// It creates no other state.
  /// {@endtemplate}
  FirebaseAutoConfiguration() {
    DataPackageNames.register(
      FirestoreDialectContributor.PACKAGE_KEY,
      FirestoreDialectContributor.PACKAGE_NAME,
    );
  }
}
