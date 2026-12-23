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

/// {@template jetleaf_mongo_driver_auto_configuration}
/// Auto-configuration pod for the MongoDB driver package.
///
/// It makes the driver's package name visible to the Data family by
/// registering it with [DataPackageNames] when the configuration is created:
/// `jetleaf_data_mongo_driver` under the `data_mongo_driver` key. Other
/// components and diagnostics can then resolve the package that owns the
/// driver without importing it.
///
/// The class carries no class-level `@ConditionalOn...` annotation, so it is
/// always present in the AOT registry; it declares no `@Pod` methods, so it
/// contributes nothing else to the container.
///
/// ### Usage Example
/// ```dart
/// final configuration = MongoDriverAutoConfiguration();
/// print(DataPackageNames.get('data_mongo_driver'));
/// // jetleaf_data_mongo_driver
/// ```
///
/// ### See Also
/// - [DataPackageNames]
/// {@endtemplate}
@AutoConfiguration()
@Named(MongoDriverAutoConfiguration.NAME)
final class MongoDriverAutoConfiguration {
  /// {@template jetleaf_mongo_driver_auto_configuration_class}
  /// Reflective [Class] handle for [MongoDriverAutoConfiguration].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor; the pod registry uses
  /// it to identify this configuration without mirrors.
  /// {@endtemplate}
  static final Class<MongoDriverAutoConfiguration> CLASS = Class<MongoDriverAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_driver_auto_configuration_name}
  /// The pod name of this configuration.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.mongo.driver.configuration';

  /// {@template jetleaf_mongo_driver_auto_configuration_package_key}
  /// Registry key under which this package registers itself.
  /// {@endtemplate}
  static const String PACKAGE_KEY = 'data_mongo_driver';

  /// {@template jetleaf_mongo_driver_auto_configuration_package_name}
  /// The Dart package name registered for [PACKAGE_KEY].
  /// {@endtemplate}
  static const String PACKAGE_NAME = 'jetleaf_data_mongo_driver';

  /// {@template jetleaf_mongo_driver_auto_configuration_constructor}
  /// Creates the auto-configuration and registers the driver package name.
  ///
  /// Registration goes through [DataPackageNames.register], which is
  /// idempotent, so constructing the configuration more than once is harmless.
  /// {@endtemplate}
  MongoDriverAutoConfiguration() {
    DataPackageNames.register(PACKAGE_KEY, PACKAGE_NAME);
  }
}
