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

/// {@template jetleaf_plugin_mode}
/// The kind of build an extension is running in.
///
/// The pipeline runs in several modes that share the same extension API but
/// expect different output: a production [build], a [test] registry,
/// proxy-only generation ([proxy]) and iterative [dev] work. Extensions read
/// the mode to decide which artifacts to emit and which work they can skip.
///
/// A mode is fixed for the duration of one run and is obtained from the
/// invocation context through `PluginContext.resolveMode()`. `PluginContext`
/// also exposes `isForTests()` when only the test/production distinction is
/// needed.
///
/// ### See Also
/// - `PluginContext`
/// - [PluginMode.build]
/// - [PluginMode.test]
/// - [PluginMode.proxy]
/// - [PluginMode.dev]
/// {@endtemplate}
enum PluginMode {
  /// {@template jetleaf_plugin_mode_build}
  /// A normal application build: the artifacts an application ships with.
  ///
  /// The host produces the output the application runs with, so an extension
  /// should emit its production sources, contribute its registry entries and
  /// write any manifest the runtime reads. This is the mode of an ordinary
  /// build and the one where completeness matters more than speed.
  ///
  /// ### See Also
  /// - [PluginMode]
  /// {@endtemplate}
  build,

  /// {@template jetleaf_plugin_mode_test}
  /// A test build: the test registry and test-only sources.
  ///
  /// The host prepares what the test suite needs, so an extension should
  /// register the declarations tests exercise and may omit production-only
  /// artifacts. Prefer checking `PluginContext.isForTests()` when the decision
  /// is only "tests or not"; use this value when test output differs from a
  /// regular build in more ways.
  ///
  /// ### See Also
  /// - [PluginMode]
  /// {@endtemplate}
  test,

  /// {@template jetleaf_plugin_mode_proxy}
  /// Proxy-only generation, without rebuilding caches or the registry.
  ///
  /// The host regenerates the data-proxy sources only, so an extension that
  /// contributes proxies should do that work and leave cache and registry
  /// writes alone. Writes still go through the owner-scoped artifact sink, so
  /// the host can clean up exactly what was produced.
  ///
  /// ### See Also
  /// - [PluginMode]
  /// {@endtemplate}
  proxy,

  /// {@template jetleaf_plugin_mode_dev}
  /// Development and hot reload.
  ///
  /// The host rebuilds while a developer iterates, often repeatedly and
  /// incrementally. Extensions should favor fast, incremental output over the
  /// full artifacts of [build] and must tolerate being run many times against
  /// a partially updated workspace.
  ///
  /// ### See Also
  /// - [PluginMode]
  /// {@endtemplate}
  dev,
}
