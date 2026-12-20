import 'dart:io' show Directory;

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';

import 'build_extension_exception.dart' show BuildExtensionException;

/// {@template jetleaf_tools_analyzer_service_resolvable}
/// Callback shape for work that needs a resolved analyzer unit.
///
/// [AnalyzerService.withResolvedUnit] resolves a source file once and then
/// invokes a callback of this shape with the resulting [ResolvedUnitResult].
/// The type parameter `R` is the value the callback produces, so a caller can
/// return a computed declaration model, a list of errors, or any other result
/// without the service having to know its shape.
///
/// The unit passed to the callback is owned by the service and is valid only
/// for the duration of the call; do not retain it or any element it exposes
/// after the callback returns.
///
/// ### Type parameters
/// - `R`: the value produced by the callback.
///
/// ### See Also
/// - [AnalyzerService]
/// - [AnalyzerService.withResolvedUnit]
/// {@endtemplate}
typedef Resolvable<R> = Future<R> Function(ResolvedUnitResult unit);

/// {@template jetleaf_analyzer_service}
/// Shared resolver for build extensions.
///
/// A build extension often needs semantic information about a source file -
/// the declaration model, resolved types, or the annotations attached to a
/// class - rather than raw text. Producing that information means running the
/// Dart analyzer, which is expensive: each analysis context keeps its own
/// unresolved and resolved state in memory.
///
/// The host therefore creates exactly one service per build and passes it to
/// every extension through the build context. Extensions request resolved units
/// through [withResolvedUnit] and never create their own
/// `AnalysisContextCollection`. Build time and memory stay independent of the
/// number of extensions, and two extensions that analyze the same file share
/// one resolution.
///
/// ### Contract and invariants
/// - One service is shared by all extensions in a build.
/// - A resolved unit is cached for the duration of the build, keyed by path.
/// - A unit, and anything reachable from it, must not outlive the
///   [withResolvedUnit] callback.
/// - [dispose] must be called when the build finishes to release the contexts.
///
/// ### Implementations
/// - [SharedAnalyzerService]: the single-context implementation used in
///   production.
///
/// ### See Also
/// - [Resolvable]
/// - [SharedAnalyzerService]
/// {@endtemplate}
abstract interface class AnalyzerService {
  /// {@template jetleaf_tools_analyzer_service_with_resolved_unit}
  /// Runs [action] with the resolved unit at [path].
  ///
  /// This is the only way extensions reach the analyzer. The service resolves
  /// [path] on first use and caches the result, so later calls for the same
  /// path reuse it; [action] is invoked with the cached unit on every call.
  ///
  /// The unit is borrowed, not owned: it stays valid only while [action] runs.
  /// Copy out the values you need instead of returning the unit or holding on
  /// to its elements.
  ///
  /// ### Parameters
  /// - [path]: path of the Dart file to resolve.
  /// - [action]: callback invoked with the resolved unit; its result is
  ///   returned to the caller.
  ///
  /// ### Returns
  /// The value produced by [action].
  ///
  /// ### Throws
  /// [BuildExtensionException] when [path] cannot be resolved to a
  /// [ResolvedUnitResult], for example because the file is outside the
  /// configured project root or does not parse.
  ///
  /// ### See Also
  /// - [Resolvable]
  /// - [SharedAnalyzerService.withResolvedUnit]
  /// {@endtemplate}
  Future<R> withResolvedUnit<R>(String path, Resolvable<R> action);

  /// {@template jetleaf_tools_analyzer_service_read_context_count}
  /// Number of analysis contexts owned by the service.
  ///
  /// An analysis context is the analyzer's per-package view of the world: it
  /// holds the resolved library graph and the caches used to answer queries for
  /// files inside one package. The service is designed to own a single context
  /// for the project, so production returns `1`.
  ///
  /// The value exists for diagnostics and tests: a test can assert that wiring
  /// did not accidentally create a second collection, which would double memory
  /// use and resolution work without changing any observable output.
  ///
  /// ### Returns
  /// The number of contexts in the underlying collection.
  ///
  /// ### See Also
  /// - [SharedAnalyzerService.readContextCount]
  /// {@endtemplate}
  int readContextCount();

  /// {@template jetleaf_tools_analyzer_service_dispose}
  /// Releases cached units and analysis contexts.
  ///
  /// Call it once the build has finished; the service is unusable afterwards.
  /// Disposing clears the per-path unit cache and closes the analyzer's
  /// contexts so their memory can be reclaimed and file watchers released.
  ///
  /// ### Returns
  /// A future that completes when the contexts are closed.
  ///
  /// ### See Also
  /// - [SharedAnalyzerService.dispose]
  /// {@endtemplate}
  Future<void> dispose();
}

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
  ///   throws a [BuildExtensionException] instead of returning a unit.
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
      throw BuildExtensionException('Could not resolve "$path" for build extension analysis');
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