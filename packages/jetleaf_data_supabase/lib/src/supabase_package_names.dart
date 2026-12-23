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

/// {@template jetleaf_supabase_package_names}
/// Package-name constants for `jetleaf_data_supabase`.
///
/// The Jetleaf Data family discovers optional engine packages through
/// [DataPackageNames], a process-wide registry keyed by a short logical name.
/// This class holds the key and the Dart package name used when this package
/// registers itself, so the auto-configuration and the dialect contributor
/// agree on one spelling instead of repeating string literals.
///
/// ### Contract and invariants
/// - [KEY] is the registry key (`data_supabase`) and is case-insensitive once
///   registered.
/// - [PACKAGE] is the Dart package name (`jetleaf_data_supabase`) and must
///   match `pubspec.yaml`.
/// - Registration is idempotent: registering the same pair twice replaces the
///   value with an equal one.
///
/// ### Example
/// ```dart
/// DataPackageNames.register(SupabasePackageNames.KEY, SupabasePackageNames.PACKAGE);
/// ```
///
/// ### See Also
/// - [DataPackageNames]
/// {@endtemplate}
final class SupabasePackageNames {
  /// {@template jetleaf_supabase_package_names_private_constructor}
  /// Prevents instantiation: the class is a namespace for constants.
  ///
  /// Every member is `static`, so an instance would hold no state.
  /// {@endtemplate}
  SupabasePackageNames._();

  /// {@template jetleaf_supabase_package_names_key}
  /// Registry key under which this package registers itself: `data_supabase`.
  ///
  /// [DataPackageNames] lower-cases keys, so the value is already canonical.
  /// {@endtemplate}
  static const String KEY = 'data_supabase';

  /// {@template jetleaf_supabase_package_names_package}
  /// Dart package name of this package: `jetleaf_data_supabase`.
  /// {@endtemplate}
  static const String PACKAGE = 'jetleaf_data_supabase';
}
