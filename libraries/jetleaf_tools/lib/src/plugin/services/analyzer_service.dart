import 'dart:io' show Directory;

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';

import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template jetleaf_shared_analyzer_service}
/// Single-context [AnalyzerService].
///
/// Owns one `AnalysisContextCollection` for the project and caches resolved
/// units by path for the duration of the build. Extensions share it, so adding
/// an extension does not add an analyzer context or a second resolution pass.
///
/// The cache is keyed by the path string exactly as given; callers should pass
/// paths consistently so the same file is not resolved twice under two
/// spellings.
///
/// ### See Also
/// - [AnalyzerService]
/// - [Resolvable]
/// {@endtemplate}
final class SharedAnalyzerService implements AnalyzerService {
  /// {@template jetleaf_tools_shared_analyzer_service_project_root}
  /// Project root used to create the analyzer contexts on first use.
  ///
  /// It is the directory passed to the constructor, stored as given and read
  /// only when [_contexts] builds the `AnalysisContextCollection`. At that
  /// point it is made absolute and used as the single included path, which is
  /// what scopes analysis to the packages of this build. Keeping the root here
  /// instead of inside the collection lets the service stay lazy: nothing
  /// touches the filesystem until a caller asks for a resolved unit.
  ///
  /// ### Notes
  /// - Every file a caller resolves must live under this directory. A path
  ///   outside it has no analysis context, so [AnalyzerService.withResolvedUnit]
  ///   throws a [PluginException] instead of returning a unit.
  ///
  /// ### See Also
  /// - [SharedAnalyzerService]
  /// - [AnalyzerService.withResolvedUnit]
  /// {@endtemplate}
  final Directory _projectRoot;

  /// {@template jetleaf_tools_shared_analyzer_service_collection}
  /// The analyzer context collection backing every resolution.
  ///
  /// It is created lazily on the first [withResolvedUnit] call and owns the
  /// analyzer's contexts and sessions. All lookups go through [_contexts], and
  /// [dispose] closes it.
  /// {@endtemplate}
  AnalysisContextCollection? _collection;

  /// {@template jetleaf_tools_shared_analyzer_service_resolved_units}
  /// Per-path cache of resolved units for the current build.
  ///
  /// Resolving a file is the expensive part of analysis, so the result is kept
  /// here and reused by later [withResolvedUnit] calls with the same path. The
  /// cache lives until [dispose] clears it; entries are never evicted early.
  /// {@endtemplate}
  final Map<String, ResolvedUnitResult> _resolvedUnits = {};

  /// {@template jetleaf_tools_shared_analyzer_service_constructor}
  /// Creates the service for [projectRoot].
  ///
  /// The root is made absolute and used as the single included path of the
  /// context collection, so every file the build analyzes must live under it.
  /// Construction does not resolve anything; the first [withResolvedUnit] call
  /// does the work.
  ///
  /// ### Parameters
  /// - [projectRoot]: directory containing the packages to analyze.
  ///
  /// ### See Also
  /// - [withResolvedUnit]
  /// {@endtemplate}
  SharedAnalyzerService(this._projectRoot);

  /// {@template jetleaf_tools_shared_analyzer_service_contexts}
  /// Returns the context collection, creating it on first use.
  ///
  /// The collection is created with [_projectRoot]'s absolute path as its only
  /// included path, so the analyzer builds one context graph for the project
  /// instead of one per package or per extension. The instance is cached in
  /// [_collection] for the rest of the build and closed by [dispose].
  ///
  /// Laziness matters: an extension that only writes artifacts never pays for
  /// analyzer setup, and the build keeps a single context once one is needed.
  ///
  /// ### Returns
  /// The already created collection, or a newly created one when this is the
  /// first call.
  ///
  /// ### See Also
  /// - [AnalyzerService.withResolvedUnit]
  /// - [dispose]
  /// {@endtemplate}
  AnalysisContextCollection _contexts() =>
      _collection ??= AnalysisContextCollection(
        includedPaths: [_projectRoot.absolute.path],
      );

  @override
  Future<R> withResolvedUnit<R>(String path, Resolvable<R> action) async {
    final cached = _resolvedUnits[path];
    if (cached != null) return action(cached);

    final result = await _contexts()
      .contextFor(path)
      .currentSession
      .getResolvedUnit(path);
    if (result is! ResolvedUnitResult) {
      throw PluginException('Could not resolve "$path" for build extension analysis');
    }

    _resolvedUnits[path] = result;
    return action(result);
  }

  @override
  int readContextCount() => _collection?.contexts.length ?? 0;

  @override
  Future<void> dispose() async {
    _resolvedUnits.clear();
    _collection?.dispose();
    _collection = null;
  }
}