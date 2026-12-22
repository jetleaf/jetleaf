import 'package:jetleaf_core/lang.dart';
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

import './migration_checksum.dart';
import '../core/migration.dart';

/// {@template jetleaf_data_migration_checksum_fnv1a_migration_checksum}
/// The default [MigrationChecksum]: 64-bit FNV-1a.
///
/// It absorbs every fragment of `Migration.checksumPayload()` in order,
/// XORing each UTF-16 code unit into the hash and multiplying by the FNV prime
/// `0x100000001b3`, masked to 64 bits. The hash starts at the FNV offset basis
/// `0xcbf29ce484222325`. The result is lowercase hexadecimal, padded to 16
/// characters.
///
/// Fragments are absorbed **without separators**, which is deliberate: the
/// output is kept byte-stable so existing history rows stay valid after an
/// upgrade. Changing the algorithm would make every applied migration look
/// modified.
///
/// It is registered as a pod when no other [MigrationChecksum] is present.
///
/// ### Contract and invariants
/// - The same payload always yields the same 16-character string.
/// - The algorithm is fixed for a history table; rows written by this
///   implementation cannot be validated by a different algorithm.
///
/// ### Example
/// ```dart
/// const checksum = FnV1aMigrationChecksum();
/// final value = checksum.compute(migration);
/// print(value.length); // 16
/// ```
///
/// ### See Also
/// - [MigrationChecksum]
/// - [Migration]
/// {@endtemplate}
final class FnV1aMigrationChecksum implements MigrationChecksum {
  /// {@template jetleaf_data_migration_checksum_fnv1a_migration_checksum_class}
  /// Reflective [Class] handle for [FnV1aMigrationChecksum].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  ///
  /// It is registered under [PackageNames.DATA] and is the handle a
  /// configuration uses to resolve this default checksum algorithm.
  /// {@endtemplate}
  static final Class<FnV1aMigrationChecksum> CLASS = Class<FnV1aMigrationChecksum>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_checksum_fnv1a_migration_checksum_constructor}
  /// Creates the stateless checksum.
  ///
  /// It holds no configuration, so it is `const` and one instance serves every
  /// migration. The FNV constants are local to `compute`, so there is nothing
  /// to pass in and nothing to keep in sync between instances.
  ///
  /// ### Example
  /// ```dart
  /// const checksum = FnV1aMigrationChecksum();
  /// ```
  ///
  /// ### See Also
  /// - [MigrationChecksum.compute]
  /// {@endtemplate}
  const FnV1aMigrationChecksum();

  @override
  String compute(Migration migration) {
    var hash = 0xcbf29ce484222325;
    const prime = 0x100000001b3;

    for (final fragment in migration.checksumPayload()) {
      for (final unit in fragment.codeUnits) {
        hash ^= unit;
        hash = (hash * prime) & 0xffffffffffffffff;
      }
    }

    return hash.toRadixString(16).padLeft(16, '0');
  }
}