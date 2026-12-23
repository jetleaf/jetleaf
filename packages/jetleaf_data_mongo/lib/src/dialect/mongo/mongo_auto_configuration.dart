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
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_data/driver.dart';
import 'package:jetleaf_data/jetleaf_data.dart' show DataConfigurer, DataPackageNames, DialectContributor;
import 'package:jetleaf_data/migration.dart';

import '../../configuration/mongo_data_configurer.dart';
import '../../migration/mongo_migration_platform.dart';
import './mongo_dialect.dart';
import './mongo_dialect_contributor.dart';
import './mongo_template.dart';

/// {@template jetleaf_mongo_auto_configuration}
/// Auto-configuration pod for the MongoDB document engine.
///
/// It is separate from `DataAutoConfiguration` so that applications that do
/// not use MongoDB never evaluate (or load) the Mongo template wiring. Each
/// pod method is guarded by [MongoDialect]: it only activates when a MongoDB
/// dialect pod is present, which is the signal that the application targets a
/// document store.
///
/// It registers:
/// - [MongoTemplate] when a [DatabaseClient] is available and no template was
///   defined by the application.
///
/// Creating the configuration also registers the package name with
/// [DataPackageNames].
///
/// ### Usage Example
/// ```dart
/// // Normally discovered automatically through the AOT registry.
/// final configuration = MongoAutoConfiguration();
/// final template = configuration.mongoTemplate(client);
/// ```
///
/// ### See Also
/// - `DataAutoConfiguration`
/// - [MongoDialect]
/// - [MongoTemplate]
/// {@endtemplate}
@AutoConfiguration()
@Named(MongoAutoConfiguration.NAME)
final class MongoAutoConfiguration {
  /// {@template jetleaf_mongo_auto_configuration_constructor}
  /// Creates the MongoDB auto-configuration.
  ///
  /// Construction registers the MongoDB package name with [DataPackageNames]
  /// as a side effect. The dialect contributor performs the same registration,
  /// and [DataPackageNames.register] is idempotent, so creating the
  /// configuration more than once is harmless.
  ///
  /// ### Behavior
  /// - The constructor body runs
  ///   `DataPackageNames.register('data_mongo', DataPackageNames.DATA_MONGO)`.
  /// - It creates no pods; [mongoTemplate] and [mongoMigrationPlatform] are
  ///   evaluated by the container after the configuration is instantiated.
  ///
  /// ### See Also
  /// - [MongoDialect]
  /// - [MongoTemplate]
  /// {@endtemplate}
  MongoAutoConfiguration() {
    DataPackageNames.register('data_mongo', DataPackageNames.DATA_MONGO);
  }

