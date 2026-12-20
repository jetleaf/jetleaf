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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_auditor_aware}
/// Strategy interface for resolving the **current auditor** (user or principal
/// identifier) when populating `@CreatedBy` and `@LastModifiedBy` entity fields.
///
/// Applications or security modules (such as `jetleaf_security`) register a
/// pod implementing [AuditorAware] to integrate identity resolution with
/// automatic entity auditing. The auditing machinery asks it for the auditor
/// at the moment it stamps an entity, so an implementation should read the
/// active request or security context rather than capture a value up front.
///
/// The type parameter [T] is the identifier type stored in the audited fields,
/// such as [String] or an account id.
///
/// ### Contract and invariants
/// - Return `null` when there is no authenticated principal; auditing then
///   leaves the field unset.
/// - The method may complete synchronously or asynchronously ([FutureOr]).
///
/// ### Usage Example
/// ```dart
/// @Service()
/// final class SecurityAuditorAware implements AuditorAware<String> {
///   @override
///   FutureOr<String?> getCurrentAuditor() => 'system-admin';
/// }
/// ```
///
/// ### See Also
/// - `CreatedBy`
/// - `LastModifiedBy`
/// {@endtemplate}
@Generic(AuditorAware)
abstract interface class AuditorAware<T> {
  /// {@template jetleaf_auditor_aware_class}
  /// Reflective [Class] handle for [AuditorAware].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration, built
  /// here from a `null` source and the `jetleaf_data` package name. The
  /// [Generic] annotation on the declaration preserves its generic type
  /// information, which would otherwise be erased at runtime.
  ///
  /// ### See Also
  /// - [AuditorAware]
  /// {@endtemplate}
  static final Class<AuditorAware> CLASS = Class<AuditorAware>(null, PackageNames.DATA);

  /// {@template jetleaf_auditor_aware_get_current_auditor}
  /// Returns the current auditor identifier.
  ///
  /// Called when an audited field is stamped, typically per entity write, so
  /// it should reflect the principal active in the current execution context.
  /// It may complete synchronously or return a future.
  ///
  /// ### Returns
  /// The auditor of type [T], or `null` when no principal is active.
  /// {@endtemplate}
  FutureOr<T?> getCurrentAuditor();
}