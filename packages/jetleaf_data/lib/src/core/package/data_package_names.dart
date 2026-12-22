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

/// {@template jetleaf_data_package_names}
/// Extensible catalogue of package names owned by the JetLeaf Data family.
///
/// [PackageNames] in `jetleaf_core` is a closed class of constants: adding a
/// package there means editing core. The Data family grows by splitting into
/// packages (`jetleaf_data_sql`, `jetleaf_data_mongo`, …), so this class keeps
/// the same constant style for the names it knows and adds a registration API
/// that a new package can call from its own code:
/// ```dart
/// import 'package:jetleaf_data/jetleaf_data.dart';
///
/// void registerMySqlDataPackage() {
///   DataPackageNames.register('data_sql', DataPackageNames.DATA_SQL);
/// }
/// ```
///
/// ### Contract and invariants
/// - [DATA] is exactly [PackageNames.DATA]; existing code that uses the core
///   constant keeps working unchanged.
/// - Keys are case-insensitive and normalized to lower case. Registering an
///   existing key replaces its value.
/// - Empty keys or values are rejected with [IllegalArgumentException];
///   [require] raises [IllegalStateException] for an unknown key.
/// - The registry is process-wide shared state, like the other JetLeaf
///   registries. Registrations are visible to every component in the isolate.
///
/// ### See Also
/// - [PackageNames]
/// {@endtemplate}
final class DataPackageNames {
  /// {@template jetleaf_data_package_names_private_constructor}
  /// Prevents instantiation: [DataPackageNames] is a namespace, not an object.
  ///
  /// Every member is `static` and the registry lives in [_contributions], so
  /// an instance would hold no state. The private constructor keeps the class
  /// non-instantiable while allowing it to be declared `final`.
  /// {@endtemplate}
  DataPackageNames._();

  /// {@template jetleaf_data_package_names_data}
  /// The core data package name: [PackageNames.DATA] (`"jetleaf_data"`).
  ///
  /// It is exactly the core constant, not a copy of its value, so code that
  /// compares a [Class]'s package against [PackageNames.DATA] keeps matching.
  /// It is also the value seeded under the `data` key in [_contributions].
  /// {@endtemplate}
  static const String DATA = PackageNames.DATA;

  /// {@template jetleaf_data_package_names_data_sql}
  /// The SQL support package name: `"jetleaf_data_sql"`.
  ///
  /// It is derived from [PackageNames.MAIN] so it stays consistent if the
  /// framework prefix ever changes.
  /// {@endtemplate}
  static const String DATA_SQL = '${PackageNames.MAIN}_data_sql';

  /// {@template jetleaf_data_package_names_data_mongo}
  /// The MongoDB support package name: `"jetleaf_data_mongo"`.
  ///
  /// It is derived from [PackageNames.MAIN] so it stays consistent if the
  /// framework prefix ever changes. `jetleaf_data_mongo` registers it under
  /// the `data_mongo` key from its own dialect contributor and auto-configuration.
  /// {@endtemplate}
  static const String DATA_MONGO = '${PackageNames.MAIN}_data_mongo';

  /// {@template jetleaf_data_package_names_contributions}
  /// Registered key-to-package-name mappings.
  ///
  /// Seeded with `data` and `data_sql`; every other package (including
  /// `jetleaf_data_mongo`) registers its own name through [register].
  /// Access is synchronized because it is shared mutable state.
  /// {@endtemplate}
  static final Map<String, String> _contributions = <String, String>{
    'data': DATA,
    'data_sql': DATA_SQL,
  };

  /// {@template jetleaf_data_package_names_register}
  /// Registers [packageName] under [key].
  ///
  /// New packages call this from their own library so the Data family knows
  /// about them without an edit to `jetleaf_data` or `jetleaf_core`.
  ///
  /// ### Parameters
  /// - [key]: a non-empty logical name, such as `'data_sql'`. It is trimmed
  ///   and lower-cased.
  /// - [packageName]: a non-empty Dart package name, such as
  ///   `'jetleaf_data_sql'`. It is trimmed.
  ///
  /// ### Throws
  /// [IllegalArgumentException] if [key] or [packageName] is blank.
  ///
  /// ### Example
  /// ```dart
  /// DataPackageNames.register('data_mongo', DataPackageNames.DATA_MONGO);
  /// ```
  /// {@endtemplate}
  static void register(String key, String packageName) {
    final normalizedKey = key.trim().toLowerCase();
    final normalizedName = packageName.trim();

    if (normalizedKey.isEmpty) {
      throw IllegalArgumentException('Package name key must not be empty');
    }
    if (normalizedName.isEmpty) {
      throw IllegalArgumentException('Package name for key "$key" must not be empty');
    }

    synchronized(_contributions, () => _contributions[normalizedKey] = normalizedName);
  }

  /// {@template jetleaf_data_package_names_get}
  /// Returns the package name registered under [key], or `null`.
  ///
  /// [key] is matched case-insensitively. Use [require] when a missing
  /// registration is an error.
  /// {@endtemplate}
  static String? get(String key) => synchronized(_contributions, () => _contributions[key.trim().toLowerCase()]);

  /// {@template jetleaf_data_package_names_require}
  /// Returns the package name registered under [key].
  ///
  /// ### Throws
  /// [IllegalStateException] if [key] is not registered.
  /// {@endtemplate}
  static String require(String key) {
    final value = get(key);
    if (value == null) {
      throw IllegalStateException('No package name registered for key "$key". Available: ${getKeys().join(', ')}');
    }
    return value;
  }

  /// {@template jetleaf_data_package_names_is_registered}
  /// Returns `true` if [key] has a registered package name.
  ///
  /// It is the boolean form of `get(key) != null`, matched case-insensitively
  /// and trimmed like [get], for guards that only need to know whether a
  /// package registered itself.
  /// {@endtemplate}
  static bool isRegistered(String key) => get(key) != null;

  /// {@template jetleaf_data_package_names_get_keys}
  /// Returns the sorted list of registered keys.
  ///
  /// The list is a snapshot; mutating it does not affect the registry.
  /// {@endtemplate}
  static List<String> getKeys() => synchronized(_contributions, () => _contributions.keys.toList()..sort());

  /// {@template jetleaf_data_package_names_get_contributions}
  /// Returns an unmodifiable snapshot of every key-to-package-name mapping.
  ///
  /// The copy is taken under the registry lock, so it is consistent even while
  /// another isolate-local callback registers a package. Later registrations do
  /// not appear in a snapshot already returned; call it again to observe them.
  /// {@endtemplate}
  static Map<String, String> getContributions() =>
      synchronized(_contributions, () => Map<String, String>.unmodifiable(Map<String, String>.of(_contributions)));
}
