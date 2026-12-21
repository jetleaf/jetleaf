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

import 'package:analyzer/dart/analysis/results.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_plugin_resolvable}
/// Callback that receives a fully resolved compilation unit.
///
/// A [ResolvedUnitResult] is the analyzer's result for one file: it exposes
/// the parsed AST (`unit`), the resolved element model and the diagnostics
/// collected for that unit. Extensions pass a callback of this shape to
/// [AnalyzerService.withResolvedUnit] to inspect a file and return a value of
/// their own type [R].
///
/// ### Type parameters
/// - [R]: the value the callback returns to the caller of
///   [AnalyzerService.withResolvedUnit].
///
/// ### Example
/// ```dart
/// final Resolvable<int> countDeclarations = (unit) async => unit.unit.declarations.length;
/// ```
/// {@endtemplate}
typedef Resolvable<R> = Future<R> Function(ResolvedUnitResult unit);

/// {@template jetleaf_plugin_analyzer_service}
/// Analyzer access shared by extensions.
///
/// Resolving Dart source is expensive, so the build keeps one analysis context
/// for the whole run and hands the same instance to every extension through
/// `PluginContext.readAnalyzer`. Resolving the same file twice is therefore
/// cheap, and an extension never has to create or dispose a context itself.
///
/// Implementations are supplied by the host; extensions depend only on this
/// contract. The host disposes the service when the build finishes.
///
/// ### Example
/// ```dart
/// final classes = await context.readAnalyzer().withResolvedUnit(
///   path,
///   (unit) => unit.unit.declarations.whereType<ClassDeclaration>().toList(),
/// );
/// ```
///
/// ### See Also
/// - `PluginContext.readAnalyzer`
/// - `PackageGraphService`
/// {@endtemplate}
abstract interface class AnalyzerService {
  /// {@template jetleaf_plugin_analyzer_service_class}
  /// Reflective [Class] handle for [AnalyzerService].
  ///
  /// [Class] is the framework's reified type descriptor. This constant lets
  /// code identify the analyzer service as a type - for lookups, logging and
  /// reflective dispatch - without an instance. [PackageNames.PLUGIN] records
  /// the package that declares it.
  ///
  /// ### See Also
  /// - [AnalyzerService]
  /// {@endtemplate}
  static final Class<AnalyzerService> CLASS = Class<AnalyzerService>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_analyzer_service_with_resolved_unit}
  /// Resolves [path] and runs [action] on the result.
  ///
  /// The file is looked up in the shared analysis context; [action] receives
  /// the [ResolvedUnitResult] and its return value is passed back to the
  /// caller. Because the context is reused, resolving a file that was already
  /// analyzed is cheap.
  ///
  /// ### Parameters
  /// - [path]: the file to resolve.
  /// - [action]: the callback that inspects the unit; see [Resolvable].
  ///
  /// ### Returns
  /// The value produced by [action].
  ///
  /// ### Throws
  /// `PluginException` when the file cannot be resolved - it is missing, not
  /// part of the analyzed packages, or has no resolvable unit.
  ///
  /// ### See Also
  /// - [Resolvable]
  /// {@endtemplate}
  Future<R> withResolvedUnit<R>(String path, Resolvable<R> action);

  /// {@template jetleaf_plugin_analyzer_service_context_count}
  /// Returns the number of analysis contexts in use.
  ///
  /// A healthy build keeps a small, bounded number of contexts - normally one
  /// shared instance. A count that keeps growing between runs suggests a
  /// context was created without being disposed, so this is mainly a
  /// diagnostic for the host and for tests.
  ///
  /// ### Returns
  /// The number of live analysis contexts.
  /// {@endtemplate}
  int readContextCount();

  /// {@template jetleaf_plugin_analyzer_service_dispose}
  /// Releases the analyzer resources.
  ///
  /// The host disposes the shared service after the build finishes; extensions
  /// must not call this themselves, because other extensions may still be
  /// using the same context. After disposal the service must not be used.
  ///
  /// ### Returns
  /// A future that completes when the contexts have been shut down.
  /// {@endtemplate}
  Future<void> dispose();
}
