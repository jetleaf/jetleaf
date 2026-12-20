// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';

import '../core/migration_models.dart';

/// {@template jetleaf_migration_started_event}
/// Published just before the migration strategy runs.
/// {@endtemplate}
class MigrationStartedEvent extends ApplicationContextEvent {
  /// Operation about to run.
  final MigrationMode mode;

  /// {@macro jetleaf_migration_started_event}
  MigrationStartedEvent(super.source, this.mode);

  @override
  String getPackageName() => PackageNames.DATA;
}

/// {@template jetleaf_migration_completed_event}
/// Published after the migration strategy completes successfully.
/// {@endtemplate}
class MigrationCompletedEvent extends ApplicationContextEvent {
  /// Summary produced by the engine.
  final MigrationResult result;

  /// {@macro jetleaf_migration_completed_event}
  MigrationCompletedEvent(super.source, this.result);

  @override
  String getPackageName() => PackageNames.DATA;
}

/// {@template jetleaf_migration_failed_event}
/// Published when the migration strategy throws.
/// {@endtemplate}
class MigrationFailedEvent extends ApplicationContextEvent {
  /// Operation that failed.
  final MigrationMode mode;

  /// Error raised by the engine.
  final Object error;

  /// {@macro jetleaf_migration_failed_event}
  MigrationFailedEvent(super.source, this.mode, this.error);

  @override
  String getPackageName() => PackageNames.DATA;
}
