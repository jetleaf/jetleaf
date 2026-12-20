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

import 'dart:io';

/// {@template jetleaf_package_discovery}
/// Per-package policy that decides whether a Jetleaf-ecosystem package is
/// always treated as a reachability root by `jl build`.
///
/// The build prunes dependency files that the Dart import graph never reaches.
/// Jetleaf infrastructure is selected dynamically at runtime (application
/// contexts, auto-configuration pods, filters), so user code often imports none
/// of it and the graph alone would prune code that is required to boot. Every
/// package in the Jetleaf ecosystem is therefore seeded as a root by default;
/// this enum lets a package opt out of that seeding.
///
/// - [auto] (default): seed every Jetleaf package as a root, imported or not.
/// - [onImport]: seed the package only when the import graph reaches it.
///
/// The value is read from the package's `pubspec.yaml` by
/// [PackageDiscoveryPolicy.readFromPubspec] and consulted by
/// `ReachablePackageResolver.shouldSeed` in the build tool:
///
/// ```yaml
/// jetleaf:
///   discovery: on-import
/// ```
///
/// ### See Also
/// - [PackageDiscoveryPolicy]
/// - [PackageDiscovery.parse]
/// {@endtemplate}
enum PackageDiscovery {
  /// {@template jetleaf_tools_package_discovery_auto}
  /// Seeds the owning package as a reachability root unconditionally.
  ///
  /// This is the default and the historical behaviour: the package's sources
  /// are kept whether or not anything imports them. It exists because the
  /// framework picks classes dynamically at runtime, so no static import may
  /// point at them; pruning them would produce an AOT registry that cannot
  /// boot.
  ///
  /// [PackageDiscovery.parse] returns it for missing, unknown or malformed
  /// pubspec values, so an existing project keeps its behaviour.
  ///
  /// ### See Also
  /// - [PackageDiscovery.onImport]
  /// {@endtemplate}
  auto,

  /// {@template jetleaf_tools_package_discovery_on_import}
  /// Seeds the owning package only when the import graph reaches it.
  ///
  /// Use it for packages whose runtime selection is fully captured by imports,
  /// or for packages that are intentionally opt-in: such a package is treated
  /// like any ordinary dependency and pruned when nothing imports it.
  ///
  /// [PackageDiscovery.parse] returns it for `on-import`, `on_import`,
  /// `on import`, `import` and `imported` after normalization.
  ///
  /// ### See Also
  /// - [PackageDiscovery.auto]
  /// {@endtemplate}
  onImport;

  /// {@template jetleaf_tools_package_discovery_parse}
  /// Converts a raw pubspec value into a [PackageDiscovery].
  ///
  /// [value] is the text after `discovery:` and may be `null` when the key is
  /// missing. The parser trims it, strips single and double quotes, lowercases
  /// it and removes `-`, `_` and spaces, so `on-import`, `on_import` and
  /// `"on import"` are all equivalent.
  ///
  /// ### Parameters
  /// - [value]: the raw pubspec value, or `null` when absent.
  ///
  /// ### Returns
  /// [PackageDiscovery.onImport] for `onimport`, `import` and `imported`;
  /// [PackageDiscovery.auto] for every other value, including `null`.
  ///
  /// ### Notes
  /// Unknown values silently fall back to [PackageDiscovery.auto] instead of
  /// throwing, so a typo never breaks a build.
  ///
  /// ### Example
  /// ```dart
  /// PackageDiscovery.parse('on-import'); // PackageDiscovery.onImport
  /// PackageDiscovery.parse('auto');      // PackageDiscovery.auto
  /// PackageDiscovery.parse(null);        // PackageDiscovery.auto
  /// ```
  ///
  /// ### See Also
  /// - [PackageDiscoveryPolicy.readFromPubspec]
  /// {@endtemplate}
  static PackageDiscovery parse(String? value) {
    final normalized = (value ?? '')
      .trim()
      .replaceAll('"', '')
      .replaceAll("'", '')
      .toLowerCase()
      .replaceAll(RegExp(r'[-_ ]'), '');

    return switch (normalized) {
      'onimport' || 'import' || 'imported' => PackageDiscovery.onImport,
      _ => PackageDiscovery.auto,
    };
  }
}

