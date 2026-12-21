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

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_schema_migration_annotation}
/// Stereotype that registers a [Migration] subclass as a pod, making it
/// discoverable by `PodMigrationSource`.
///
/// Equivalent to annotating the class with `@Component()`, but expresses intent.
///
/// ### Usage Example
/// ```dart
/// @SchemaMigration()
/// final class CreateUsers extends Migration {
///   const CreateUsers();
///
///   @override
///   MigrationVersion getVersion() => MigrationVersion.parse('V1__create_users');
///
///   @override
///   Future<void> up(MigrationOperations operations) =>
///       operations.execute('CREATE TABLE users (id INTEGER PRIMARY KEY)');
/// }
/// ```
/// {@endtemplate}
@Target({TargetKind.classType})
@Component()
class SchemaMigration extends ReflectableAnnotation with EqualsAndHashCode {
  /// Reflective [Class] handle for [SchemaMigration].
  static final Class<SchemaMigration> CLASS = Class<SchemaMigration>(null, PackageNames.DATA);

  /// Optional pod name.
  final String? name;

  /// {@macro jetleaf_schema_migration_annotation}
  const SchemaMigration([this.name]);

  @override
  Type get annotationType => SchemaMigration;

  @override
  List<Object?> equalizedProperties() => [name];
}