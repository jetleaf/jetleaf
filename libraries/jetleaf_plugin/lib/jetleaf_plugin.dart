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

/// 🧩 **JetLeaf Plugin SPI**
///
/// Contracts shared by the Jetleaf build tool and packages that contribute
/// build-time behavior.
///
/// An extension is a unit of work in the build pipeline: it is discovered from
/// the project or its dependencies, checked against the host's SPI version,
/// ordered against the other extensions, and executed at the pipeline phases it
/// declares. This library defines the vocabulary for all of that:
///
/// - [PluginExtension] / [AbstractPluginExtension] - the extension contract.
/// - [PluginContext] - everything an extension can read or write.
/// - [PluginPhase] / [PluginMode] / [PluginApiVersion] - pipeline vocabulary.
/// - [PluginFileSet] / [PluginReachability] - host data views.
/// - [AnalyzerService] / [PackageGraphService] - analysis services.
/// - [ArtifactSink] / [DiagnosticSink] - outputs.
/// - [PluginException] and its subclasses.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_plugin/jetleaf_plugin.dart';
///
/// final class MyExtension extends AbstractPluginExtension {
///   @override
///   String obtainId() => 'my-extension';
///
///   @override
///   Future<void> run(PluginContext context) async {
///     context.obtainDiagnostics().info('MY001', 'hello from ${context.resolvePackageName()}');
///   }
/// }
/// ```
///
/// ### Convention
///
/// Plugin implementations contributed by a package live under `lib/_plugin/`
/// (see [PluginConventions]). That directory is internal by convention and is
/// not exported from the package's runtime barrel. The SPI itself lives here,
/// and the host lives in `jetleaf_tools`.
///
/// ### See Also
/// - [PluginConventions] for the directory layout.
/// - [PluginApiVersion] for the SPI version an extension must support.
/// - [PluginException] for the failures the host can raise.
library;

export './src/aot/aot_sub_registrar_writer.dart';
export './src/service/analyzer_service.dart';
export './src/output/artifact_sink.dart';
export './src/context/plugin_context.dart';
export './src/extension/abstract_plugin_extension.dart';
export './src/extension/plugin_api_version.dart';
export './src/extension/plugin_extension.dart';
export './src/extension/plugin_mode.dart';
export './src/extension/plugin_phase.dart';
export './src/output/diagnostic_sink.dart';
export './src/files/plugin_file_set.dart';
export './src/service/package_graph_service.dart';
export './src/convention/plugin_conventions.dart';
export './src/exceptions.dart';
export './src/reachability/plugin_reachability.dart';