/// {@template jetleaf_package_discovery_policy}
/// Reads the `jetleaf.discovery` setting from package pubspecs.
///
/// This is the entry point the build's reachability resolver uses to turn a
/// package's `pubspec.yaml` into a [PackageDiscovery]. The parser is line
/// based, so the build tool does not need a YAML dependency. It understands
/// both the block form and the inline map form:
///
/// ```yaml
/// jetleaf:
///   discovery: on-import
/// ```
///
/// ```yaml
/// jetleaf: { discovery: on-import }
/// ```
///
/// Only a top-level `jetleaf:` section counts: a dependency named `jetleaf`
/// nested under `dependencies:` is ignored. The class holds no state and is
/// never instantiated; it is a namespace for [readFromPubspec] and the two
/// pubspec keys.
///
/// ### See Also
/// - [PackageDiscovery]
/// - [PackageDiscoveryPolicy.readFromPubspec]
/// {@endtemplate}
final class PackageDiscoveryPolicy {
  /// {@template jetleaf_tools_package_discovery_policy_section}
  /// Top-level pubspec section that holds Jetleaf settings (`jetleaf`).
  ///
  /// [readFromPubspec] only enters a section whose key is exactly this string
  /// at column zero, which keeps a `jetleaf` dependency entry from being read
  /// as configuration.
  ///
  /// ### See Also
  /// - [PackageDiscoveryPolicy.DISCOVERY_KEY]
  /// {@endtemplate}
  static const String SECTION = 'jetleaf';

  /// {@template jetleaf_tools_package_discovery_policy_discovery_key}
  /// Key inside [SECTION] that selects the discovery mode (`discovery`).
  ///
  /// Its value is handed to [PackageDiscovery.parse].
  ///
  /// ### See Also
  /// - [PackageDiscoveryPolicy.SECTION]
  /// {@endtemplate}
  static const String DISCOVERY_KEY = 'discovery';

  /// {@template jetleaf_tools_package_discovery_policy_constructor}
  /// Prevents instantiation: [PackageDiscoveryPolicy] is a namespace for the
  /// pubspec parser and its constants.
  ///
  /// The constructor is private and constant, so no instance can be created
  /// from outside the library and there is no state to configure.
  /// {@endtemplate}
  const PackageDiscoveryPolicy._();

  /// {@template jetleaf_tools_package_discovery_policy_read_from_pubspec}
  /// Reads `jetleaf.discovery` from [pubspec] and resolves it to a
  /// [PackageDiscovery].
  ///
  /// ### Parameters
  /// - [pubspec]: the package's `pubspec.yaml`, read synchronously.
  ///
  /// ### Returns
  /// [PackageDiscovery.auto] when the file is missing, the key is absent or
  /// the value is unknown; otherwise the mode named by the key.
  ///
  /// ### Behavior
  /// The file is scanned line by line:
  /// 1. `#` comments and blank lines are ignored.
  /// 2. A top-level line starting with `jetleaf:` opens the section. If it
  ///    carries an inline map (`jetleaf: { discovery: on-import }`), the
  ///    `discovery` entry is extracted immediately.
  /// 3. Inside the section, a line starting with `discovery:` is parsed.
  /// 4. Any line indented at or less than the section header closes it.
  ///
  /// ### Notes
  /// - Indentation is what separates the real section from a `jetleaf`
  ///   dependency nested under `dependencies:`.
  /// - The scan is line based, not a YAML parser: text after `#` is dropped,
  ///   and constructs such as anchors or multi-line scalars are not understood.
  /// - The first `discovery:` entry found wins; later ones are not read.
  ///
  /// ### Example
  /// ```dart
  /// final policy = PackageDiscoveryPolicy.readFromPubspec(
  ///   File('pubspec.yaml'),
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [PackageDiscovery.parse]
  /// - [PackageDiscoveryPolicy.SECTION]
  /// - [PackageDiscoveryPolicy.DISCOVERY_KEY]
  /// {@endtemplate}
  static PackageDiscovery readFromPubspec(File pubspec) {
    if (!pubspec.existsSync()) return PackageDiscovery.auto;

    var inSection = false;
    var sectionIndent = -1;

    for (final rawLine in pubspec.readAsLinesSync()) {
      final withoutComment = rawLine.split('#').first;
      if (withoutComment.trim().isEmpty) continue;

      final indent = withoutComment.length - withoutComment.trimLeft().length;
      final trimmed = withoutComment.trim();

      if (!inSection) {
        // Only the top-level section counts; a dependency named `jetleaf`
        // lives under `dependencies:` and must not be mistaken for it.
        if (indent != 0 || !trimmed.startsWith('$SECTION:')) continue;

        final inline = trimmed.substring(SECTION.length + 1).trim();
        if (inline.startsWith('{')) {
          final match = RegExp('$DISCOVERY_KEY\\s*:\\s*([^,}]+)').firstMatch(inline);
          return PackageDiscovery.parse(match?.group(1));
        }

        inSection = true;
        sectionIndent = indent;
        continue;
      }

      if (indent <= sectionIndent) {
        inSection = false;
        continue;
      }

      if (trimmed.startsWith('$DISCOVERY_KEY:')) {
        return PackageDiscovery.parse(trimmed.substring(DISCOVERY_KEY.length + 1));
      }
    }

    return PackageDiscovery.auto;
  }
}
