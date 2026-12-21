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

import 'package:jetleaf_core/lang.dart';

import './naming_strategies.dart';

/// {@template jetleaf_naming_strategy}
/// Strategy contract for translating Dart class and field identifiers into
/// physical database **table** and **column** names.
///
/// | Strategy | Class `UserProfile` | Field `createdAt` |
/// |----------|---------------------|-------------------|
/// | [SnakeCaseNamingStrategy] | `user_profile` | `created_at` |
/// | [CamelCaseNamingStrategy] | `userProfile` | `createdAt` |
/// | [KebabCaseNamingStrategy] | `user-profile` | `created-at` |
///
/// ### See Also
/// - [SnakeCaseNamingStrategy]
/// - [CamelCaseNamingStrategy]
/// - [KebabCaseNamingStrategy]
/// {@endtemplate}
abstract class NamingStrategy with EqualsAndHashCode {
  /// {@template jetleaf_naming_strategy_class_handle}
  /// Reflective [Class] handle for [NamingStrategy].
  ///
  /// A [Class] is Jetleaf's unified reflection descriptor for a Dart type,
  /// exposing its declaration, annotations and members at runtime. This
  /// handle names the strategy contract with `null` as the protection domain,
  /// meaning the current domain, and [PackageNames.DATA] as its package.
  ///
  /// ### See Also
  /// - [NamingStrategy]
  /// {@endtemplate}
  static final Class<NamingStrategy> CLASS = Class<NamingStrategy>(null, PackageNames.DATA);

  /// {@template jetleaf_naming_strategy_snake_case}
  /// Canonical `snake_case` naming strategy (`UserProfile` → `user_profile`).
  ///
  /// A ready-made [SnakeCaseNamingStrategy] constant, and the same default
  /// used by `EntityMetadataBuilder`. Prefer it over constructing a new
  /// instance when you need conventional SQL-style naming.
  ///
  /// ### Example
  /// ```dart
  /// print(NamingStrategy.snakeCase.classToTableName('UserProfile')); // user_profile
  /// print(NamingStrategy.snakeCase.fieldToColumnName('createdAt'));  // created_at
  /// ```
  ///
  /// ### See Also
  /// - [SnakeCaseNamingStrategy]
  /// {@endtemplate}
  static const NamingStrategy snakeCase = SnakeCaseNamingStrategy();

  /// {@template jetleaf_naming_strategy_camel_case}
  /// Canonical `camelCase` naming strategy (`UserProfile` → `userProfile`).
  ///
  /// A ready-made [CamelCaseNamingStrategy] constant. It keeps field names
  /// as written and only lowercases the leading character of class names,
  /// which suits document stores and JavaScript-facing property names.
  ///
  /// ### Example
  /// ```dart
  /// print(NamingStrategy.camelCase.classToTableName('UserProfile')); // userProfile
  /// print(NamingStrategy.camelCase.fieldToColumnName('created_at')); // created_at
  /// ```
  ///
  /// ### See Also
  /// - [CamelCaseNamingStrategy]
  /// {@endtemplate}
  static const NamingStrategy camelCase = CamelCaseNamingStrategy();

  /// {@template jetleaf_naming_strategy_kebab_case}
  /// Canonical `kebab-case` naming strategy (`UserProfile` → `user-profile`).
  ///
  /// A ready-made [KebabCaseNamingStrategy] constant. It produces
  /// hyphen-separated lowercase names, useful for URL slugs and some document
  /// stores.
  ///
  /// ### Example
  /// ```dart
  /// print(NamingStrategy.kebabCase.classToTableName('UserProfile')); // user-profile
  /// print(NamingStrategy.kebabCase.fieldToColumnName('createdAt'));  // created-at
  /// ```
  ///
  /// ### See Also
  /// - [KebabCaseNamingStrategy]
  /// {@endtemplate}
  static const NamingStrategy kebabCase = KebabCaseNamingStrategy();

  /// {@template jetleaf_naming_strategy_constructor}
  /// Const constructor for subclasses.
  ///
  /// The base class has no state; concrete strategies are stateless and
  /// `const`, so they can be used as compile-time constants.
  /// {@endtemplate}
  const NamingStrategy();

  /// {@template jetleaf_naming_strategy_class_to_table_name}
  /// Converts an entity class [simpleName] into its physical table or
  /// collection name.
  ///
  /// The metadata builder calls it only when neither `@Table.name` nor
  /// `@Entity.tableName` is set, so the strategy is the fallback source of
  /// table names during metadata construction.
  ///
  /// ### Parameters
  /// - [simpleName]: the unqualified Dart class name, for example
  ///   `UserProfile`.
  ///
  /// ### Returns
  /// The mapped table or collection name. Implementations return
  /// [simpleName] unchanged when there is nothing to transform.
  /// {@endtemplate}
  String classToTableName(String simpleName);

  /// {@template jetleaf_naming_strategy_field_to_column_name}
  /// Converts an entity [fieldName] into its physical column or document key
  /// name.
  ///
  /// The metadata builder calls it for every mapped field that has no
  /// explicit `@Column.name`, so it defines the default physical name of a
  /// column or document property.
  ///
  /// ### Parameters
  /// - [fieldName]: the Dart field name, for example `createdAt`.
  ///
  /// ### Returns
  /// The mapped column or key name; never `null`.
  /// {@endtemplate}
  String fieldToColumnName(String fieldName);

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}