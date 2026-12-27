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
import 'package:jetleaf_data/jetleaf_data.dart';

import './firestore_dialect.dart';

/// {@template jetleaf_firestore_dialect_contributor}
/// [DialectContributor] for Firestore.
///
/// It registers [FirestoreDialect] under the names `firestore` and `firebase`,
/// adds a URL pattern matching `firestore` so a connection string can select
/// the dialect, and registers this package's name with [DataPackageNames].
///
/// The contributor is how the Firestore dialect reaches a
/// [ConfigurableDialectRegistry] without `jetleaf_data` knowing about
/// Firebase: an application adds it to the registry, or a driver package that
/// depends on this adapter does.
///
/// ### Contract and invariants
/// - [contribute] is idempotent: registering the same names twice replaces
///   the factories, and [DataPackageNames.register] replaces the same key.
/// - It opens no connection; it only registers a dialect factory and a URL
///   matcher.
///
/// ### See Also
/// - [FirestoreDialect]
/// - [DialectContributor]
/// {@endtemplate}
final class FirestoreDialectContributor implements DialectContributor {
  /// {@template jetleaf_firestore_dialect_contributor_class}
  /// Reflective [Class] handle for [FirestoreDialectContributor].
  ///
  /// It identifies the contributor type in the runtime registry without
  /// mirrors and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirestoreDialectContributor> CLASS = Class<FirestoreDialectContributor>(null, PackageNames.DATA);

  /// {@template jetleaf_firestore_dialect_contributor_package_key}
  /// The [DataPackageNames] key this package registers: `data_firebase`.
  /// {@endtemplate}
  static const String PACKAGE_KEY = 'data_firebase';

  /// {@template jetleaf_firestore_dialect_contributor_package_name}
  /// The Dart package name registered under [PACKAGE_KEY]:
  /// `jetleaf_data_firebase`.
  /// {@endtemplate}
  static const String PACKAGE_NAME = 'jetleaf_data_firebase';

  /// {@template jetleaf_firestore_dialect_contributor_constructor}
  /// Creates a stateless contributor.
  ///
  /// The constructor is `const` because the contributor keeps no state; one
  /// value can be shared by every registry.
  /// {@endtemplate}
  const FirestoreDialectContributor();

  @override
  String getName() => 'firestore';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    DataPackageNames.register(PACKAGE_KEY, PACKAGE_NAME);
    registry.register('firestore', FirestoreDialect.new);
    registry.register('firebase', FirestoreDialect.new);
    registry.registerUrlPattern(RegExp('firestore', caseSensitive: false), 'firestore');
  }
}