  /// {@template jetleaf_mongo_auto_configuration_class}
  /// Reflective [Class] handle for [MongoAutoConfiguration].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor; the pod registry uses
  /// it to identify this configuration without mirrors.
  /// {@endtemplate}
  static final Class<MongoAutoConfiguration> CLASS = Class<MongoAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_auto_configuration_name}
  /// The name of this MongoDB configuration pod.
  /// {@endtemplate}
  static const String NAME = "jetleaf.data.mongo.configuration";

  /// {@template jetleaf_mongo_auto_configuration_template_pod_name}
  /// The pod name for the MongoDB template.
  /// {@endtemplate}
  static const String MONGO_TEMPLATE_POD_NAME = "jetleaf.data.mongoTemplate";

  /// {@template jetleaf_mongo_auto_configuration_migration_platform_pod_name}
  /// The pod name for the MongoDB document migration platform.
  ///
  /// It identifies the [MongoMigrationPlatform] registered by
  /// [mongoMigrationPlatform], so the engine-neutral migration initializer can
  /// resolve that pod by name instead of by type.
  /// {@endtemplate}
  static const String MONGO_MIGRATION_PLATFORM_POD_NAME = "jetleaf.data.mongoMigrationPlatform";

  /// {@template jetleaf_mongo_auto_configuration_dialect_contributor_pod_name}
  /// The pod name for the MongoDB [DialectContributor].
  ///
  /// The generic dialect-contributor configurer in `jetleaf_data` collects
  /// every contributor pod and applies it to the application's
  /// `ConfigurableDialectRegistry`.
  /// {@endtemplate}
  static const String MONGO_DIALECT_CONTRIBUTOR_POD_NAME = "jetleaf.data.mongoDialectContributor";

  /// {@template jetleaf_mongo_auto_configuration_mongo_dialect_contributor}
  /// Registers the MongoDB [DialectContributor] as a pod.
  ///
  /// The contributor registers the `mongodb` dialect, its `mongo` alias and
  /// the MongoDB URL pattern. Exposing it as a pod lets the engine-neutral
  /// `DialectContributorConfigurer` in `jetleaf_data` apply it without this
  /// package depending on the data configuration class.
  ///
  /// ### Returns
  /// A `const` [MongoDialectContributor]; it keeps no per-instance state.
  ///
  /// ### Behavior
  /// Skipped when the application already defines a
  /// [MongoDialectContributor]. The pod is named
  /// [MONGO_DIALECT_CONTRIBUTOR_POD_NAME].
  ///
  /// ### See Also
  /// - [MongoDialectContributor]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MONGO_DIALECT_CONTRIBUTOR_POD_NAME)
  @ConditionalOnMissingPod(values: [MongoDialectContributor])
  DialectContributor mongoDialectContributor() => const MongoDialectContributor();

  /// {@template jetleaf_mongo_auto_configuration_mongo_template}
  /// Registers a [MongoTemplate] when the MongoDB dialect and a client exist.
  ///
  /// The pod is skipped when the application already defines a
  /// [MongoTemplate] or when either [MongoDialect] or [DatabaseClient] is
  /// missing.
  ///
  /// ### Parameters
  /// - [client]: the database client used to execute document operations.
  ///
  /// ### Returns
  /// A [MongoTemplate] over [client].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MONGO_TEMPLATE_POD_NAME)
  @ConditionalOnMissingPod(values: [MongoTemplate])
  @ConditionalOnPod([MongoDialect, DatabaseClient])
  MongoTemplate mongoTemplate(DatabaseClient client) => MongoTemplate(client);

  /// {@template jetleaf_mongo_auto_configuration_mongo_migration_platform}
  /// Registers the MongoDB document [MigrationPlatform].
  ///
  /// The engine-neutral migration initializer discovers all platform pods and
  /// selects the one whose [MigrationPlatform.supports] accepts the active
  /// dialect. The pod is conditional on [MongoDialect], so it is only created
  /// in applications configured for MongoDB, and it is named
  /// [MONGO_MIGRATION_PLATFORM_POD_NAME] so it can be resolved by name.
  ///
  /// ### Returns
  /// A `const` [MongoMigrationPlatform]; it keeps no per-instance state, so a
  /// single value is shared.
  ///
  /// ### See Also
  /// - [MongoMigrationPlatform]
  /// - [MONGO_MIGRATION_PLATFORM_POD_NAME]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MONGO_MIGRATION_PLATFORM_POD_NAME)
  @ConditionalOnPod([MongoDialect])
  MongoMigrationPlatform mongoMigrationPlatform() => const MongoMigrationPlatform();

  /// {@template jetleaf_mongo_auto_configuration_data_configurer}
  /// Registers the MongoDB [DataConfigurer] when a MongoDB dialect is active.
  ///
  /// The configurer installs the document-reference converter, so `@DBRef`
  /// properties are stored as identifiers and rebuilt on read. It is
  /// conditional on [MongoDialect] so applications that do not target MongoDB
  /// never load it.
  ///
  /// ### Returns
  /// A `const` [MongoDataConfigurer]; it keeps no per-instance state.
  ///
  /// ### See Also
  /// - [MongoDataConfigurer]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod()
  @ConditionalOnPod([MongoDialect])
  DataConfigurer mongoDataConfigurer() => const MongoDataConfigurer();
}