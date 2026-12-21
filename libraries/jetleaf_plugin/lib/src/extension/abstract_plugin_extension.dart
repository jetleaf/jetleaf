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

import '../context/plugin_context.dart';
import './plugin_api_version.dart';
import './plugin_extension.dart';
import './plugin_phase.dart';

/// {@template jetleaf_abstract_plugin_extension}
/// Convenience base class implementing the boilerplate of [PluginExtension].
///
/// Subclasses only override what changes:
/// - [obtainId] is still required;
/// - [run] is still required;
/// - everything else has a safe default.
///
/// ### Defaults
/// | Member | Default |
/// | --- | --- |
/// | [readVersion] | `1.0.0` |
/// | [readSupportedApiVersions] | [PluginApiVersion.CURRENT_RANGE] |
/// | [resolvePhases] | `{PluginPhase.generation}` |
/// | [resolveRunsAfter] | `[]` |
/// | [resolvePriority] | `0` |
/// | [isBestEffort] | `false` |
///
/// ### Example
/// ```dart
/// final class SeedExtension extends AbstractPluginExtension {
///   @override
///   String obtainId() => 'seed';
///
///   @override
///   Set<PluginPhase> resolvePhases() => const {PluginPhase.persistence};
///
///   @override
///   Future<void> run(PluginContext context) async {
///     await context.obtainArtifacts().write(
///       relativePath: 'seed.txt',
///       content: 'seeded',
///       owner: obtainId(),
///     );
///   }
/// }
/// ```
///
/// ### See Also
/// - [PluginExtension]
/// - [PluginContext]
/// {@endtemplate}
abstract class AbstractPluginExtension implements PluginExtension {
  /// {@template jetleaf_abstract_plugin_extension_constructor}
  /// Creates a stateless extension base with the conservative defaults
  /// described on [AbstractPluginExtension].
  ///
  /// The constructor takes no arguments and is `const`, so subclasses can
  /// declare `const` constructors and instances stay cheap. It exists so
  /// subclasses inherit the default implementations without repeating them;
  /// [obtainId] and [run] remain abstract and must still be implemented.
  ///
  /// ### Example
  /// ```dart
  /// final class SeedExtension extends AbstractPluginExtension {
  ///   const SeedExtension();
  ///
  ///   @override
  ///   String obtainId() => 'seed';
  ///
  ///   @override
  ///   Future<void> run(PluginContext context) async {}
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [AbstractPluginExtension]
  /// - [PluginExtension]
  /// {@endtemplate}
  const AbstractPluginExtension();

  @override
  String readVersion() => '1.0.0';

  @override
  PluginApiVersionRange readSupportedApiVersions() => PluginApiVersion.CURRENT_RANGE;

  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.generation};

  @override
  List<String> resolveRunsAfter() => const [];

  @override
  int resolvePriority() => 0;

  @override
  bool isBestEffort() => false;

  @override
  Future<void> run(PluginContext context);
}
